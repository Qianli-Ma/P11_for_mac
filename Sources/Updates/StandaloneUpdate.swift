import Foundation
import Security

struct StandaloneUpdate {
    // A separate GitHub tag keeps these patches out of Packager's releases/latest.
    static let tag = "p11-standalone"
    let build: Int
    let archive: URL
    let signature: URL
    private let includesMenu: Bool

    @concurrent
    static func installAtLaunch(runtime: Runtime) async throws -> Bool {
        let installed = runtime.bundle.bundleURL.resolvingSymlinksInPath()
        guard let patch = try await lookup(runtime: runtime, source: runtime.bundle) else {
            NSLog("P11 独立安装版 Wine %@ 已检查，无新构建", runtime.engine.rawValue)
            return false
        }
        let root = try ReleaseInstall.stagingDirectory(beside: installed)
        do {
            let staged = try await patch.stage(runtime: runtime, source: runtime.bundle, in: root)
            if FileManager.default.fileExists(atPath: runtime.prefix.path),
               try !runtime.waitForWineExit(timeout: .seconds(1)) {
                throw ReleaseIssue("原 Wine 会话仍在运行，请退出后再试。")
            }
            try ReleaseInstall.install(staged: staged, installed: installed, root: root)
            NSLog("P11 独立安装版已验证构建 %d，准备替换并重启", patch.build)
            return true
        } catch {
            ReleaseInstall.clean(root)
            throw error
        }
    }

    // Packager can update the same path twice in one session. Bundle caches Info.plist.
    private struct Version: Decodable {
        let CFBundleVersion: String
        let CFBundleShortVersionString: String

        init(at app: URL) throws {
            let info = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
            self = try PropertyListDecoder().decode(Self.self, from: info)
        }
    }

    static func lookup(runtime: Runtime, source: Bundle) async throws -> Self? {
        let endpoint = try LauncherRelease.repositoryURL(in: source)
            .appendingPathComponent("releases/tags/\(tag)")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 6
        configuration.timeoutIntervalForResource = 10
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let data = try await LauncherRelease.download(endpoint, session: session)
        let release = try JSONDecoder().decode(LauncherRelease.self, from: data)
        let installed = try Version(at: runtime.bundle.bundleURL)
        guard let current = Int(installed.CFBundleVersion), current > 0 else { throw ReleaseIssue("独立安装版构建号无效。") }
        return try select(in: release, engine: runtime.engine, current: current)
    }

    static func select(in release: LauncherRelease, engine: WineEngine, current: Int) throws -> Self? {
        guard !release.draft, release.tag_name == tag else { throw ReleaseIssue("独立安装版更新源不匹配。") }
        // Older updaters extract only five files, so menu patches use a distinct prefix.
        let variant = engine == .wine10 ? "Wine10-b" : "Wine11-b"
        let menuPrefix = "P11-Menu-" + variant
        let prefixes = ["P11-" + variant, menuPrefix]
        var packages = [Int: String]()
        for asset in release.assets {
            let name = asset.name
            guard name.hasSuffix(".zip"), let prefix = prefixes.first(where: { name.hasPrefix($0) }) else { continue }
            let number = name.dropFirst(prefix.count).dropLast(4)
            guard let build = Int(number), build > 0, String(build) == number else {
                throw ReleaseIssue("独立安装版更新包的构建号无效：\(name)")
            }
            guard packages.updateValue(name, forKey: build) == nil else {
                throw ReleaseIssue("Wine \(engine.rawValue) 的构建 \(build) 有多个独立安装版更新包。")
            }
        }
        guard let (build, name) = packages.max(by: { $0.key < $1.key }) else {
            throw ReleaseIssue("缺少 Wine \(engine.rawValue) 的独立安装版更新包。")
        }
        guard build > current else { return nil }
        return try Self(build: build, archive: release.asset(name), signature: release.asset(name + ".sig"),
                        includesMenu: name.hasPrefix(menuPrefix))
    }

