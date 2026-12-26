import CryptoKit
import Foundation

extension Runtime {
    // This NSIS generation faults before its first window in Wine 11.
    func installCompatiblePackage(_ installer: URL, report: StatusReport) async throws -> URL? {
        let input = try FileHandle(forReadingFrom: installer)
        defer { input.closeFile() }
        let header = try input.read(upToCount: 8 * 1024 * 1024)
        // NSIS writes this header on a 512-byte boundary following its PE stub.
        let magic = Data([0xef, 0xbe, 0xad, 0xde]) + Data("NullsoftInst".utf8)
        guard let header, header.starts(with: [0x4d, 0x5a]), let signature = header.range(of: magic),
              signature.lowerBound % 512 == 4 else { return nil }
        let fm = FileManager.default
        let staging = root.appendingPathComponent(".install-" + UUID().uuidString)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        defer {
            do { try fm.removeItem(at: staging) }
            catch { NSLog("清理安装暂存目录失败：%@", error.localizedDescription) }
        }
        report("正在识别安装包", nil)
        let snapshot = staging.appendingPathComponent("installer.exe")
        try fm.copyItem(at: installer, to: snapshot)
        let version = "3.4.0.2803"
        do {
            guard try ExecutableIcon(url: snapshot).productVersion() == version else { return nil }
        } catch let error as IconFailure {
            report("无法识别兼容版本，将运行安装程序：\(error.localizedDescription)", nil)
            return nil
        }
        let tool = try await extractionTool(staging: staging, report: report)
        let payload = staging.appendingPathComponent("client")
        try fm.createDirectory(at: payload, withIntermediateDirectories: false)
        report("兼容安装 · 正在提取客户端 \(version)", nil)
        try Self.run(tool.path, ["x", "-tNsis", "-y", "-o" + payload.path, snapshot.path, "*.exe", version + "/*"],
                     action: "提取客户端")
        try Task.checkCancellation()
        let files = try fm.contentsOfDirectory(at: payload, includingPropertiesForKeys: nil)
        let entries = files.filter { $0.pathExtension.lowercased() == "exe" && $0.lastPathComponent.lowercased() != "uninstall.exe" }
        let content = payload.appendingPathComponent(version)
        let required = [version + ".manifest", "runtime/WeChatAppEx.exe", "wemeet.zip", "tbs.zip",
                        "WXWorkLocalUpgrader.exe", "WXWorkLocalUpgradeService.exe"]
        guard entries.count == 1, let entry = entries.first,
              required.allSatisfy({ fm.fileExists(atPath: content.appendingPathComponent($0).path) }),
              try ExecutableIcon(url: entry).productVersion() == version else {
            report("安装包布局与兼容客户端不匹配，将运行原安装程序", nil)
            return nil
        }
        let destination = prefix.appendingPathComponent("drive_c/Program Files (x86)")
            .appendingPathComponent(entry.deletingPathExtension().lastPathComponent)
        guard !fm.fileExists(atPath: destination.path) else {
            throw LauncherFailure("已存在客户端。兼容安装已停止，请打开已有客户端。")
        }
        report("兼容安装 · 正在展开会议和文档组件", nil)
        for (archive, folder) in [("wemeet.zip", "WeMeet"), ("tbs.zip", "WeMeet/tbs")] {
            let zip = content.appendingPathComponent(archive)
            let output = content.appendingPathComponent(folder)
            try fm.createDirectory(at: output, withIntermediateDirectories: true)
            // bsdtar's defaults reject .. paths and writes through archived symlinks.
            try Self.run("/usr/bin/tar", ["-xkf", zip.path, "--no-same-owner", "-C", output.path],
                         action: "展开 " + archive)
            try fm.removeItem(at: zip)
            try Task.checkCancellation()
        }
        for name in ["WeMeet/wwmapp.exe", "WeMeet/tbs/config.json"] {
            guard fm.fileExists(atPath: content.appendingPathComponent(name).path) else {
                throw LauncherFailure("提取结果缺少 " + name)
            }
        }
        try fm.moveItem(at: payload, to: destination)
        return destination.appendingPathComponent(entry.lastPathComponent)
    }

    private func extractionTool(staging: URL, report: StatusReport) async throws -> URL {
        let fm = FileManager.default
        let tools = cacheRoot.appendingPathComponent("Tools")
        try fm.createDirectory(at: tools, withIntermediateDirectories: true)
        let target = tools.appendingPathComponent("7zz-" + settings.SevenZipExecutableSHA256)
        if fm.fileExists(atPath: target.path) {
            guard try fileDigest(target).hash == settings.SevenZipExecutableSHA256 else {
                throw LauncherFailure("缓存的 7-Zip 校验失败，请检查 " + target.path)
            }
            return target
        }
        guard let url = URL(string: settings.SevenZipURL), url.scheme == "https" else {
            throw LauncherFailure("7-Zip 下载源无效。")
        }
        report("兼容安装 · 正在下载 7-Zip", nil)
        let data: Data
        let response: URLResponse
        do { (data, response) = try await URLSession.shared.data(from: url) }
        catch let error as URLError where error.code != .cancelled {
            throw LauncherFailure("7-Zip 下载失败：\(error.localizedDescription)")
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw LauncherFailure("7-Zip 下载失败（HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)）。")
        }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == settings.SevenZipArchiveSHA256 else { throw LauncherFailure("7-Zip 下载归档校验失败。") }
        let archive = staging.appendingPathComponent("tool.tar.xz")
        try data.write(to: archive)
        try Self.run("/usr/bin/tar", ["-xf", archive.path, "-C", staging.path, "7zz"], action: "展开 7-Zip")
        let binary = staging.appendingPathComponent("7zz")
        guard try fileDigest(binary).hash == settings.SevenZipExecutableSHA256 else {
            throw LauncherFailure("7-Zip 可执行文件校验失败。")
        }
        try fm.moveItem(at: binary, to: target)
        return target
    }
}

func fileDigest(_ url: URL, report: (Int64) -> Void = { _ in }) throws -> (hash: String, bytes: Int64) {
    let input = try FileHandle(forReadingFrom: url)
    defer { input.closeFile() }
    var hash = SHA256()
    var count: Int64 = 0
    while let chunk = try input.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
        try Task.checkCancellation()
        count += Int64(chunk.count)
        hash.update(data: chunk)
        report(count)
    }
    return (hash.finalize().map { String(format: "%02x", $0) }.joined(), count)
}
