import AppKit
import ImageIO
import UniformTypeIdentifiers

enum ClientIcon {
    static func recordDockIcon(in cache: URL, for application: URL = Bundle.main.bundleURL) {
        let locations = UserDefaults(suiteName: "org.p11.dock-icons")!
        locations.set(cache.appendingPathComponent("ClientIcon.png").path,
                      forKey: application.resolvingSymlinksInPath().path)
        DistributedNotificationCenter.default().postNotificationName(.init("org.p11.dock-icon-changed"),
                                                                    object: nil, userInfo: nil, deliverImmediately: true)
    }

    static func install(from executable: URL, cache: URL) throws {
        let cachedIcon = cache.appendingPathComponent("ClientIcon.png")
        let image: CGImage
        do {
            image = try normalized(ExecutableIcon(url: executable).largest())
        } catch {
            // Re-selecting an installer must not leave the previous product's icon in the Dock.
            NSApp.applicationIconImage = nil
            if FileManager.default.fileExists(atPath: cachedIcon.path) {
                do { try FileManager.default.removeItem(at: cachedIcon) }
                catch let cleanup {
                    throw IconFailure("\(error.localizedDescription)。清除旧图标失败：\(cleanup.localizedDescription)")
                }
            }
            recordDockIcon(in: cache)
            throw error
        }
        try save(image, to: cachedIcon)
        recordDockIcon(in: cache)
        NSApp.applicationIconImage = applicationImage(NSBitmapImageRep(cgImage: image))
    }

    static func applicationImage(_ bitmap: NSBitmapImageRep) -> NSImage {
        // Keep the full 1024-pixel bitmap. A 1024-point image makes AppKit redraw it at 2048 pixels on Retina.
        bitmap.size = NSSize(width: 128, height: 128)
        let icon = NSImage(size: bitmap.size)
        icon.addRepresentation(bitmap)
        return icon
    }

    static func save(_ image: CGImage, to cachedIcon: URL) throws {
        let data = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw IconFailure("无法创建本地图标")
        }
        CGImageDestinationAddImage(target, image, nil)
        guard CGImageDestinationFinalize(target) else { throw IconFailure("图标编码失败") }
        try (data as Data).write(to: cachedIcon, options: .atomic)
    }

    static func restore(cache: URL) throws {
        recordDockIcon(in: cache)
        let url = cache.appendingPathComponent("ClientIcon.png")
        if !FileManager.default.fileExists(atPath: url.path) {
            let notice = cache.appendingPathComponent("ClientIconNotice.txt")
            if FileManager.default.fileExists(atPath: notice.path) {
                throw IconFailure(try String(contentsOf: notice, encoding: .utf8))
            }
            return
        }
        guard let bitmap = NSBitmapImageRep(data: try Data(contentsOf: url)) else { throw IconFailure("无法读取本地缓存图标") }
        NSApp.applicationIconImage = applicationImage(bitmap)
    }

    static func normalized(_ source: CGImage) throws -> CGImage {
        let width = source.width, height = source.height
        guard let pixels = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let buffer = pixels.data?.assumingMemoryBound(to: UInt8.self) else { throw IconFailure("无法读取图标像素") }
        pixels.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        var left = width, top = height, right = -1, bottom = -1
        for y in 0..<height {
            for x in 0..<width where buffer[(y * width + x) * 4 + 3] > 0 {
                left = min(left, x)
                right = max(right, x)
                top = min(top, y)
                bottom = max(bottom, y)
            }
        }
        guard right >= left, let logo = source.cropping(to: CGRect(x: left, y: top, width: right - left + 1,
                                                                    height: bottom - top + 1)) else {
            throw IconFailure("程序图标完全透明")
        }
        guard let canvas = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                                     bytesPerRow: 4096, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw IconFailure("无法创建图标画布")
        }
        let scale = 771.0 / Double(max(logo.width, logo.height))
        let w = Int((Double(logo.width) * scale).rounded()), h = Int((Double(logo.height) * scale).rounded())
        canvas.interpolationQuality = .high
        canvas.draw(logo, in: CGRect(x: (1025 - w) / 2, y: (1024 - h) / 2, width: w, height: h))
        guard let image = canvas.makeImage() else { throw IconFailure("无法生成图标") }
        return image
    }
}
