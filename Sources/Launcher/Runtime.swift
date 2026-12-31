import Bootstrap
import CryptoKit
import Darwin
import Foundation
import os

struct LauncherFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct SessionEndRejected: LocalizedError {
    var errorDescription: String? { "Wine 未能结束会话（退出码 1）。请检查是否有待处理的窗口，再重试退出。" }
}

enum WineEngine: String {
    case wine10 = "10.0"
    case wine11 = "11.0"
    case wine17 = "17.0"

    static func portableEngine(for identifier: String?) -> Self? {
        switch identifier {
        case "org.p11.client.portable.wine10": return .wine10
        case "org.p11.client.portable.wine11": return .wine11
        case "org.p11.client.portable.wine17": return .wine17
        default: return nil
        }
    }

    static var exportChoices: [Self] {
        if #available(macOS 27.0, *) { return [.wine17, .wine11, .wine10] }
        if #available(macOS 26.4, *) { return [.wine11, .wine10] }
        return [.wine10]
    }

    static var recommended: Self { exportChoices[0] }
    var packageName: String {
        switch self {
        case .wine10: return "Wine10"
        case .wine11: return "Wine11"
        case .wine17: return "Wine17"
        }
    }
    var settingsName: String { self == .wine17 ? "Settings" : packageName }
    var minimumSystem: String {
        switch self {
        case .wine10: return "15.0"
        case .wine11: return "26.4"
        case .wine17: return "27.0"
        }
    }
}

struct RuntimeSettings: Decodable {
    let WineVersion: String
    let WineCDHash: String
    let WineURL: String
    let WineSHA256: String
    let SevenZipURL: String
    let SevenZipArchiveSHA256: String
    let SevenZipExecutableSHA256: String
    let WineBytes: Int64
}

typealias StatusReport = @Sendable (String, Double?) -> Void

struct Runtime: Sendable {
    let root: URL
    let cacheRoot: URL
    let settings: RuntimeSettings
    let engine: WineEngine
    let settingsURL: URL
    private var fm: FileManager { .default }

    var prefix: URL { root.appendingPathComponent("prefix", isDirectory: true) }
    var engineDirectory: URL {
        if WineEngine.portableEngine(for: bundle.bundleIdentifier) != nil {
            return bundle.bundleURL.appendingPathComponent("Contents/Resources/Engine")
        }
        return cacheRoot.appendingPathComponent("Wine/\(settings.WineVersion)-\(settings.WineSHA256)")
    }
    private let enginePath = "MetalSharp-Wine.app/Contents/MacOS/wine"

    let bundle: Bundle
    var wine: URL { engineDirectory.appendingPathComponent(enginePath) }
    var clientRecord: URL { root.appendingPathComponent("client-path.txt") }

    init(bundle: Bundle = .main) throws {
        let root = try Self.storageDirectory(named: "P11")
        try self.init(bundle: bundle, root: root, cacheRoot: root)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
    }

    static func storageDirectory(named defaultName: String) throws -> URL {
        if let path = ProcessInfo.processInfo.environment["P11_DATA_DIRECTORY"] {
            guard path.hasPrefix("/") else { throw LauncherFailure("P11_DATA_DIRECTORY 需要绝对路径。") }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                           appropriateFor: nil, create: true).appendingPathComponent(defaultName)
    }

    init(bundle: Bundle, root: URL, cacheRoot: URL, engine: WineEngine? = nil) throws {
        self.bundle = bundle
        self.root = root
        self.cacheRoot = cacheRoot
        let name = engine?.settingsName ?? "Settings"
        guard let url = bundle.url(forResource: name, withExtension: "plist") else {
            throw LauncherFailure("缺少 \(name).plist。")
        }
        settingsURL = url
        settings = try PropertyListDecoder().decode(RuntimeSettings.self, from: Data(contentsOf: url))
        guard let selected = WineEngine(rawValue: settings.WineVersion), engine == nil || selected == engine else {
            throw LauncherFailure("Wine 版本配置不匹配：\(settings.WineVersion)。")
        }
        if let embedded = WineEngine.portableEngine(for: bundle.bundleIdentifier), selected != embedded {
            throw LauncherFailure("独立安装版的应用标识与内置 Wine 版本不一致。")
        }
        self.engine = selected
        guard WineEngine.exportChoices.contains(selected) else {
            throw LauncherFailure("Wine \(selected.rawValue) 需要 macOS \(selected.minimumSystem) 或更新版本。请使用 Wine 10.0 导出新应用。")
        }
    }

