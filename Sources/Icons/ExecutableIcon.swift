import Foundation
import ImageIO

struct IconFailure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// PE resource directory offsets are relative to its root. Individual payload
/// addresses are RVAs and may point into a different section.
struct ExecutableIcon {
    private let bytes: Data
    private let sections: Int
    private let count: Int
    private let root: Int
    private let resourceSize: Int

    init(url: URL) throws {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard try data.word(0) == 0x5a4d else { throw IconFailure("安装包缺少 MZ 文件头") }
        let pe = try data.dword(0x3c)
        guard try data.dword(pe) == 0x4550 else { throw IconFailure("安装包缺少 PE 文件头") }
        let optional = pe + 24
        let directory: Int
        switch try data.word(optional) {
        case 0x10b: directory = optional + 96
        case 0x20b: directory = optional + 112
        default: throw IconFailure("无法识别安装包的 PE 格式")
        }
        let table = optional + (try data.word(pe + 20))
        let n = try data.word(pe + 6)
        guard directory <= table else { throw IconFailure("PE 可选头被截断") }
        bytes = data
        sections = table
        count = n
        if try data.dword(directory - 4) < 3 {
            root = 0
            resourceSize = 0
            return
        }
        guard directory + 24 <= table else { throw IconFailure("PE 资源表被截断") }
        let rva = try data.dword(directory + 16)
        resourceSize = try data.dword(directory + 20)
        if rva == 0 && resourceSize == 0 {
            root = 0
        } else {
            guard rva != 0, resourceSize >= 16 else { throw IconFailure("PE 资源目录无效") }
            root = try Self.offset(rva, length: resourceSize, data: data, table: table, count: n)
        }
    }

    func productVersion() throws -> String? {
        guard resourceSize > 0, let versions = try entries(0).first(where: { $0.id == 16 }) else { return nil }
        guard versions.directory, let item = try entries(versions.offset).first, item.directory else {
            throw IconFailure("程序版本目录无效")
        }
        let data = try payload(at: item.offset)
        let key = Data("VS_VERSION_INFO\0".utf16.flatMap { [UInt8($0), 0] })
        let fixed = (6 + key.count + 3) & ~3
        let length = try data.word(0)
        guard length <= data.count, length >= fixed, try data.word(4) == 0,
              data[6..<6 + key.count].elementsEqual(key) else { throw IconFailure("程序版本记录无效") }
        let valueSize = try data.word(2)
        guard valueSize != 0 else { return nil }
        guard valueSize >= 52, fixed + valueSize <= length, try data.dword(fixed) == 0xfeef04bd else {
            throw IconFailure("程序固定版本信息无效")
        }
        let high = try data.dword(fixed + 16), low = try data.dword(fixed + 20)
        return [high >> 16, high & 0xffff, low >> 16, low & 0xffff].map(String.init).joined(separator: ".")
    }

    func largest() throws -> CGImage {
        var largest: CGImage?
        // RT_ICON contains the payloads referenced by the group icons. A group
        // directory encodes every size >= 256 with the same one-byte value.
        guard resourceSize > 0, let icons = try entries(0).first(where: { $0.id == 3 && $0.directory }) else {
            throw IconFailure("程序没有嵌入图标")
        }
        for item in try entries(icons.offset) where item.directory {
            guard let image = try Self.decode(payload(at: item.offset)) else { continue }
            if largest.map({ image.width * image.height > $0.width * $0.height }) ?? true { largest = image }
        }
        guard let largest else { throw IconFailure("没有可解码的图标图层") }
        return largest
    }

    private func payload(at languageDirectory: Int) throws -> Data {
        guard let language = try entries(languageDirectory).first, !language.directory,
              language.offset + 16 <= resourceSize else { throw IconFailure("程序资源项无效") }
        let entry = root + language.offset
        let length = try bytes.dword(entry + 4)
        let offset = try Self.offset(bytes.dword(entry), length: length, data: bytes, table: sections, count: count)
        return bytes.subdata(in: offset..<(offset + length))
    }

    private static func decode(_ payload: Data) throws -> CGImage? {
        var data = payload
        if !payload.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]) {
            // ImageIO expects a DIB-based Windows icon inside an ICO container.
            guard payload.count >= 40, try payload.dword(0) >= 40 else { return nil }
            let w = try payload.dword(4), h = try payload.dword(8) / 2
            guard (1...256).contains(w), (1...256).contains(h) else { return nil }
            var ico = Data([0,0,1,0,1,0, UInt8(w % 256), UInt8(h % 256),0,0])
            ico.append(payload[12..<16])
            var size = UInt32(payload.count).littleEndian
            withUnsafeBytes(of: &size) { ico.append(contentsOf: $0) }
            ico.append(contentsOf: [22,0,0,0])
            ico.append(payload)
            data = ico
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              (1...8192).contains(width), (1...8192).contains(height) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private func entries(_ offset: Int) throws -> [(id: Int, offset: Int, directory: Bool)] {
        guard offset + 16 <= resourceSize else { throw IconFailure("资源目录超出范围") }
        let start = root + offset
        let length = try bytes.word(start + 12) + bytes.word(start + 14)
        guard offset + 16 + 8 * length <= resourceSize else { throw IconFailure("资源项超出范围") }
        return try (0..<length).map {
            let entry = start + 16 + 8 * $0
            let target = try bytes.dword(entry + 4)
            return (try bytes.dword(entry), target & 0x7fffffff, target >> 31 == 1)
        }
    }

    private static func offset(_ rva: Int, length: Int, data: Data, table: Int, count: Int) throws -> Int {
        for index in 0..<count {
            let section = table + 40 * index
            let relative = rva - (try data.dword(section + 12))
            guard relative >= 0, relative + length <= (try data.dword(section + 16)) else { continue }
            let offset = relative + (try data.dword(section + 20))
            guard offset + length <= data.count else { throw IconFailure("PE 节超出文件范围") }
            return offset
        }
        throw IconFailure("无法定位 PE 资源")
    }
}

private extension Data {
    func word(_ n: Int) throws -> Int {
        guard n >= 0, n + 2 <= count else { throw IconFailure("PE 文件被截断") }
        return Int(self[n]) | Int(self[n + 1]) << 8
    }

    func dword(_ n: Int) throws -> Int {
        try word(n) | word(n + 2) << 16
    }
}
