import AppKit

@main @MainActor struct CheckQuit {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let bundle = Bundle(path: CommandLine.arguments[1])!
        for engine in [WineEngine.wine11, .wine17, .wine10] {
            try check(bundle, engine: engine)
        }
    }

    static func check(_ bundle: Bundle, engine: WineEngine) throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let runtime = try Runtime(bundle: bundle, root: root, cacheRoot: root, engine: engine)
        try fm.createDirectory(at: runtime.wine.deletingLastPathComponent(), withIntermediateDirectories: true)
        // wineboot returns 1 when it cannot close the windows in the session.
        try fm.createSymbolicLink(at: runtime.wine, withDestinationURL: URL(fileURLWithPath: "/usr/bin/false"))
        let client = root.appendingPathComponent("penglab.exe")
        do {
            try Bridge.prepareQuit(runtime, client: client)
            precondition(engine == .wine10, "Missing chat preparation for \(engine)")
        } catch let error as LauncherFailure {
            precondition(engine != .wine10 && error.localizedDescription.contains("主窗口已收起"))
        }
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
            precondition(engine != .wine10 && observer.isRunning)
            guard error.localizedDescription == "Wine 未能结束会话（退出码 1）。请检查是否有待处理的窗口，再重试退出。" else {
                print("FAIL unexpected session status:", error.localizedDescription)
                exit(1)
            }
            click("取消退出")
            precondition(!error.confirmRetry())
            click("重试退出")
            precondition(error.confirmRetry())
        } catch let error as LauncherFailure {
            precondition(engine == .wine10 && error.localizedDescription == "退出客户端失败（退出码 1）。")
        }
        try fm.removeItem(at: root)
        print("PASS", engine, "quit preparation and session rejection")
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
