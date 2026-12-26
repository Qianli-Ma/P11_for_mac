import AppKit
import os

@MainActor
enum ToolUpdate {
    enum Result {
        case current(String)
        case available(LauncherRelease)
    }

    static func lookup() async throws -> Result {
        let app = Bundle.main
        guard let version = app.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            throw ReleaseIssue("找不到版本。请打开完整的 P11 Packager.app。")
        }
        guard let release = try await LauncherRelease.latest(in: app) else {
            return .current("暂无正式发行版")
        }
        guard try LauncherVersion(release.versionText) > LauncherVersion(version) else {
            return .current("P11 Packager 已是最新版本（\(version)）")
        }
        return .available(release)
    }

    // Returns nil once the relaunch helper has taken ownership of the update.
    static func install(_ release: LauncherRelease, from window: NSWindow,
                        progress: @escaping @Sendable (String, Double?) -> Void) async throws -> String? {
        let app = Bundle.main
        guard let version = app.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let identifier = app.bundleIdentifier else {
            throw ReleaseIssue("找不到版本或应用标识。请打开完整的 P11 Packager.app。")
        }
        let archiveURL = try release.asset(ReleaseInstall.archiveName)
        let signatureURL = try release.asset(ReleaseInstall.archiveName + ".sig")
        guard await confirm(release, installedVersion: version, from: window) else { return "已取消工具更新" }
        guard let keyURL = app.url(forResource: "UpdatePublicKey", withExtension: "txt") else {
            throw ReleaseIssue("发行公钥缺失。")
        }
        let publicKey = try Data(contentsOf: keyURL)
        let installed = app.bundleURL.resolvingSymlinksInPath()
        let root = try ReleaseInstall.stagingDirectory(beside: installed)
        do {
            progress("正在下载 P11 Packager 更新", nil)
            let meter = UpdateDownload { progress("正在下载 P11 Packager 更新", $0) }
            async let archive = LauncherRelease.download(archiveURL, delegate: meter)
            async let signature = LauncherRelease.download(signatureURL)
            let bytes = try await (archive, signature)
            progress("正在校验并解包 P11 Packager 更新", nil)
            let staged = try await Task.detached {
                try ReleaseInstall.verifyAndStage(archive: bytes.0, signature: bytes.1, publicKey: publicKey,
                                                 at: root, identifier: identifier, version: release.versionText)
            }.value
            progress("正在安装更新并重新启动 P11 Packager", nil)
            try ReleaseInstall.install(staged: staged, installed: installed, root: root)
        } catch {
            ReleaseInstall.clean(root)
            throw error
        }
        return nil
    }

    private static func confirm(_ release: LauncherRelease, installedVersion: String, from window: NSWindow) async -> Bool {
        let alert = NSAlert()
        alert.messageText = "将 P11 Packager 更新至 \(release.versionText)？"
        alert.informativeText = "当前版本 \(installedVersion)。安装完成后将重新启动 P11 Packager。"
        alert.addButton(withTitle: "安装并重新启动")
        alert.addButton(withTitle: "取消")
        let notes = release.body?.trimmingCharacters(in: .whitespacesAndNewlines)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 360, height: 140))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        let text = NSTextView(frame: scroll.contentView.bounds)
        text.string = notes.flatMap { $0.isEmpty ? nil : $0 } ?? "该版本未提供更新说明。"
        text.font = .systemFont(ofSize: NSFont.systemFontSize)
        text.isEditable = false
        text.isVerticallyResizable = true
        text.autoresizingMask = [.width]
        text.textContainer?.widthTracksTextView = true
        text.textContainerInset = NSSize(width: 6, height: 6)
        text.setAccessibilityLabel("更新说明")
        scroll.documentView = text
        alert.accessoryView = scroll
        return await alert.beginSheetModal(for: window) == .alertFirstButtonReturn
    }
}

private final class UpdateDownload: NSObject, URLSessionTaskDelegate {
    private let progress: @Sendable (Double) -> Void
    private let observation = OSAllocatedUnfairLock<NSKeyValueObservation?>(initialState: nil)

    init(progress: @escaping @Sendable (Double) -> Void) {
        self.progress = progress
    }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        let observer = task.observe(\.countOfBytesReceived, options: [.old, .new]) { [progress] task, change in
            let expected = task.countOfBytesExpectedToReceive
            guard expected > 0, let received = change.newValue else { return }
            let fraction = Double(received) / Double(expected)
            guard Int(fraction * 100) != Int(Double(change.oldValue ?? 0) / Double(expected) * 100) else { return }
            progress(fraction)
        }
        observation.withLock { $0 = observer }
    }
}
