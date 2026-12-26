import AppKit

// A generic window and launch arrow, drawn directly at each icon resolution.
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: false)
var chunks = Data()
func sizeBytes(_ size: Int) -> Data {
    var n = UInt32(size).bigEndian
    return withUnsafeBytes(of: &n) { Data($0) }
}
let layers = [(16, "icp4"), (32, "icp5"), (64, "icp6"), (128, "ic07"),
          (256, "ic08"), (512, "ic09"), (1024, "ic10")]
for (pixels, type) in layers {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(pixels) / 128, y: CGFloat(pixels) / 128)
    let tile = NSBezierPath(roundedRect: NSRect(x: 12, y: 12, width: 104, height: 104),
                            xRadius: 24, yRadius: 24)
    NSColor(srgbRed: 0.11, green: 0.36, blue: 0.45, alpha: 1).setFill()
    tile.fill()
    NSColor.white.setStroke()
    let window = NSBezierPath(roundedRect: NSRect(x: 32, y: 40, width: 64, height: 50), xRadius: 7, yRadius: 7)
    window.lineWidth = 4
    window.stroke()
    let glyph = NSBezierPath()
    glyph.lineWidth = 4
    glyph.lineJoinStyle = .round
    glyph.lineCapStyle = .round
    glyph.move(to: NSPoint(x: 34, y: 79))
    glyph.line(to: NSPoint(x: 94, y: 79))
    glyph.move(to: NSPoint(x: 53, y: 51))
    glyph.line(to: NSPoint(x: 75, y: 68))
    glyph.line(to: NSPoint(x: 61, y: 68))
    glyph.move(to: NSPoint(x: 75, y: 68))
    glyph.line(to: NSPoint(x: 75, y: 55))
    glyph.stroke()
    NSGraphicsContext.restoreGraphicsState()
    let png = bitmap.representation(using: .png, properties: [:])!
    chunks.append(contentsOf: type.utf8)
    chunks.append(sizeBytes(png.count + 8))
    chunks.append(png)
}
var icon = Data("icns".utf8)
icon.append(sizeBytes(chunks.count + 8))
icon.append(chunks)
try icon.write(to: output, options: .atomic)
