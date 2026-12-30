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
        let report = ClientFeedback.crash(crash, message: message)
        click("好")
        let dismissed = try report.prompt(runtime: runtime, client: client)
        precondition(dismissed == nil)

        click("在 GitHub 上反馈…")
        let url = try report.prompt(runtime: runtime, client: client)!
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

        click("取消", defaultTitle: "取消")
        let cancelled = try ClientFeedback.problem.prompt(runtime: runtime, client: client)
        precondition(cancelled == nil)
        click("在 GitHub 上反馈…", defaultTitle: "取消")
        let manual = try ClientFeedback.problem.prompt(runtime: runtime, client: client)!
        let draft = URLComponents(url: manual, resolvingAgainstBaseURL: false)!
        precondition(draft.scheme == "https" && draft.host == "github.com" && draft.path == page.path)
        let items = Dictionary(uniqueKeysWithValues: draft.queryItems!.map { ($0.name, $0.value!) })
        precondition(items.count == 2 && items["title"] == "鹏实 e 问题反馈（Wine \(CommandLine.arguments[2])）")
        let description = items["body"]!
        precondition(description.contains("### 复现步骤") && description.contains("### 预期结果") && description.contains("### 实际结果"))
        precondition(!description.contains("退出") && !description.contains("private-") && !description.contains("/Users/"))
        precondition(description.contains("P11 Packager 1.2.5（构建 21，\(CommandLine.arguments[3])）"))
        precondition(description.contains("Windows 客户端 版本读取失败") && description.contains("macOS "))
        precondition(description.contains("MetalSharp Wine \(CommandLine.arguments[2])"))

        precondition(about(runtime, client, buttons: [], select: "反馈问题…") == nil)
        precondition(about(runtime, client, buttons: ["更新日志"], select: "反馈问题…") == nil)
        let updates = ["更新日志", "检查更新…"]
        precondition(about(runtime, client, buttons: updates, select: "反馈问题…") == nil)
        precondition(about(runtime, client, buttons: updates, select: "更新日志") == .alertSecondButtonReturn)
        precondition(about(runtime, client, buttons: updates, select: "检查更新…") == .alertThirdButtonReturn)
        precondition(about(runtime, client, buttons: updates, select: "好") == .alertFirstButtonReturn)
        print("PASS", CommandLine.arguments[2], CommandLine.arguments[3], "crash, manual feedback, privacy and About")
    }

    static func about(_ runtime: Runtime, _ client: URL, buttons: [String], select: String) -> NSApplication.ModalResponse? {
        let alert = ClientAbout.alert(runtime: runtime, client: client, updateStatus: nil)
        for title in buttons { alert.addButton(withTitle: title) }
        click(select)
        var opened = false
        let response = ClientAbout.run(alert) { opened = true }
        return opened ? nil : response
    }

    static func click(_ title: String, defaultTitle: String = "好") {
        RunLoop.main.perform(inModes: [.modalPanel]) {
            MainActor.assumeIsolated {
                let window = NSApp.modalWindow!
                let buttons = descendants(window.contentView!).compactMap { $0 as? NSButton }
                let ok = buttons.first { $0.title == defaultTitle }!
                precondition(window.defaultButtonCell === ok.cell)
                buttons.first { $0.title == title }!.performClick(nil)
            }
        }
    }

    static func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(descendants)
    }
}