    func prepareCache(report: @escaping StatusReport) async throws {
        if fm.fileExists(atPath: engineDirectory.path) {
            guard fm.isExecutableFile(atPath: engineDirectory.appendingPathComponent(enginePath).path) else {
                throw LauncherFailure("缓存的 Wine 不完整。请检查 \(engineDirectory.path)。")
            }
            try verifyEngine()
            report("已载入 Wine \(settings.WineVersion)", 1)
            return
        }
        guard WineEngine.portableEngine(for: bundle.bundleIdentifier) == nil else {
            throw LauncherFailure("独立安装版缺少内置 Wine，请恢复完整应用。")
        }
        let cache = engineDirectory.deletingLastPathComponent()
        let staging = cache.appendingPathComponent(".prepare-" + UUID().uuidString)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer {
            do { try fm.removeItem(at: staging) }
            catch { NSLog("清理 Wine 临时目录失败：%@", error.localizedDescription) }
        }
        guard let source = URL(string: settings.WineURL), source.scheme == "https" else {
            throw LauncherFailure("配置中的 Wine 下载地址无效。")
        }
        report("正在下载 Wine \(settings.WineVersion)", 0)
        let meter = EngineDownload(bytes: settings.WineBytes, report: report)
        let archive: URL
        let response: URLResponse
        do { (archive, response) = try await URLSession.shared.download(from: source, delegate: meter) }
        catch let error as URLError where error.code != .cancelled {
            throw LauncherFailure("Wine 下载失败：\(error.localizedDescription)")
        }
        defer {
            do { try fm.removeItem(at: archive) }
            catch { NSLog("清理下载文件失败：%@", error.localizedDescription) }
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw LauncherFailure("Wine 下载失败（HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)）。")
        }
        try Task.checkCancellation()
        try verify(archive, report: report)
        report("正在展开 Wine", nil)
        let unpacked = staging.appendingPathComponent("unpacked")
        try Self.run("/usr/bin/ditto", ["-x", "-k", archive.path, unpacked.path], action: "展开 Wine")
        guard fm.isExecutableFile(atPath: unpacked.appendingPathComponent(enginePath).path) else {
            throw LauncherFailure("归档缺少 Wine 可执行文件。")
        }
        report("正在验证 Wine 签名", nil)
        try verifySignature(in: unpacked)
        try Task.checkCancellation()
        try fm.moveItem(at: unpacked, to: engineDirectory)
    }

    func verify(_ archive: URL, report: StatusReport) throws {
        let (digest, count) = try fileDigest(archive) { count in
            report("正在校验 Wine · SHA-256", Double(count) / Double(settings.WineBytes))
        }
        guard count == settings.WineBytes, digest == settings.WineSHA256 else {
            throw LauncherFailure("Wine 归档校验失败（\(count) 字节，SHA-256 \(digest)）。请重新下载。")
        }
    }

    func bundledWineProcess(_ arguments: [String], directory: URL) -> Process {
        let task = wineProcess(arguments, directory: directory)
        let contents = engineDirectory.appendingPathComponent("MetalSharp-Wine.app/Contents")
        let loader = bundle.bundleURL.appendingPathComponent("Contents/MacOS/wine")
        if engine == .wine17 {
            // The thin bundle starts the inner Wine loader directly, so it needs the wrapper's 4 KB page mode.
            task.executableURL = bundle.bundleURL.appendingPathComponent("Contents/Helpers/Wine4K")
            task.arguments = [loader.path] + arguments
        } else {
            task.executableURL = loader
        }
        for (variable, path) in [("WINESERVER", "MacOS/wineserver"), ("WINEDLLPATH", "lib/wine"),
                                 ("WINELOADER", "lib/wine/aarch64-unix/wine"), ("WINEDATADIR", "share/wine")] {
            task.environment?[variable] = contents.appendingPathComponent(path).path
        }
        // The thin app has no share/vulkan. Resolve MoltenVK through the verified full engine.
        if task.environment?["VK_DRIVER_FILES"] == nil && task.environment?["VK_ICD_FILENAMES"] == nil {
            task.environment?["VK_DRIVER_FILES"] = contents.appendingPathComponent("share/vulkan/icd.d/MoltenVK_icd.json").path
        }
        return task
    }

