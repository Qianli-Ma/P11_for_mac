import AppKit

// Wait on the parent process before exchanging bundles so its Wine session can shut down.
let args = CommandLine.arguments
guard (4...5).contains(args.count), let pid = Int32(args[1]), pid > 1 else { exit(2) }
let installed = URL(fileURLWithPath: args[2])
let staged = URL(fileURLWithPath: args[3])
let root = URL(fileURLWithPath: args[0]).deletingLastPathComponent()
guard root.lastPathComponent.hasPrefix(".P11-update-"),
      installed.deletingLastPathComponent().standardizedFileURL.path == root.deletingLastPathComponent().standardizedFileURL.path,
      staged.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path + "/") else { exit(2) }
while kill(pid, 0) == 0 { usleep(250_000) }
do {
    try ReleaseInstall.exchange(installed, staged)
    do {
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        var openArgs = ["-n"]
        if let data = ProcessInfo.processInfo.environment["P11_DATA_DIRECTORY"] {
            openArgs += ["--env", "P11_DATA_DIRECTORY=" + data]
        }
        openArgs.append(installed.path)
        if args.count == 5 { openArgs += ["--args", ReleaseInstall.installerArgument, args[4]] }
        open.arguments = openArgs
        try open.run()
        open.waitUntilExit()
        guard open.terminationStatus == 0 else { throw ReleaseIssue("无法重新打开 \(installed.lastPathComponent)。") }
    } catch {
        try ReleaseInstall.exchange(installed, staged)
        throw error
    }
    ReleaseInstall.clean(root)
} catch {
    let alert = NSAlert()
    alert.messageText = "\(installed.lastPathComponent) 更新失败"
    alert.informativeText = error.localizedDescription + "\n请检查安装位置的写入权限。暂存目录：" + root.path
    alert.runModal()
    exit(1)
}
