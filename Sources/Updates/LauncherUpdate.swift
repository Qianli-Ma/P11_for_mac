import AppKit
import Foundation

@MainActor
enum LauncherUpdate {
    static func check(from window: NSWindow, beforeInstall: () async throws -> Void) async -> Bool {
        do { return try await perform(from: window, beforeInstall: beforeInstall) }
        catch {
            await message("启动器更新失败", error.localizedDescription, from: window)
            return false
        }
    }

    private static func perform(from window: NSWindow, beforeInstall: () async throws -> Void) async throws -> Bool {
        let app = Bundle.main
        guard let release = try await LauncherRelease.latest(in: app) else {
            await message("暂无正式发行版", "该仓库尚未提供正式 Release。", from: window)
            return false
        }
        guard let installedVersion = app.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let identifier = app.bundleIdentifier else { throw ReleaseIssue("当前应用版本信息缺失。") }
        guard try LauncherVersion(release.versionText) > LauncherVersion(installedVersion) else {
            await message("启动器已是最新版本", "当前 \(installedVersion)，正式发行版 \(release.versionText)。", from: window)
            return false
        }
        let zipURL = try release.asset(ReleaseInstall.archiveName)
        let sigURL = try release.asset(ReleaseInstall.archiveName + ".sig")
        let alert = NSAlert()
        alert.messageText = "更新 P11 至 \(release.versionText)？"
        let notes = release.body ?? ""
        alert.informativeText = notes.isEmpty ? "该版本未提供更新说明。" : notes
        alert.addButton(withTitle: "安装并重新启动")
        alert.addButton(withTitle: "取消")
        guard await alert.beginSheetModal(for: window) == .alertFirstButtonReturn else { return false }
        async let archive = LauncherRelease.download(zipURL)
        async let signature = LauncherRelease.download(sigURL)
        guard let keyURL = app.url(forResource: "UpdatePublicKey", withExtension: "txt") else {
            throw ReleaseIssue("发行公钥缺失。")
        }
        let installed = app.bundleURL
        let root = try ReleaseInstall.stagingDirectory(beside: installed)
        do {
            let bytes = try await (archive, signature)
            let key = try Data(contentsOf: keyURL)
            let staged = try await Task.detached {
                try await Bootstrap.stageUpdate(archive: bytes.0, signature: bytes.1, publicKey: key,
                                                at: root, identifier: identifier, version: release.versionText)
            }.value
            try await beforeInstall()
            try ReleaseInstall.install(staged: staged, installed: installed, root: root)
        } catch {
            ReleaseInstall.clean(root)
            throw error
        }
        return true
    }

    private static func message(_ title: String, _ detail: String, from window: NSWindow) async {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        await alert.beginSheetModal(for: window)
    }
}
