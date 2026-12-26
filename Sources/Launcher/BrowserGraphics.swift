import Darwin
import Foundation

extension Runtime {
    // Match the observed official entry and browser builds as a pair.
    func prepareBrowserGraphics(for client: URL) throws -> String? {
        let scope = "图形参数候选仅适用于已验证的官方 3.4.0.2803 和 3.5.0.4411。"
        guard client.lastPathComponent.lowercased() == "penglab.exe" else { return scope }
        let entry = client.resolvingSymlinksInPath()
        let drive = prefix.appendingPathComponent("drive_c").resolvingSymlinksInPath()
        guard entry.path.hasPrefix(drive.path + "/") else {
            throw LauncherFailure("客户端主程序不在候选 Windows 环境内。")
        }

        let version: String
        let browserHash: String
        switch try fileDigest(entry).hash {
        case "a6d754d2dafd486d0f03212e43c55b515e46b695b9619a18442a038a95f16792":
            version = "3.4.0.2803"
            browserHash = "97513ba87f40bf671344bd26f24da24bff94c5a445dafa895de17a5b3d0567a3"
        case "145af9bdb066231f5ff7204fe12a1732ba64833df1fe6cb67f4205c0a55f3e55":
            version = "3.5.0.4411"
            browserHash = BrowserCompatibility.original
        default:
            return scope
        }
        let runtime = entry.deletingLastPathComponent().appendingPathComponent("\(version)/runtime")
        let browser = runtime.appendingPathComponent("WeChatAppEx.exe")
        guard browser.resolvingSymlinksInPath().path == browser.path else {
            throw LauncherFailure("已安装的浏览器路径指向其他位置。")
        }
        if version == "3.5.0.4411", bundle.bundleIdentifier?.hasPrefix(AppBinding.identifierPrefix) == true {
            try BrowserCompatibility.prepare(browser: browser, root: root, bundle: bundle)
            return nil
        }
        guard try fileDigest(browser).hash == browserHash else {
            throw LauncherFailure("已安装的 \(version) 浏览器与验证样本不匹配。")
        }
        let directory = runtime.appendingPathComponent(".metalsharp", isDirectory: true)
        guard directory.resolvingSymlinksInPath().path == directory.path else {
            throw LauncherFailure("配置目录指向其他位置。")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let target = directory.appendingPathComponent("launch-args")
        let pending = directory.appendingPathComponent(".p11-" + UUID().uuidString)
        let arguments = Data("--disable-gpu --disable-gpu-compositing --in-process-gpu\n".utf8)
        try arguments.write(to: pending, options: .withoutOverwriting)
        // Publish a complete file without overwriting a user's configuration.
        if renamex_np(pending.path, target.path, UInt32(RENAME_EXCL)) == 0 { return nil }
        let error = errno
        try FileManager.default.removeItem(at: pending)
        if error == EEXIST {
            return "已保留 runtime/.metalsharp/launch-args 中的现有配置。"
        }
        throw NSError(domain: NSPOSIXErrorDomain, code: Int(error))
    }
}
