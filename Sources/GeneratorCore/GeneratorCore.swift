import AppKit
import Darwin
import Foundation

enum GeneratorCore {
    private static let fm = FileManager.default

    static func inspect(target: URL) throws -> Bool {
        try installedEngine(target: target) != nil
    }

    static func installedEngine(target: URL) throws -> WineEngine? {
        try installedClient(target: target)?.engine
    }

    static func installedClient(target: URL) throws -> (engine: WineEngine, signedUpdates: Bool)? {
        guard let client = try installation(at: AppBinding.path(for: target)) else { return nil }
        return (client.runtime.engine, client.signedUpdates)
    }

    @MainActor
    static func export(target: URL, installer: URL, engine: WineEngine = .recommended, progress: @escaping (String, Double?) -> Void) async throws {
        let report = reporter(progress)
        let iconNotice = try await generate(at: AppBinding.path(for: target), installer: installer, engine: engine, report: report)
        progress(iconNotice ?? "已导出鹏实 e", 1)
    }

    @MainActor
    static func update(target: URL, progress: @escaping (String, Double?) -> Void) async throws -> Bool {
        let updated = try await replace(at: AppBinding.path(for: target), report: reporter(progress))
        progress(updated ? "已更新鹏实 e" : "此独立版暂无可用的签名更新。", 1)
        return updated
    }

    private struct Installation {
        let binding: AppBinding?
        let runtime: Runtime
        let identity: stat
        let signedUpdates: Bool
    }

    private struct AppInfo: Decodable {
        let CFBundleIdentifier: String
        let CFBundleExecutable: String
    }

