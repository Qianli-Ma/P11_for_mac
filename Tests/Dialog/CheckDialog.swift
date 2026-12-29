import AppKit

// This executable drives its own AppKit windows. It never controls another process.
@main @MainActor struct CheckDialog {
    static func main() throws {
        let app = NSApplication.shared
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let out = URL(fileURLWithPath: CommandLine.arguments[2])
        let engine = "Wine " + CommandLine.arguments[3] + ".0"
        let release = try JSONDecoder().decode(LauncherRelease.self, from: Data(contentsOf: url))
        let log = StandaloneNotes.release(body: release.body, build: 20)
        precondition(log.version == "1.2.4" && log.lines.count == 4)
        let asset = try release.asset("P11-Menu-Wine\(CommandLine.arguments[3])-b20.zip")
        let size = release.assets.first { $0.browser_download_url == asset }!.size
        precondition(size == (engine == "Wine 10.0" ? 987100 : 987094))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        if CommandLine.arguments.count == 5 {
            guard let icon = NSImage(contentsOfFile: CommandLine.arguments[4]) else { fatalError("missing icon") }
            app.applicationIconImage = icon
        }
        app.setActivationPolicy(.regular)
        func offer() -> StandaloneDialog {
            StandaloneDialog(current: "1.2.3", target: "1.2.4", engine: engine, size: size, notes: log.lines,
                             history: StandaloneNotes.history(before: "1.2.4"))
        }
        let dialog = offer()
        precondition(!dialog.automatic)
        onModal { window in
            precondition(button("以后自动安装更新", window).state == .off)
            let text = views(window.contentView!).compactMap { $0 as? NSTextView }.first!
            precondition(text.string.contains("二维码") && !text.string.contains("1.2.3"))
            snapshot(window, out, "offer")
            button("历史版本", window).performClick(nil)
            precondition(text.string.contains("1.2.3") && text.string.contains("1.2.2"))
            snapshot(window, out, "history")
            button("稍后提醒", window).performClick(nil)
        }
        precondition(!dialog.confirm() && !dialog.automatic)
        let second = offer()
        onModal { window in
            precondition(button("以后自动安装更新", window).state == .off)
            button("以后自动安装更新", window).performClick(nil)
            button("安装并重新启动", window).performClick(nil)
        }
        precondition(second.confirm() && second.automatic)
        var cancelled = false
        second.beginDownload { cancelled = true }
        second.progress(0.4)
        let downloading = app.windows.first { $0.isVisible && $0.title == "鹏实 e 软件更新" }!
        let meter = views(downloading.contentView!).compactMap { $0 as? NSProgressIndicator }.first!
        precondition(meter.doubleValue == 0.4)
        snapshot(downloading, out, "progress")
        button("取消下载", downloading).performClick(nil)
        precondition(cancelled)
        second.close()
        let latest = StandaloneNotes.installed(version: "1.2.5")
        for updated in [true, false] {
            let notes = StandaloneDialog(current: "1.2.5", target: "1.2.5", engine: engine, size: nil,
                                         notes: latest.lines, history: StandaloneNotes.history(before: "1.2.5"))
            onModal { window in
                let labels = views(window.contentView!).compactMap { ($0 as? NSTextField)?.stringValue }
                precondition(labels.contains(updated ? "已更新至 1.2.5" : "鹏实 e 更新日志"))
                snapshot(window, out, updated ? "updated" : "about")
                button("好", window).performClick(nil)
            }
            notes.showNotes(updated: updated)
        }
        print("PASS", ProcessInfo.processInfo.operatingSystemVersionString, engine, "offer history later opt-in confirm progress cancel updated about")
    }

    static func views(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(views) }
    static func button(_ title: String, _ window: NSWindow) -> NSButton {
        views(window.contentView!).compactMap { $0 as? NSButton }.first { $0.title.hasPrefix(title) && !$0.isHiddenOrHasHiddenAncestor }!
    }

    static func onModal(_ run: @escaping @MainActor (NSWindow) -> Void) {
        RunLoop.main.perform(inModes: [.modalPanel]) {
            MainActor.assumeIsolated { run(NSApp.modalWindow!) }
        }
    }

    static func snapshot(_ window: NSWindow, _ out: URL, _ name: String) {
        let view = window.contentView!
        view.layoutSubtreeIfNeeded()
        for field in views(view).compactMap({ $0 as? NSTextField }) where !field.isHiddenOrHasHiddenAncestor {
            precondition(field.frame.width + 1 >= field.fittingSize.width, field.stringValue)
        }
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name + ".png"))
    }
}
