import AppKit

// Exercise the real modal buttons. Stop at the URL boundary without starting a browser.
@main @MainActor struct CheckCrash {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let bundle = Bundle(path: CommandLine.arguments[1])!
        let root = FileManager.default.temporaryDirectory
        let runtime = try Runtime(bundle: bundle, root: root, cacheRoot: root)
        let client = root.appendingPathComponent("private-user/missing-file.exe")
        let message = "客户端已退出（退出码 5）。\n图标：/Users/private-user/private-document"
        precondition(ClientCrash(reason: .exit, status: 0) == nil)
        let crash = ClientCrash(reason: .exit, status: 5)!
        precondition(crash.reason == "退出码 5")
        click("好")
        let dismissed = try crash.prompt(runtime: runtime, client: client, message: message)
        precondition(dismissed == nil)

        click("在 GitHub 上反馈…")
        let url = try crash.prompt(runtime: runtime, client: client, message: message)!
        let page = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        precondition(page.scheme == "https" && page.host == "github.com")
        precondition(page.path == "/Qianli-Ma/P11_for_mac/issues/new")
        let fields = Dictionary(uniqueKeysWithValues: page.queryItems!.map { ($0.name, $0.value!) })
        precondition(fields.count == 2)
        precondition(fields["title"] == "鹏实 e 意外退出（退出码 5，Wine \(CommandLine.arguments[2])）")
        let body = fields["body"]!
        precondition(body.contains("退出码 5") && body.contains("Windows 客户端 版本读取失败"))
        precondition(body.contains("P11 Packager 1.2.5（构建 21，\(CommandLine.arguments[3])）"))
        precondition(body.contains("MetalSharp Wine \(CommandLine.arguments[2])") && body.contains("macOS "))
        precondition(!body.contains("private-") && !body.contains("/Users/") && !body.contains(root.path))
        let signal = ClientCrash(reason: .uncaughtSignal, status: 11)!
        precondition(signal.reason == "终止信号 11")
        let repo = try LauncherRelease.repositoryURL(in: bundle)
        precondition(repo.absoluteString == "https://api.github.com/repos/Qianli-Ma/P11_for_mac")
        print("PASS", CommandLine.arguments[2], CommandLine.arguments[3], "dismiss, report, privacy, exit and signal")
    }

    static func click(_ title: String) {
        RunLoop.main.perform(inModes: [.modalPanel]) {
            MainActor.assumeIsolated {
                let window = NSApp.modalWindow!
                let buttons = descendants(window.contentView!).compactMap { $0 as? NSButton }
                let ok = buttons.first { $0.title == "好" }!
                precondition(window.defaultButtonCell === ok.cell)
                buttons.first { $0.title == title }!.performClick(nil)
            }
        }
    }

    static func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(descendants)
    }
}