    @concurrent
    func stage(runtime: Runtime, source: Bundle, in root: URL) async throws -> URL {
        guard let key = source.url(forResource: "UpdatePublicKey", withExtension: "txt") else {
            throw ReleaseIssue("找不到独立安装版更新公钥。")
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 45
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        async let zip = LauncherRelease.download(archive, session: session)
        async let sig = LauncherRelease.download(signature, session: session)
        let bytes = try await (zip, sig)
        try ReleaseInstall.verify(archive: bytes.0, signature: bytes.1, publicKey: Data(contentsOf: key))
        NSLog("P11 独立安装版 %@ 已验签，%d 字节", archive.lastPathComponent, bytes.0.count)
        return try assemble(bytes.0, runtime: runtime, in: root)
    }

    private func assemble(_ verifiedArchive: Data, runtime: Runtime, in root: URL) throws -> URL {
        let app = runtime.bundle
        let version = try Version(at: app.bundleURL).CFBundleShortVersionString
        guard let id = app.bundleIdentifier, WineEngine.portableEngine(for: id) == runtime.engine else {
            throw ReleaseIssue("无法确认原独立安装版的应用标识和版本。")
        }
        let rule = "anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] "
            + "and certificate leaf[field.1.2.840.113635.100.6.1.13] "
            + "and certificate leaf[subject.OU] = \"GGM8M63XBU\" and identifier \"\(id)\""
        let check = ["--verify", "--deep", "--strict", "-R=" + rule]
        try Runtime.run("/usr/bin/codesign", check + [app.bundlePath], action: "验证原独立安装版 Developer ID")
        let zip = root.appendingPathComponent("patch.zip")
        try verifiedArchive.write(to: zip, options: .withoutOverwriting)
        let staged = root.appendingPathComponent(app.bundleURL.lastPathComponent)
        try Runtime.run("/bin/cp", ["-cR", app.bundlePath, staged.path], action: "复制原独立安装版")
        // Only the launcher's thin Wine layout changes. Keep the verified engine intact.
        var files = ["Contents/Info.plist", "Contents/MacOS/P11", "Contents/Helpers/relaunch",
                     "Contents/Resources/UpdatePublicKey.txt", "Contents/_CodeSignature/CodeResources"]
        if includesMenu {
            files += ["Contents/Resources/Wine/lib/wine/aarch64-unix/winemac.so",
                      "Contents/Resources/Wine/lib/wine/aarch64-windows/winemac.drv",
                      "Contents/Resources/Wine/lib/wine/i386-windows/winemac.drv"]
        }
        try Runtime.run("/usr/bin/unzip", ["-oq", zip.path] + files + ["-d", staged.path],
                        action: "展开独立安装版更新包")
        try Runtime.run("/usr/bin/codesign", check + [staged.path], action: "验证重组后的独立安装版和 Developer ID")
        guard let candidate = Bundle(url: staged), candidate.bundleIdentifier == id,
              candidate.object(forInfoDictionaryKey: "CFBundleVersion") as? String == String(build),
              candidate.object(forInfoDictionaryKey: "LSMinimumSystemVersion") as? String == runtime.engine.minimumSystem,
              let next = candidate.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              try LauncherVersion(next) >= LauncherVersion(version) else {
            throw ReleaseIssue("独立安装版更新包的标识、系统要求或版本不匹配。")
        }
        return staged
    }

    // Used only for choosing between local repackaging and the signed update path.
    static func isLocallySigned(at url: URL) throws -> Bool {
        var code: SecStaticCode?
        var info: CFDictionary?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, [], &info) == errSecSuccess,
              let fields = info as? [String: Any],
              let flags = fields[kSecCodeInfoFlags as String] as? UInt32 else {
            throw ReleaseIssue("无法识别独立安装版签名。")
        }
        return SecCodeSignatureFlags(rawValue: flags).contains(.adhoc)
    }
}
