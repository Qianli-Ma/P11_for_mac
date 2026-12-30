import AppKit
import Security

enum ClientAbout {
    @MainActor
    static func run(_ alert: NSAlert, onFeedback: () -> Void) -> NSApplication.ModalResponse {
        // Append after the edition-specific buttons to preserve their update actions.
        let feedback = alert.addButton(withTitle: "反馈问题…")
        let response = alert.runModal()
        if response.rawValue == feedback.tag { onFeedback() }
        return response
    }

    @MainActor
    static func alert(runtime: Runtime, client: URL?, updateStatus: String?) -> NSAlert {
        let bundle = runtime.bundle
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "版本缺失"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "构建号缺失"
        let portable = WineEngine.portableEngine(for: bundle.bundleIdentifier) != nil
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let macOS = "\(system.majorVersion).\(system.minorVersion)"
            + (system.patchVersion == 0 ? "" : ".\(system.patchVersion)")
        let rows = [
            ("Windows 客户端", clientVersion(client)),
            ("打包工具", "P11 Packager \(version)"),
            ("Wine 内核", "MetalSharp Wine \(runtime.engine.rawValue)"),
            ("打包方式", portable ? "独立安装版" : "自行打包版"),
            ("应用签名", signature(at: bundle.bundleURL)),
            ("当前系统", "macOS \(macOS)")
        ]
        let grid = NSGridView(views: rows.map { name, value in
            let label = NSTextField(labelWithString: name)
            label.textColor = .secondaryLabelColor
            let field = NSTextField(labelWithString: value)
            field.isSelectable = true
            return [label, field]
        })
        grid.column(at: 0).xPlacement = .trailing
        grid.columnSpacing = 14
        grid.rowSpacing = 6
        grid.setFrameSize(grid.fittingSize)

        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.messageText = "鹏实 e for Mac"
        alert.informativeText = "版本 \(version)（构建 \(build)）"
        if let updateStatus { alert.informativeText += "\n" + updateStatus }
        alert.accessoryView = grid
        alert.addButton(withTitle: "好")
        return alert
    }

    private static func clientVersion(_ client: URL?) -> String {
        guard let client else { return "尚未安装" }
        do { return try ExecutableIcon(url: client).productVersion() ?? "未提供版本号" }
        catch { return "读取失败（\(error.localizedDescription)）" }
    }

    private static func signature(at url: URL) -> String {
        var code: SecStaticCode?
        var info: CFDictionary?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, [], &info) == errSecSuccess,
              let fields = info as? [String: Any] else { return "无法读取签名" }
        guard fields[kSecCodeInfoIdentifier as String] != nil else { return "未签名" }
        guard let flags = fields[kSecCodeInfoFlags as String] as? UInt32 else { return "无法读取签名标记" }
        if SecCodeSignatureFlags(rawValue: flags).contains(.adhoc) { return "本机临时签名" }

        // Identify the signer without hashing the multi-gigabyte Wine and client resources.
        let rule = "anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] "
                 + "and certificate leaf[field.1.2.840.113635.100.6.1.13]"
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
              let requirement else { return "无法创建签名检查条件" }
        switch SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSDoNotValidateResources), requirement) {
        case errSecSuccess: return "Developer ID"
        case errSecCSReqFailed: return "其他证书签名"
        case let status: return "签名检查失败（\(status)）"
        }
    }
}