    func wineProcess(_ arguments: [String], directory: URL) -> Process {
        let task = Process()
        task.executableURL = wine
        task.arguments = arguments
        task.currentDirectoryURL = directory
        task.environment = ProcessInfo.processInfo.environment.merging([
            "WINEPREFIX": prefix.path, "WINEDEBUG": "-all", "OPENGL_BACKEND": "wine",
            "LANG": "zh_CN.UTF-8", "LC_ALL": "zh_CN.UTF-8"
        ]) { _, new in new }
        return task
    }

    enum SetupMode { case existing, nativeProgress, wineDialog }

    var setupMode: SetupMode {
        guard !fm.fileExists(atPath: prefix.path) else { return .existing }
        // Wine's FDICopy adds 3 to the cabinet path length before testing MAX_PATH.
        // Keep its Mono error prompt visible when the Z: path may exceed that limit.
        let cabinet = engineDirectory.appendingPathComponent(
            "MetalSharp-Wine.app/Contents/share/wine/mono/wine-mono-11.3.99/support/winemono-support.cab")
        return ("Z:" + cabinet.path).utf8.count + 3 <= 260 ? .nativeProgress : .wineDialog
    }

    func install(_ installer: URL, report: StatusReport) async throws -> URL? {
        report("正在准备 Wine \(settings.WineVersion) 运行环境", nil)
        let mode = setupMode
        if WineEngine.portableEngine(for: bundle.bundleIdentifier) != nil {
            // Extract beside the prefix so tar never writes into a drive Wine is still creating.
            let staging = root.appendingPathComponent(".install-" + UUID().uuidString)
            try fm.createDirectory(at: staging, withIntermediateDirectories: false)
            defer {
                do { try fm.removeItem(at: staging) }
                catch { NSLog("清理客户端暂存目录失败：%@", error.localizedDescription) }
            }
            async let unpack: Void = Self.run("/usr/bin/tar", ["-xf", installer.path, "-C", staging.path],
                                              action: "展开客户端")
            try initializeWine(mode, report: report)
            report("正在应用显示设置", nil)
            try finishInstallation()
            report("正在展开客户端", nil)
            try await unpack
            let destination = prefix.appendingPathComponent("drive_c/Program Files (x86)/penglab")
            try fm.moveItem(at: staging.appendingPathComponent("penglab"), to: destination)
            return destination.appendingPathComponent("penglab.exe")
        }
        try initializeWine(mode, report: report)
        if mode != .existing {
            // A GUI installer must start on a new desktop with the normal Mac driver.
            report("正在应用显示设置", nil)
            try finishInstallation()
        }
        if let client = try await installCompatiblePackage(installer, report: report) { return client }
        let prior = Set(try clientCandidates())
        report("请在安装程序窗口完成安装，或选择取消", nil)
        try runInstallStep(wineProcess([installer.path], directory: installer.deletingLastPathComponent()), action: "客户端安装程序")
        let added = Set(try clientCandidates()).subtracting(prior)
        if mode != .existing {
            report("正在结束安装会话", nil)
            try finishInstallation()
        }
        return added.count == 1 ? added.first : nil
    }

