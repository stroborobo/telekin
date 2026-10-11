// Renders the full-bleed icon SVG into a macOS .iconset (PNG at every size
// iconutil expects), adding the macOS margin and rounded corners here: the
// NSImage SVG renderer draws the clip path of telekin-icon.svg wrongly.
// Geometry from telekin-icon.svg: on a 1024 canvas, the body starts at 100 and
// is 824 wide, corner radius 99 × 1.872727.
// Usage: swift tools/makeicon.swift <icon-fullbleed.svg> <out.iconset>

import AppKit

func render(_ image: NSImage, pixels: Int, to url: URL) throws {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { throw CocoaError(.fileWriteUnknown) }
    rep.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = CGFloat(pixels) / 1024
    let body = NSRect(x: 100 * scale, y: 100 * scale, width: 824 * scale, height: 824 * scale)
    let radius = 99 * 1.872727 * scale
    NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius).addClip()
    image.size = body.size
    image.draw(in: body, from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: url)
}

func main() {
    let arguments = CommandLine.arguments
    guard arguments.count == 3, let image = NSImage(contentsOfFile: arguments[1]) else {
        FileHandle.standardError.write("usage: makeicon.swift <icon-fullbleed.svg> <out.iconset>\n".data(using: .utf8)!)
        exit(1)
    }
    let out = URL(fileURLWithPath: arguments[2])
    do {
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            try render(image, pixels: points, to: out.appendingPathComponent("icon_\(points)x\(points).png"))
            try render(image, pixels: points * 2, to: out.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
        }
    } catch {
        FileHandle.standardError.write("makeicon: \(error)\n".data(using: .utf8)!)
        exit(1)
    }
}

main()
