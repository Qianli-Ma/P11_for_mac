import Foundation

enum Bootstrap {
    static func shell(in bundle: Bundle) -> URL? {
        bundle.url(forResource: "P11-shell", withExtension: "tar.gz")
    }

    static func install(_ shell: URL, runtime: Runtime, installer: URL?, report: @escaping StatusReport) async throws {
        let installed = runtime.bundle.bundleURL
        let root = try ReleaseInstall.stagingDirectory(beside: installed)
        do {
            let staged = try await assemble(shell, runtime: runtime, at: root, report: report)
            try Task.checkCancellation()
            try ReleaseInstall.install(staged: staged, installed: installed, root: root, installer: installer)
        } catch {
            ReleaseInstall.clean(root)
            throw error
        }
    }

    static func stageUpdate(archive: Data, signature: Data, publicKey: Data, at root: URL,
                            identifier: String, version: String) async throws -> URL {
        let incoming = try ReleaseInstall.verifyAndStage(archive: archive, signature: signature, publicKey: publicKey,
                                                        at: root, identifier: identifier, version: version)
        guard let bundle = Bundle(url: incoming) else { throw ReleaseIssue("发行包无效。") }
        guard let shell = shell(in: bundle) else { return incoming }
        return try await assemble(shell, runtime: Runtime(bundle: bundle), at: root, report: { _, _ in })
    }

    static func assemble(_ shell: URL, runtime: Runtime, at root: URL, report: @escaping StatusReport) async throws -> URL {
        let bundle = runtime.bundle
        guard let restore = bundle.url(forResource: "restore-shell", withExtension: nil) else {
            throw LauncherFailure("启动器缺少组装组件。")
        }
        try Runtime.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", bundle.bundlePath], action: "验证引导包")
        try await runtime.prepareCache(report: report)
        report("正在组装并验证完整启动器", nil)
        let engine = runtime.engineDirectory.appendingPathComponent("MetalSharp-Wine.app")
        let staged = root.appendingPathComponent("P11.app")
        try Runtime.run("/bin/sh", [restore.path, shell.path, engine.path, staged.path], action: "组装并验证完整启动器")
        guard let candidate = Bundle(url: staged),
              let identifier = bundle.bundleIdentifier, candidate.bundleIdentifier == identifier,
              ["CFBundleShortVersionString", "CFBundleVersion"].allSatisfy({ key in
                  guard let expected = bundle.object(forInfoDictionaryKey: key) as? String else { return false }
                  return candidate.object(forInfoDictionaryKey: key) as? String == expected
              }) else { throw LauncherFailure("完整启动器的应用标识或版本不匹配。") }
        return staged
    }
}