    private func startFirstDesktop() throws {
        // Wineboot always creates a wait dialog. Use Wine's null display for
        // this first desktop only, while AppKit reports progress.
        try fm.createDirectory(at: prefix, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            let registry = #"""
            WINE REGISTRY Version 2

            [Software\\Wine\\Drivers]
            "Graphics"="null"

            """#
            try Data(registry.utf8).write(to: prefix.appendingPathComponent("user.reg"), options: .withoutOverwriting)
            try runInstallStep(wineProcess(["wineboot", "-i"], directory: root), action: "初始化 Wine")
            let restore = ["reg", "delete", #"HKCU\Software\Wine\Drivers"#, "/v", "Graphics", "/f", "/reg:64"]
            try wait(wineProcess(restore, directory: root), action: "恢复 Wine 显示驱动")
        } catch {
            do {
                try discardInstallationSession()
                try fm.removeItem(at: prefix)
            } catch { NSLog("无法清理初始化未完成的运行环境：%@", error.localizedDescription) }
            throw error
        }
    }

    private func initializeWine(_ mode: SetupMode, report: StatusReport) throws {
        switch mode {
        case .nativeProgress:
            try startFirstDesktop()
        case .existing, .wineDialog:
            if mode == .wineDialog { report("Wine 路径较长，将显示 Wine 初始化窗口", nil) }
            try runInstallStep(wineProcess(["wineboot", "-i"], directory: root), action: "初始化 Wine")
        }
        // New Wine profiles link Documents to the real home, which would mix client sessions.
        let users = prefix.appendingPathComponent("drive_c/users")
        for profile in try fm.contentsOfDirectory(at: users, includingPropertiesForKeys: nil) {
            let docs = profile.appendingPathComponent("Documents")
            if try docs.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true {
                try fm.removeItem(at: docs)
                try fm.createDirectory(at: docs, withIntermediateDirectories: false)
            }
        }
    }

    private func finishInstallation() throws {
        // Wine's first desktop can retain its original scale until the session ends.
        try applyDisplaySettings()
        try shutdown(clientProcess: nil)
    }

    // Packager initializes the prefix before the client and its private loader exist.
    private var usesWine17ClientLayout: Bool {
        engine == .wine17 && bundle.bundleIdentifier != "org.p11.generator"
    }

    func checkWineSession() throws {
        guard engine == .wine17 else { return }
        var info = stat()
        guard stat(prefix.path, &info) == 0 else {
            if errno == ENOENT { return }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        // Wine 17 uses this exact directory name as its Mach service name, even on macOS.
        let service = "/tmp/.wine-\(getuid())/server-\(String(info.st_dev, radix: 16))-\(String(info.st_ino, radix: 16))"
        let fd = open(service + "/lock", O_RDONLY | O_CLOEXEC | O_NOFOLLOW)
        guard fd >= 0 else {
            if errno == ENOENT { return }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        defer { close(fd) }
        // Wine leaves the file behind. Only a writer on the first byte indicates a live server.
        var lock = flock()
        lock.l_type = Int16(F_RDLCK)
        lock.l_whence = Int16(SEEK_SET)
        lock.l_len = 1
        guard fcntl(fd, F_GETLK, &lock) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        guard lock.l_type == F_WRLCK else { return }

        var port = mach_port_t()
        let result = bootstrap_look_up(bootstrap_port, service, &port)
        if result == BOOTSTRAP_UNKNOWN_SERVICE {
            throw LauncherFailure("当前登录会话无法连接仍在运行的 Wine 17 服务。请先保存工作，重新启动 Mac 后再打开鹏实 e。")
        }
        guard result == KERN_SUCCESS else {
            throw LauncherFailure("无法检查 Wine 17 服务（系统错误 \(result)）。")
        }
        mach_port_deallocate(mach_task_self_, port)
    }

    func applyDisplaySettings() throws {
        guard let display = bundle.url(forResource: "Display", withExtension: "reg") else {
            throw LauncherFailure("缺少显示设置文件 Display.reg。")
        }
        // The first Wine process also starts wineboot and the device services.
        // Use the same local host lookup as the client from the start.
        let arguments = ["reg", "import", display.path, "/reg:64"]
        let task = usesWine17ClientLayout ? bundledWineProcess(arguments, directory: root)
                                           : wineProcess(arguments, directory: root)
        try wait(task, action: "应用 Wine 显示设置")
    }

    private func runInstallStep(_ task: Process, action: String) throws {
        try Task.checkCancellation()
        try task.run()
        while task.isRunning {
            if Task.isCancelled {
                // The installer can be stuck inside its own crash dialog. Stop only its isolated prefix.
                try runServer(["-k"], action: "取消安装")
                try runServer(["-w"], action: "等待安装程序退出")
                throw CancellationError()
            }
            Thread.sleep(forTimeInterval: 0.15)
        }
        try Task.checkCancellation()
        guard task.terminationStatus == 0 else {
            throw LauncherFailure("\(action)失败（退出码 \(task.terminationStatus)）。")
        }
    }

    // The client installs a stable entry point beside its version-specific program tree.
    private func clientCandidates() throws -> [URL] {
        let drive = prefix.appendingPathComponent("drive_c")
        var candidates: [URL] = []
        for name in ["Program Files (x86)", "Program Files"] {
            let programs = drive.appendingPathComponent(name)
            for folder in try fm.contentsOfDirectory(at: programs, includingPropertiesForKeys: nil) {
                let entry = folder.appendingPathComponent(folder.lastPathComponent + ".exe")
                if fm.fileExists(atPath: entry.path) { candidates.append(entry) }
            }
        }
        return candidates
    }

    func remember(_ client: URL) throws {
        let drive = prefix.appendingPathComponent("drive_c").resolvingSymlinksInPath().path + "/"
        let path = client.resolvingSymlinksInPath().path
        guard path.hasPrefix(drive), client.pathExtension.lowercased() == "exe" else {
            throw LauncherFailure("请选择当前 Windows 环境内已安装的客户端主程序。")
        }
        try String(path.dropFirst(drive.count)).write(to: clientRecord, atomically: true, encoding: .utf8)
    }

    func recordedClient() throws -> URL? {
        guard fm.fileExists(atPath: clientRecord.path) else { return nil }
        let relative = try String(contentsOf: clientRecord, encoding: .utf8)
        let drive = prefix.appendingPathComponent("drive_c").resolvingSymlinksInPath()
        let client = drive.appendingPathComponent(relative).standardizedFileURL.resolvingSymlinksInPath()
        guard drive.path.hasPrefix(root.resolvingSymlinksInPath().path + "/"),
              !relative.hasPrefix("/"), client.path.hasPrefix(drive.path + "/"),
              client.pathExtension.lowercased() == "exe",
              try client.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw LauncherFailure("找不到此数据目录中有效的客户端主程序。请恢复原有客户端或选择新位置重新导出。")
        }
        return client
    }

    func shutdown() throws {
        try endSession()
        try runServer(["-w"], action: "等待 Wine 退出")
    }

    func shutdown(clientProcess: Process?, watcher: Process? = nil) throws {
        try endSession()
        // Keep observing the client if it declines the first shutdown request.
        if let watcher, watcher.isRunning { watcher.terminate() }
        if try finishWineExit() { return }
        // Wine can miss a client that starts creating windows after the first shutdown.
        if clientProcess?.isRunning == true {
            NSLog("客户端仍在运行，再次请求正常结束 Wine 会话。")
            try endSession()
            if try finishWineExit() { return }
        }
        // Once the client has exited, Wine may still have orphaned browser processes.
        if clientProcess?.isRunning != true {
            NSLog("客户端已经退出，正在结束剩余的 Wine 会话。")
            try wait(wineProcess(["wineboot", "--end-session", "--shutdown", "--kill"], directory: root),
                     action: "清理剩余 Wine 会话")
            if try finishWineExit() { return }
        }
        throw LauncherFailure("Wine 尚未退出。请关闭仍在运行的客户端，再重试退出 P11。")
    }

    private func endSession() throws {
        try checkWineSession()
        var command = "wineboot"
        if usesWine17ClientLayout {
            guard let helper = bundle.url(forResource: "P11EndSession", withExtension: "exe") else {
                throw LauncherFailure("缺少退出组件 P11EndSession.exe。")
            }
            command = helper.path
        }
        let task = wineProcess([command, "--end-session", "--shutdown"], directory: root)
        try task.run()
        task.waitUntilExit()
        // Wine 11 wineboot and Wine 17 P11EndSession return 1 when shutdown_close_windows fails, including a cancelled quit.
        if engine != .wine10, task.terminationReason == .exit, task.terminationStatus == 1 {
            throw SessionEndRejected()
        }
        guard task.terminationStatus == 0 else {
            throw LauncherFailure("退出客户端失败（退出码 \(task.terminationStatus)）。")
        }
    }

    private func finishWineExit() throws -> Bool {
        guard try waitForWineExit() else { return false }
        // The server can release its lock before the native desktop has exited.
        try terminateWineDesktops()
        return true
    }

    private func terminateWineDesktops() throws {
        let directory = prefix.appendingPathComponent("drive_c/windows/system32").resolvingSymlinksInPath().path
        let loaders = [bundle.bundleURL.appendingPathComponent("Contents/MacOS/wine"),
                       engineDirectory.appendingPathComponent("MetalSharp-Wine.app/Contents/lib/wine/aarch64-unix/wine")]
            .map { $0.resolvingSymlinksInPath().path }
        let listType = UInt32(PROC_UID_ONLY)
        let user = getuid()
        let capacity = proc_listpids(listType, user, nil, 0)
        guard capacity > 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        let pidSize = MemoryLayout<pid_t>.stride
        var pids = [pid_t](repeating: 0, count: Int(capacity) / pidSize)
        let bytes = proc_listpids(listType, user, &pids, capacity)
        guard bytes > 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }

        var name = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        for pid in pids.prefix(Int(bytes) / pidSize) where pid > 0 {
            guard proc_name(pid, &name, UInt32(name.count)) > 0,
                  String(validatingUTF8: name) == "explorer.exe",
                  proc_pidpath(pid, &path, UInt32(path.count)) > 0,
                  let executable = String(validatingUTF8: path),
                  loaders.contains(URL(fileURLWithPath: executable).resolvingSymlinksInPath().path) else { continue }
            var vnode = proc_vnodepathinfo()
            let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vnode, size) == size else { continue }
            let cwd = withUnsafeBytes(of: &vnode.pvi_cdir.vip_path) { bytes in
                String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
            }
            if URL(fileURLWithPath: cwd).resolvingSymlinksInPath().path == directory {
                try terminateWineDesktop(pid)
            }
        }
    }

    private func terminateWineDesktop(_ pid: pid_t) throws {
        let queue = kqueue()
        guard queue >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { close(queue) }
        var event = kevent(ident: UInt(pid), filter: Int16(EVFILT_PROC), flags: UInt16(EV_ADD | EV_ONESHOT),
                           fflags: NOTE_EXIT, data: 0, udata: nil)
        if kevent(queue, &event, 1, nil, 0, nil) == -1 {
            if errno == ESRCH { return }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        if kill(pid, SIGTERM) == -1 {
            if errno == ESRCH { return }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        var timeout = timespec(tv_sec: 5, tv_nsec: 0)
        let status = kevent(queue, nil, 0, &event, 1, &timeout)
        guard status == 1 else {
            throw NSError(domain: "Wine 桌面进程 \(pid) 退出", code: Int(status == 0 ? ETIMEDOUT : errno))
        }
    }

    func waitForWineExit(timeout: DispatchTimeInterval = .seconds(10)) throws -> Bool {
        let task = serverProcess(["-w"])
        let exit = DispatchGroup()
        exit.enter()
        task.terminationHandler = { _ in exit.leave() }
        do { try task.run() }
        catch { exit.leave(); throw error }
        if exit.wait(timeout: .now() + timeout) == .timedOut {
            // Only stop the wait command. The prefix's Wine server stays untouched.
            if task.isRunning { task.terminate() }
            task.waitUntilExit()
            return false
        }
        guard task.terminationStatus == 0 else {
            throw LauncherFailure("等待 Wine 退出失败（退出码 \(task.terminationStatus)）。")
        }
        return true
    }

    private func serverProcess(_ arguments: [String]) -> Process {
        let task = wineProcess(arguments, directory: root)
        task.executableURL = wine.deletingLastPathComponent().appendingPathComponent("wineserver")
        return task
    }

    private func runServer(_ arguments: [String], action: String) throws {
        try wait(serverProcess(arguments), action: action)
    }

    func discardInstallationSession() throws {
        try runServer(["-k"], action: "清理未完成的安装会话")
        try runServer(["-w"], action: "等待安装会话退出")
    }

    private func verifySignature(in directory: URL) throws {
        let bundle = directory.appendingPathComponent("MetalSharp-Wine.app")
        try Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict",
                                      "-R=cdhash H\"\(settings.WineCDHash)\"", bundle.path], action: "验证 Wine 签名")
    }

    func verifyEngine() throws {
        try verifySignature(in: engineDirectory)
    }

    static func run(_ path: String, _ arguments: [String], action: String) throws {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = arguments
        try wait(task, action: action)
    }
}

private func wait(_ task: Process, action: String) throws {
    try task.run()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else {
        throw LauncherFailure("\(action)失败（退出码 \(task.terminationStatus)）。")
    }
}

private final class EngineDownload: NSObject, URLSessionTaskDelegate {
    let bytes: Int64
    let report: StatusReport
    private let observation = OSAllocatedUnfairLock<NSKeyValueObservation?>(initialState: nil)

    init(bytes: Int64, report: @escaping StatusReport) {
        self.bytes = bytes
        self.report = report
    }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        let observer = task.observe(\.countOfBytesReceived, options: [.old, .new]) { [report, bytes] _, change in
            guard let received = change.newValue else { return }
            let mb = received / 1_000_000
            guard mb != (change.oldValue ?? 0) / 1_000_000 else { return }
            report("正在下载 Wine · \(mb) / \(bytes / 1_000_000) MB", Double(received) / Double(bytes))
        }
        observation.withLock { $0 = observer }
    }
}
