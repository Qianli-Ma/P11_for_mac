import AppKit
import Darwin
import Foundation

@main
struct LocalUpdate {
    @MainActor
    static func main() async {
        do { try await install() }
        catch {
            FileHandle.standardError.write(Data("本地升级失败：\(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    @MainActor
    private static func install() async throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 4 else {
            throw ReleaseIssue("用法：p11-local-update 已安装的P11.app 小包.zip 目标版本")
        }
        let installed = URL(fileURLWithPath: arguments[1]).resolvingSymlinksInPath()
        let archive = URL(fileURLWithPath: arguments[2])
        let target = try LauncherVersion(arguments[3])
        let parent = Darwin.open(installed.deletingLastPathComponent().path, O_RDONLY | O_CLOEXEC)
        guard parent >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { close(parent) }
        guard flock(parent, LOCK_EX | LOCK_NB) == 0 else {
            throw ReleaseIssue("无法锁定应用目录（\(String(cString: strerror(errno)))）。")
        }
        guard let app = Bundle(url: installed), app.bundleIdentifier == "org.p11.launcher",
              let currentText = app.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let key = app.url(forResource: "UpdatePublicKey", withExtension: "txt") else {
            throw ReleaseIssue("找不到已安装的 P11、当前版本或发行公钥。")
        }
        let current = try LauncherVersion(currentText)
        guard target >= current else { throw ReleaseIssue("目标版本低于已安装版本 \(currentText)。") }
        if target == current {
            print("已安装 P11 \(currentText)。")
            return
        }
        let data = try dataDirectory()
        let drive = data.appendingPathComponent("prefix/drive_c").resolvingSymlinksInPath()
        let record = data.appendingPathComponent("client-path.txt")
        guard FileManager.default.fileExists(atPath: record.path) else {
            throw ReleaseIssue("找不到已安装客户端的路径记录。请使用该应用原来的数据目录：\(data.path)")
        }
        let relative = try String(contentsOf: record, encoding: .utf8)
        let client = drive.appendingPathComponent(relative).resolvingSymlinksInPath()
        guard client.path.hasPrefix(drive.path + "/"), FileManager.default.fileExists(atPath: client.path),
              let executable = app.executableURL else {
            throw ReleaseIssue("找不到原安装的客户端或启动器。请确认数据目录与平时启动时一致。")
        }

        try requireStopped(app: installed, executable: executable, client: client)
        let root = try ReleaseInstall.stagingDirectory(beside: installed)
        var keepStaging = false
        defer { if !keepStaging { ReleaseInstall.clean(root) } }
        let staged = try await Bootstrap.stageUpdate(
            archive: Data(contentsOf: archive), signature: Data(contentsOf: archive.appendingPathExtension("sig")),
            publicKey: Data(contentsOf: key), at: root, identifier: "org.p11.launcher", version: arguments[3])
        try requireStopped(app: installed, executable: executable, client: client)
        try ReleaseInstall.exchange(installed, staged)
        do {
            let launch = Process()
            launch.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            launch.arguments = ["-n", "--env", "P11_DATA_DIRECTORY=" + data.path, installed.path]
            try launch.run()
            launch.waitUntilExit()
            guard launch.terminationReason == .exit, launch.terminationStatus == 0 else {
                throw ReleaseIssue("无法打开升级后的 P11（退出码 \(launch.terminationStatus)）。")
            }
        } catch {
            do { try ReleaseInstall.exchange(installed, staged) }
            catch {
                keepStaging = true
                throw ReleaseIssue("无法恢复旧应用：\(error.localizedDescription)。旧应用保存在 \(staged.path)。")
            }
            throw error
        }
        print("已验证并组装 P11 \(arguments[3])，已在原路径安装并请求重新打开。")
    }

    // Match the launcher's data-directory convention without creating any directories.
    private static func dataDirectory() throws -> URL {
        if let path = ProcessInfo.processInfo.environment["P11_DATA_DIRECTORY"] {
            guard path.hasPrefix("/") else { throw ReleaseIssue("P11_DATA_DIRECTORY 需要绝对路径。") }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                           appropriateFor: nil, create: false).appendingPathComponent("P11")
    }

    @MainActor
    private static func requireStopped(app: URL, executable: URL, client: URL) throws {
        let runningMessage = "P11 或该数据目录的客户端仍在运行。请正常退出 P11 后重试。"
        guard !NSWorkspace.shared.runningApplications.contains(where: {
            !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == app.path
        }) else { throw ReleaseIssue(runningMessage) }

        // Wine's server can still hold the executable after the launcher has quit.
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        task.arguments = ["-nP", "-t", "--", executable.path, client.path]
        task.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        task.standardError = errors
        try task.run()
        let details = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        task.waitUntilExit()
        guard task.terminationReason == .exit, details.isEmpty else {
            throw ReleaseIssue("无法确认 P11 已退出。\n" + details)
        }
        switch task.terminationStatus {
        case 0: throw ReleaseIssue(runningMessage)
        case 1: return
        default: throw ReleaseIssue("无法确认 P11 已退出（lsof 退出码 \(task.terminationStatus)）。")
        }
    }
}
