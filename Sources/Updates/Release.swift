import Foundation
import CryptoKit
import Darwin
import os

struct ReleaseIssue: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

struct LauncherVersion: Comparable {
    let numbers: [Int]

    init(_ text: String) throws {
        let fields = text.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = fields.compactMap { part -> Int? in
            guard !part.isEmpty, part.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int(part)
        }
        guard numbers.count == 3, fields.count == 3 else {
            throw ReleaseIssue("版本号格式无效（\(text)），需要三段数字。")
        }
        self.numbers = numbers
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.numbers.lexicographicallyPrecedes(rhs.numbers)
    }
}

struct LauncherRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let browser_download_url: URL
        var size: Int?
    }
    let tag_name: String
    let body: String?
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]

    var versionText: String { tag_name.hasPrefix("v") ? String(tag_name.dropFirst()) : tag_name }

    static func repositoryURL(in app: Bundle) throws -> URL {
        let repo = try repositoryName(in: app)
        return URL(string: "https://api.github.com/repos/\(repo)")!
    }

    static func repositoryName(in app: Bundle) throws -> String {
        guard let configURL = app.url(forResource: "Settings", withExtension: "plist") else {
            throw ReleaseIssue("找不到 Settings.plist。")
        }
        let config = try PropertyListDecoder().decode(UpdateSettings.self, from: Data(contentsOf: configURL))
        let repo = config.ReleaseRepository
        guard !repo.isEmpty else {
            throw ReleaseIssue("尚未配置正式发行仓库。请在构建配置 Settings.plist 中填写 ReleaseRepository（owner/repo）并重新构建。")
        }
        let segments = repo.split(separator: "/", omittingEmptySubsequences: false)
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.")
        guard segments.count == 2, segments.allSatisfy({ part in
            !part.isEmpty && part != "." && part != ".." && part.unicodeScalars.allSatisfy(allowed.contains)
        }) else { throw ReleaseIssue("ReleaseRepository 格式应为 owner/repo。") }
        return repo
    }

    static func latest(in app: Bundle) async throws -> Self? {
        let repoURL = try repositoryURL(in: app)
        let (data, response) = try await URLSession.shared.data(from: repoURL.appendingPathComponent("releases/latest"))
        guard let http = response as? HTTPURLResponse else { throw ReleaseIssue("GitHub 未返回 HTTP 响应。") }
        if http.statusCode == 404 {
            _ = try await download(repoURL)
            return nil
        }
        guard http.statusCode == 200 else { throw ReleaseIssue("检查 GitHub Release 失败（HTTP \(http.statusCode)）。") }
        let release = try JSONDecoder().decode(Self.self, from: data)
        guard !release.draft, !release.prerelease else { throw ReleaseIssue("更新源返回了非正式版本。") }
        return release
    }

    static func download(_ url: URL, session: URLSession = .shared, delegate: URLSessionTaskDelegate? = nil) async throws -> Data {
        let (bytes, response) = try await session.data(from: url, delegate: delegate)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let status = (response as? HTTPURLResponse)?.statusCode.description ?? "无 HTTP 状态码"
            throw ReleaseIssue("获取 \(url.lastPathComponent) 失败（\(status)）。")
        }
        return bytes
    }

    func asset(_ name: String) throws -> URL {
        let matches = assets.filter { $0.name == name }
        guard matches.count == 1, matches[0].browser_download_url.scheme == "https" else {
            throw ReleaseIssue("发行附件缺失或地址无效：\(name)")
        }
        return matches[0].browser_download_url
    }
}

private struct UpdateSettings: Decodable {
    let ReleaseRepository: String
}

enum ReleaseInstall {
    static let archiveName = "P11-Packager-macOS-arm64.zip"

    static func verify(archive: Data, signature: Data, publicKey: Data) throws {
        guard let publicBytes = Data(base64Encoded: publicKey),
              let signatureBytes = Data(base64Encoded: signature)
        else { throw ReleaseIssue("发行签名格式无效。") }
        let key = try Curve25519.Signing.PublicKey(rawRepresentation: publicBytes)
        guard key.isValidSignature(signatureBytes, for: archive) else {
            throw ReleaseIssue("发行签名校验失败。")
        }
    }

    static func verifyAndStage(archive: Data, signature: Data, publicKey: Data, at directory: URL,
                               identifier: String, version: String) throws -> URL {
        try verify(archive: archive, signature: signature, publicKey: publicKey)
        let zip = directory.appendingPathComponent("release.zip")
        try archive.write(to: zip, options: .withoutOverwriting)
        let expanded = directory.appendingPathComponent("unpacked")
        try command("/usr/bin/ditto", ["-x", "-k", zip.path, expanded.path])
        let apps = try FileManager.default.contentsOfDirectory(at: expanded, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "app" }
        guard apps.count == 1,
              let bundle = Bundle(url: apps[0]), bundle.bundleIdentifier == identifier,
              bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version else {
            throw ReleaseIssue("发行包的应用标识或版本与当前更新不匹配。")
        }
        try command("/usr/bin/codesign", ["--verify", "--deep", "--strict", apps[0].path])
        return apps[0]
    }

    static func exchange(_ installed: URL, _ staged: URL) throws {
        guard renamex_np(installed.path, staged.path, UInt32(RENAME_SWAP)) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
    }

    private static func command(_ path: String, _ args: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw ReleaseIssue("\(URL(fileURLWithPath: path).lastPathComponent) 校验或解包失败（\(process.terminationStatus)）。")
        }
    }
}

extension ReleaseInstall {
    static func stagingDirectory(beside installed: URL) throws -> URL {
        let root = installed.deletingLastPathComponent().appendingPathComponent(".P11-update-" + UUID().uuidString)
        do { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                                     attributes: [.posixPermissions: 0o700]) }
        catch { throw ReleaseIssue("无法在应用旁创建暂存目录。请将应用拷贝到可写的目录，再重新打开。\n" + error.localizedDescription) }
        return root
    }

    static func clean(_ root: URL) {
        do { try FileManager.default.removeItem(at: root) }
        catch { NSLog("清理安装暂存目录失败：%@", error.localizedDescription) }
    }

    static let installerArgument = "--p11-install"

    static func selectedInstaller(in arguments: [String]) throws -> URL? {
        guard let flag = arguments.dropFirst().firstIndex(of: installerArgument) else { return nil }
        guard flag + 2 == arguments.count, arguments[flag + 1].hasPrefix("/") else {
            throw ReleaseIssue("无法读取安装包路径，请重新选择。")
        }
        return URL(fileURLWithPath: arguments[flag + 1])
    }

    static func install(staged: URL, installed: URL, root: URL, installer: URL? = nil) throws {
        let helper = root.appendingPathComponent("relaunch")
        try FileManager.default.copyItem(at: installed.appendingPathComponent("Contents/Helpers/relaunch"), to: helper)
        let process = Process()
        process.executableURL = helper
        process.arguments = [String(getpid()), installed.path, staged.path]
        if let installer { process.arguments?.append(installer.path) }
        try process.run()
    }
}

final class UpdateDownload: NSObject, URLSessionTaskDelegate {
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
