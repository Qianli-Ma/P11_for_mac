import AppKit

struct ClientCrash {
    let reason: String

    init?(reason: Process.TerminationReason, status: Int32) {
        switch reason {
        case .exit where status == 0: return nil
        case .exit: self.reason = "退出码 \(status)"
        case .uncaughtSignal: self.reason = "终止信号 \(status)"
        @unknown default: self.reason = "未知终止原因，状态 \(status)"
        }
    }

    @MainActor
    func prompt(runtime: Runtime, client: URL, message: String) throws -> URL? {
        let alert = NSAlert()
        alert.messageText = "鹏实 e 意外退出"
        alert.informativeText = message + "\n\n反馈时会在浏览器中预填退出原因和版本信息。提交后内容将公开。"
        alert.addButton(withTitle: "好")
        alert.addButton(withTitle: "在 GitHub 上反馈…")
        NSApp.activate()
        guard alert.runModal() == .alertSecondButtonReturn else { return nil }
        return try issueURL(runtime: runtime, client: client)
    }

    private func issueURL(runtime: Runtime, client: URL) throws -> URL {
        let bundle = runtime.bundle
        let repo = try LauncherRelease.repositoryName(in: bundle)
        guard let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String else {
            throw LauncherFailure("无法读取打包工具的版本或构建号。")
        }
        // The browser receives the query before submission. Never include local error descriptions or paths.
        let windows: String
        do { windows = try ExecutableIcon(url: client).productVersion() ?? "未提供版本号" }
        catch { windows = "版本读取失败" }
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let edition = WineEngine.portableEngine(for: bundle.bundleIdentifier) == nil ? "自行打包版" : "独立安装版"
        let body = """
        ### 退出前的操作
        请补充复现步骤和出现频率，避免填写账号、聊天内容等隐私信息。

        ### 运行环境
        - \(reason)
        - Windows 客户端 \(windows)
        - P11 Packager \(version)（构建 \(build)，\(edition)）
        - MetalSharp Wine \(runtime.engine.rawValue)
        - macOS \(system.majorVersion).\(system.minorVersion).\(system.patchVersion)
        """
        var page = URLComponents()
        page.scheme = "https"
        page.host = "github.com"
        page.path = "/\(repo)/issues/new"
        page.queryItems = [
            URLQueryItem(name: "title", value: "鹏实 e 意外退出（\(reason)，Wine \(runtime.engine.rawValue)）"),
            URLQueryItem(name: "body", value: body)
        ]
        guard let url = page.url else { throw LauncherFailure("无法生成 GitHub 反馈链接。") }
        return url
    }
}
