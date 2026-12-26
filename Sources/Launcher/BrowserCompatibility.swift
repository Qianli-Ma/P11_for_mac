import CryptoKit
import Foundation

// The import layout is specific to the official 3.5.0.4411 browser in the client updater.
enum BrowserCompatibility {
    static let original = "99f71063422fec8ce3e6e6ebccf8087c538e5ec23495f251a194589d49588b8c"
    private static let compatible = "184fbe4d6d63be69c1a8b6610486c8cef6179e0d665d0d70f1efe830a0edd41d"
    private static let component = "PenglabBrowserCompat"

    static func prepare(browser: URL, root: URL, bundle: Bundle) throws {
        guard let source = bundle.url(forResource: component, withExtension: "dll") else {
            throw LauncherFailure("缺少浏览器兼容组件。请使用 P11 Packager 更新此应用。")
        }
        let input = try Data(contentsOf: browser)
        let hash = digest(input)
        guard hash == original || hash == compatible else {
            throw LauncherFailure("已安装的浏览器与验证样本不匹配。")
        }
        let fm = FileManager.default
        let originals = root.appendingPathComponent("BrowserOriginals")
        let backup = originals.appendingPathComponent(original + ".exe")
        let output = hash == original ? try addImport(to: input) : nil
        if output != nil, !fm.fileExists(atPath: backup.path) {
            try fm.createDirectory(at: originals, withIntermediateDirectories: true)
            try input.write(to: backup, options: .atomic)
        }
        guard try fileDigest(backup).hash == original else {
            throw LauncherFailure("原版浏览器备份校验失败。")
        }
        let dll = browser.deletingLastPathComponent().appendingPathComponent(component + ".dll")
        let library = try Data(contentsOf: source)
        if fm.fileExists(atPath: dll.path) {
            guard dll.resolvingSymlinksInPath().path == dll.path, try Data(contentsOf: dll) == library else {
                throw LauncherFailure("浏览器目录中已有不同的兼容组件。请恢复原版浏览器文件后重试。")
            }
        } else {
            try library.write(to: dll, options: .atomic)
        }
        if let output { try output.write(to: browser, options: .atomic) }
    }

    private static func addImport(to input: Data) throws -> Data {
        // These offsets refer to the input digest above. Keep all six existing imports.
        let sectionRVA: UInt32 = 0x23c000
        let sectionOffset = 2_286_592
        let sectionSize = 512
        let descriptorSize = 20
        let existingImports = 1_259_844..<1_259_964
        var imports = Data(repeating: 0, count: descriptorSize)
        imports.append(input[existingImports])
        imports.append(Data(repeating: 0, count: descriptorSize))
        let tableSize = UInt32(imports.count)
        let libraryRVA = sectionRVA + UInt32(imports.count)
        imports.append(Data((component + ".dll\0").utf8))
        while imports.count % 2 != 0 { imports.append(0) }
        let symbolRVA = sectionRVA + UInt32(imports.count)
        imports.append(Data("\0\0PenglabCompatMarker\0".utf8))
        while imports.count % 8 != 0 { imports.append(0) }
        let lookupRVA = sectionRVA + UInt32(imports.count)
        imports.append(bytes(UInt64(symbolRVA)))
        imports.append(bytes(UInt64(0)))
        let addressRVA = sectionRVA + UInt32(imports.count)
        imports.append(bytes(UInt64(symbolRVA)))
        imports.append(bytes(UInt64(0)))
        imports.replaceSubrange(0..<4, with: bytes(lookupRVA))
        imports.replaceSubrange(12..<16, with: bytes(libraryRVA))
        imports.replaceSubrange(16..<20, with: bytes(addressRVA))

        var section = Data(".pgcmp\0\0".utf8)
        for field: UInt32 in [UInt32(imports.count), sectionRVA, UInt32(sectionSize), UInt32(sectionOffset),
                              0, 0, 0, 0xc0000040] {
            section.append(bytes(field))
        }
        var output = input
        output.replaceSubrange(784..<824, with: section)
        output.replaceSubrange(126..<128, with: bytes(UInt16(11))) // NumberOfSections
        output.replaceSubrange(200..<204, with: bytes(UInt32(0x23d000))) // SizeOfImage
        output.replaceSubrange(208..<212, with: bytes(UInt32(0))) // original PE checksum
        output.replaceSubrange(264..<268, with: bytes(sectionRVA))
        output.replaceSubrange(268..<272, with: bytes(tableSize))
        // The original signature remains in the untouched backup. It cannot sign a modified image.
        output.replaceSubrange(288..<296, with: bytes(UInt64(0)))
        output.append(Data(repeating: 0, count: sectionOffset - output.count))
        output.append(imports)
        output.append(Data(repeating: 0, count: sectionOffset + sectionSize - output.count))
        guard digest(output) == compatible else {
            throw LauncherFailure("本机生成的浏览器兼容副本校验失败。")
        }
        return output
    }

    private static func bytes<T: FixedWidthInteger>(_ value: T) -> Data {
        withUnsafeBytes(of: value.littleEndian) { Data($0) }
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
