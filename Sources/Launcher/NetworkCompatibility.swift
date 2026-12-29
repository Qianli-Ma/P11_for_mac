import CryptoKit
import Foundation

extension Runtime {
    func prepareClientNetwork(for client: URL) throws {
        guard bundle.bundleIdentifier?.hasPrefix(AppBinding.identifierPrefix) == true,
              client.lastPathComponent.lowercased() == "penglab.exe" else { return }
        let hash = try fileDigest(client).hash
        if engine == .wine10 || engine == .wine17,
           hash == "a6d754d2dafd486d0f03212e43c55b515e46b695b9619a18442a038a95f16792" {
            try Bridge.prepareConnectionSettings(self, client: client)
            return
        }
        guard hash == "145af9bdb066231f5ff7204fe12a1732ba64833df1fe6cb67f4205c0a55f3e55" else { return }
        let core = client.deletingLastPathComponent().appendingPathComponent("3.5.0.4411/WeComCore.dll")
        try NetworkCompatibility.prepare(core: core, root: root)
    }
}

enum NetworkCompatibility {
    private static let original = "f7f0f2bc49229e3ce480e8d24a7e4534b28e5940a555b350e4a5d707121f461b"
    private static let compatible = "146b65cfe91b1b329b56936b4f84e0c2617f799aca1c3bc50dbc59688e0f66ab"
    private static let retryRange = 0x1efadd7..<0x1efade1
    private static let originalInstruction = Data([0xc7, 0x45, 0x14, 0x01, 0x00, 0x00, 0x00, 0x8b, 0x45, 0x14])
    // FetchDomainsUnencrypted constructs exactly "http" and "https". Its captured
    // retry count is set to 3 * scheme length - 11, keeping HTTP at one retry
    // and allowing four HTTPS retries with the original callback and timeout.
    private static let retryInstruction = Data([0x8b, 0x45, 0x28, 0x8d, 0x44, 0x40, 0xf5, 0x89, 0x45, 0x14])

    static func prepare(core: URL, root: URL) throws {
        guard core.resolvingSymlinksInPath().path == core.path else {
            throw LauncherFailure("企业配置网络模块路径指向其他位置。")
        }
        let input = try Data(contentsOf: core, options: .mappedIfSafe)
        let hash = digest(input)
        guard hash == original || hash == compatible else {
            throw LauncherFailure("已安装的 3.5.0.4411 网络模块与验证样本不匹配。")
        }
        let fm = FileManager.default
        let originals = root.appendingPathComponent("NetworkOriginals")
        let backup = originals.appendingPathComponent(original + ".dll")
        if hash == original, !fm.fileExists(atPath: backup.path) {
            try fm.createDirectory(at: originals, withIntermediateDirectories: true)
            try input.write(to: backup, options: .atomic)
        }
        guard try fileDigest(backup).hash == original else {
            throw LauncherFailure("原版网络模块备份校验失败。")
        }
        if hash == compatible { return }

        guard input.subdata(in: retryRange) == originalInstruction else {
            throw LauncherFailure("企业配置请求的原始重试指令校验失败。")
        }
        var output = input
        output.replaceSubrange(retryRange, with: retryInstruction)
        // Preserve the signed original in the backup. The modified PE has a
        // different checksum and cannot carry its original Authenticode signature.
        output.replaceSubrange(0xd0..<0xd4, with: Data(repeating: 0, count: 4))
        output.replaceSubrange(0x120..<0x128, with: Data(repeating: 0, count: 8))
        guard digest(output) == compatible else {
            throw LauncherFailure("本机生成的网络兼容副本校验失败。")
        }
        try output.write(to: core, options: .atomic)
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
