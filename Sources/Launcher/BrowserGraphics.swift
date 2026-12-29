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

        let profile: BrowserCompatibility
        switch try fileDigest(entry).hash {
        case "a6d754d2dafd486d0f03212e43c55b515e46b695b9619a18442a038a95f16792":
            profile = .v34
        case "145af9bdb066231f5ff7204fe12a1732ba64833df1fe6cb67f4205c0a55f3e55":
            profile = .v35
        default:
            return scope
        }
        let runtime = entry.deletingLastPathComponent().appendingPathComponent("\(profile.version)/runtime")
        let browser = runtime.appendingPathComponent("WeChatAppEx.exe")
        guard browser.resolvingSymlinksInPath().path == browser.path else {
            throw LauncherFailure("已安装的浏览器路径指向其他位置。")
        }
        if (profile.version == "3.5.0.4411" || engine == .wine17),
           bundle.bundleIdentifier?.hasPrefix(AppBinding.identifierPrefix) == true {
            try profile.prepare(browser: browser, root: root, bundle: bundle)
            return nil
        }
        guard try fileDigest(browser).hash == profile.original else {
            throw LauncherFailure("已安装的 \(profile.version) 浏览器与验证样本不匹配。")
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
