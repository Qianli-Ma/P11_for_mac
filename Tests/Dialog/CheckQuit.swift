import AppKit

@main @MainActor struct CheckQuit {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let bundle = Bundle(path: CommandLine.arguments[1])!
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let runtime = try Runtime(bundle: bundle, root: root, cacheRoot: root, engine: .wine17)
        try fm.createDirectory(at: runtime.wine.deletingLastPathComponent(), withIntermediateDirectories: true)
        // wineboot returns 1 when it cannot close the windows in the session.
        try fm.createSymbolicLink(at: runtime.wine, withDestinationURL: URL(fileURLWithPath: "/usr/bin/false"))
        let observer = Process()
        observer.executableURL = URL(fileURLWithPath: "/bin/cat")
        let pipe = Pipe()
        observer.standardInput = pipe
        try observer.run()
        defer {
            pipe.fileHandleForWriting.closeFile()
            observer.waitUntilExit()
        }
        do {
            try runtime.shutdown(clientProcess: nil, watcher: observer)
            fatalError("An unconfirmed exit must not be reported as successful")
        } catch let error as SessionEndRejected {
            precondition(observer.isRunning)
            guard error.localizedDescription == "Wine 未能结束会话（退出码 1）。请检查是否有待处理的窗口，再重试退出。" else {
                print("FAIL unexpected session status:", error.localizedDescription)
                exit(1)
            }
            click("取消退出")
            precondition(!error.confirmRetry())
            click("重试退出")
            precondition(error.confirmRetry())
        }
        try fm.removeItem(at: root)
        print("PASS blocked quit keeps observer alive, defaults to cancel and offers explicit retry")
    }

    static func click(_ title: String) {
        RunLoop.main.perform(inModes: [.modalPanel]) {
            MainActor.assumeIsolated {
                let window = NSApp.modalWindow!
                let buttons = CheckQuit.descendants(window.contentView!).compactMap { $0 as? NSButton }
                let cancel = buttons.first { $0.title == "取消退出" }!
                precondition(window.defaultButtonCell === cancel.cell)
                buttons.first { $0.title == title }!.performClick(nil)
            }
        }
    }

    static func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(descendants)
    }
}