    private static func installation(at target: URL) throws -> Installation? {
        var identity = stat()
        if lstat(target.path, &identity) != 0 {
            guard errno == ENOENT else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
            return nil
        }
        let conflict = LauncherFailure("此处已有同名项目，无法识别为可更新的鹏实 e。请选择其他文件夹。")
        guard identity.st_mode & S_IFMT == S_IFDIR,
              let info = try? PropertyListDecoder().decode(AppInfo.self, from: Data(contentsOf:
                target.appendingPathComponent("Contents/Info.plist"))),
              let bundle = Bundle(url: target), info.CFBundleExecutable == "P11",
              fm.isExecutableFile(atPath: target.appendingPathComponent("Contents/MacOS/P11").path) else {
            throw conflict
        }
        let binding: AppBinding?
        let runtime: Runtime
        let signedUpdates: Bool
        if WineEngine.portableEngine(for: info.CFBundleIdentifier) != nil {
            guard bundle.bundleIdentifier == info.CFBundleIdentifier,
                  let payload = bundle.url(forResource: "PengLab", withExtension: "tar"),
                  try payload.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                throw conflict
            }
            let root = try Runtime.storageDirectory(named: info.CFBundleIdentifier)
            binding = nil
            runtime = try Runtime(bundle: bundle, root: root, cacheRoot: root)
            signedUpdates = try !StandaloneUpdate.isLocallySigned(at: target)
        } else {
            let existing: AppBinding
            if info.CFBundleIdentifier.hasPrefix(AppBinding.identifierPrefix) {
                existing = try AppBinding.read(at: target, identifier: info.CFBundleIdentifier)
            } else if info.CFBundleIdentifier == "org.p11.launcher" {
                existing = try legacyBinding(for: target)
            } else {
                throw conflict
            }
            binding = existing
            runtime = try existing.runtime(bundle: bundle)
            signedUpdates = false
        }
        guard ["system.reg", "user.reg"].allSatisfy({
            fm.isReadableFile(atPath: runtime.prefix.appendingPathComponent($0).path)
        }), try runtime.recordedClient() != nil else {
            throw LauncherFailure("这个应用缺少原有客户端或 Windows 资料。请从备份恢复原资料目录，或选择其他文件夹重新导出。\n"
                                  + runtime.root.path)
        }
        return Installation(binding: binding, runtime: runtime, identity: identity, signedUpdates: signedUpdates)
    }

    private static func legacyBinding(for target: URL) throws -> AppBinding {
        // The old launcher saved this association on launch, even if no client icon existed.
        let locations = UserDefaults(suiteName: "org.p11.dock-icons")
        let ambiguous = LauncherFailure("无法唯一确认此旧版应用使用的资料。请使用原来启动过客户端的应用位置，或选择其他文件夹重新导出。")
        guard let path = locations?.string(forKey: target.path), path.hasPrefix("/"),
              URL(fileURLWithPath: path).lastPathComponent == "ClientIcon.png" else { throw ambiguous }
        let root = URL(fileURLWithPath: path).deletingLastPathComponent().resolvingSymlinksInPath()
        let otherOwner = locations?.dictionaryRepresentation().contains { (key, value) in
            guard key != target.path, key.hasPrefix("/"), let value = value as? String, value == path,
                  let identifier = Bundle(url: URL(fileURLWithPath: key))?.bundleIdentifier else { return false }
            return identifier == "org.p11.launcher" || identifier.hasPrefix(AppBinding.identifierPrefix)
        }
        guard otherOwner == false else { throw ambiguous }
        return AppBinding(id: UUID(), applicationPath: target.path, dataPath: root.path, cachePath: root.path)
    }

    @concurrent
    private static func generate(at target: URL, installer: URL, engine: WineEngine, report: @escaping StatusReport) async throws -> String? {
        guard try installation(at: target) == nil else {
            throw LauncherFailure("此处已有可更新的应用，请选择「更新 APP」。")
        }
        let input = installer.resolvingSymlinksInPath()
        guard installer.pathExtension.lowercased() == "exe",
              try input.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw LauncherFailure("请选择本机的 Windows EXE 安装包。")
        }
        let file = try FileHandle(forReadingFrom: input)
        defer { file.closeFile() }
        guard try file.read(upToCount: 2) == Data([0x4d, 0x5a]) else {
            throw LauncherFailure("所选文件不是有效的 Windows EXE 安装包。")
        }
        try verifyGenerator()
        let staging = try ReleaseInstall.stagingDirectory(beside: target)
        defer { ReleaseInstall.clean(staging) }
        let cache = try Runtime.storageDirectory(named: "P11 Generator").resolvingSymlinksInPath()
        let id = UUID()
        let data = cache.appendingPathComponent("Clients/" + id.uuidString.lowercased())
        let binding = AppBinding(id: id, applicationPath: target.path, dataPath: data.path, cachePath: cache.path)
        let runtime = try binding.runtime(bundle: .main, engine: engine)
        try fm.createDirectory(at: data.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.createDirectory(at: data, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        var published = false
        defer {
            if !published {
                do {
                    if fm.fileExists(atPath: runtime.prefix.path) { try runtime.discardInstallationSession() }
                    ReleaseInstall.clean(data)
                } catch {
                    NSLog("未能结束独立安装会话，暂存资料保留在 %@：%@", data.path, error.localizedDescription)
                }
            }
        }
        try await runtime.prepareCache(report: report)
        guard let client = try await runtime.install(input, report: report) else {
            throw LauncherFailure("安装未完成或找不到新安装的客户端主程序。请确认安装完成后重试。")
        }
        try runtime.remember(client)
        report("正在结束安装会话", nil)
        try runtime.shutdown(clientProcess: nil)
        report("正在生成应用图标", nil)
        let iconNotice = makeIcon(installer: input, client: client, data: data)
        if let iconNotice {
            try iconNotice.write(to: data.appendingPathComponent("ClientIconNotice.txt"), atomically: true, encoding: .utf8)
            report(iconNotice, nil)
        }
        let candidate = try assemble(binding, runtime: runtime, in: staging, report: report)
        try Task.checkCancellation()
        guard renamex_np(candidate.path, target.path, UInt32(RENAME_EXCL)) == 0 else {
            let error = errno
            if error == EEXIST { throw LauncherFailure("目标位置出现了同名项目。请选择其他文件夹。") }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(error))
        }
        published = true
        ClientIcon.recordDockIcon(in: data, for: target)
        return iconNotice
    }

    @concurrent
    private static func replace(at target: URL, report: @escaping StatusReport) async throws -> Bool {
        report("正在确认客户端与资料归属", nil)
        guard let installed = try installation(at: target) else {
            throw LauncherFailure("目标应用不存在。请选择成品所在的文件夹。")
        }
        try verifyGenerator()
        let lock = try ClientDataLock(installed.runtime.root)
        defer { withExtendedLifetime(lock) {} }
        try Runtime.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", target.path], action: "验证现有应用")
        guard fm.isExecutableFile(atPath: installed.runtime.wine.path) else {
            throw LauncherFailure("找不到原应用的 Wine 缓存。请先打开原应用恢复 Wine，再重试更新。")
        }
        try installed.runtime.verifyEngine()
        try await requireStopped(at: target, installation: installed)
        let staging = try ReleaseInstall.stagingDirectory(beside: target)
        defer { ReleaseInstall.clean(staging) }
        let runtime: Runtime
        if let binding = installed.binding {
            runtime = try binding.runtime(bundle: .main, engine: installed.runtime.engine)
            if runtime.engineDirectory != installed.runtime.engineDirectory ||
               runtime.settings.WineCDHash != installed.runtime.settings.WineCDHash {
                try await runtime.prepareCache(report: report)
            }
        } else {
            runtime = installed.runtime
        }
        let candidate: URL
        if installed.signedUpdates {
            report("正在检查 GitHub 独立版更新", nil)
            guard let patch = try await StandaloneUpdate.lookup(runtime: installed.runtime, source: .main) else {
                return false
            }
            report("正在下载并验证独立版签名更新包", nil)
            candidate = try await patch.stage(runtime: installed.runtime, source: .main, in: staging)
        } else {
            candidate = try assemble(installed.binding, runtime: runtime, in: staging, report: report)
        }
        try await requireStopped(at: target, installation: installed)
        try Task.checkCancellation()
        var current = stat()
        guard lstat(target.path, &current) == 0, current.st_dev == installed.identity.st_dev,
              current.st_ino == installed.identity.st_ino else {
            throw LauncherFailure("目标应用在更新期间发生变化。请重新确认目标后重试。")
        }
        try ReleaseInstall.exchange(target, candidate)
        ClientIcon.recordDockIcon(in: runtime.root, for: target)
        return true
    }

    private static func verifyGenerator() throws {
        guard Bundle.main.bundleIdentifier == "org.p11.generator" else {
            throw LauncherFailure("请打开完整的 P11 Packager.app。")
        }
        try Runtime.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", Bundle.main.bundlePath],
                        action: "验证 P11 Packager")
    }

    private static func requireStopped(at target: URL, installation: Installation) async throws {
        let running = await MainActor.run {
            NSWorkspace.shared.runningApplications.contains {
                !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == target.path
            }
        }
        guard !running else { throw LauncherFailure("请先正常退出鹏实 e，再点击「更新 APP」。") }
        // Launching the embedded wineserver for the first time after replacement can take over 10 s.
        let timeout = DispatchTimeInterval.seconds(installation.signedUpdates ? 30 : 1)
        guard try installation.runtime.waitForWineExit(timeout: timeout) else {
            throw LauncherFailure("未能确认 Wine 会话已退出。请确认已正常退出鹏实 e，再点击「更新 APP」。")
        }
    }

    private static func assemble(_ binding: AppBinding?, runtime: Runtime, in staging: URL,
                                 report: StatusReport) throws -> URL {
        report("正在组装鹏实 e", nil)
        let generator = Bundle.main
        guard let template = generator.url(forResource: "ClientTemplate", withExtension: "tar.gz"),
              let layout = generator.url(forResource: "copy-wine-layout", withExtension: nil) else {
            throw LauncherFailure("P11 Packager 缺少客户端组件。请重新下载完整的打包工具。")
        }
        let candidate = staging.appendingPathComponent("鹏实 e.app", isDirectory: true)
        try fm.createDirectory(at: candidate, withIntermediateDirectories: false)
        try Runtime.run("/usr/bin/tar", ["-xzf", template.path, "-C", candidate.path], action: "展开客户端启动组件")
        let resources = candidate.appendingPathComponent("Contents/Resources")
        let config = resources.appendingPathComponent("Settings.plist")
        try Data(contentsOf: runtime.settingsURL).write(to: config, options: .atomic)
        guard let shell = generator.url(forResource: "shell32-\(runtime.engine.rawValue)", withExtension: "dll") else {
            throw LauncherFailure("缺少 Wine \(runtime.engine.rawValue) 的原生附件模块。")
        }
        try fm.copyItem(at: shell, to: resources.appendingPathComponent("shell32.dll"))
        let plist = candidate.appendingPathComponent("Contents/Info.plist")
        try Runtime.run("/usr/bin/plutil", ["-replace", "LSMinimumSystemVersion", "-string",
                                            runtime.engine.minimumSystem, plist.path], action: "设置系统要求")
        guard let identifier = binding?.identifier ?? runtime.bundle.bundleIdentifier else {
            throw LauncherFailure("缺少客户端标识。")
        }
        try Runtime.run("/usr/bin/plutil", ["-replace", "CFBundleIdentifier", "-string", identifier, plist.path],
                        action: "设置客户端标识")
        if let binding {
            try binding.write(in: candidate)
        } else {
            // Keep the standalone app self-contained, including its first-launch payload.
            let original = runtime.bundle.bundleURL.appendingPathComponent("Contents/Resources")
            for name in ["Engine", "PengLab.tar", "Generic.icns"] {
                let destination = resources.appendingPathComponent(name)
                if name == "Generic.icns" { try fm.removeItem(at: destination) }
                try Runtime.run("/bin/cp", ["-cR", original.appendingPathComponent(name).path, destination.path],
                                action: "保留独立版资源")
            }
        }
        let engine = runtime.engineDirectory.appendingPathComponent("MetalSharp-Wine.app")
        try Runtime.run("/bin/sh", [layout.path, engine.path, candidate.path], action: "组装并验证 Wine")
        // The shipped template is signed before Wine is available.
        try fm.createSymbolicLink(atPath: candidate.appendingPathComponent("Contents/MacOS/wine").path,
                                  withDestinationPath: "../Resources/Wine/lib/wine/aarch64-unix/wine")
        report("正在验证生成的应用", nil)
        try Runtime.run("/usr/bin/codesign", ["--force", "--sign", "-", candidate.path], action: "签名客户端应用")
        try Runtime.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", candidate.path], action: "验证客户端应用")
        return candidate
    }

    private static func makeIcon(installer: URL, client: URL, data: URL) -> String? {
        let destination = data.appendingPathComponent("ClientIcon.png")
        do {
            let image = try ExecutableIcon(url: installer).largest()
            // Small installer icons may belong to the setup program itself.
            guard max(image.width, image.height) >= 1024 else { throw IconFailure("安装包未提供高清客户端图标") }
            try ClientIcon.save(ClientIcon.normalized(image), to: destination)
            return nil
        } catch {
            let installerIssue = error.localizedDescription
            do {
                let image = try ExecutableIcon(url: client).largest()
                try ClientIcon.save(ClientIcon.normalized(image), to: destination)
                return nil
            } catch {
                return "已导出鹏实 e，使用通用图标。安装包：\(installerIssue)。客户端：\(error.localizedDescription)。"
            }
        }
    }

    @MainActor
    private static func reporter(_ progress: @escaping (String, Double?) -> Void) -> StatusReport {
        { message, fraction in
            DispatchQueue.main.async { progress(message, fraction.map { min(1, max(0, $0)) }) }
        }
    }
}
