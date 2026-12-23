// Renders the Rinse icon to PNGs: a glass water drop, lit like a lens, with a play glyph,
// on a white tile. Writes the app icon set, the extension's icons, the in-app logo and
// the copies the site and the App Store mocks use.
//
// The icon itself is App/AppIcon.icon, an Icon Composer document: flat layers that the system
// turns into Liquid Glass. Rounded PNGs are exported from it with Xcode's ictool, so they
// look like the icon on the Home Screen. Only the square, full-bleed iOS fallback is painted
// here by hand (ictool has no square export), and so is everything if ictool is missing.
// Usage: swift scripts/make-icons.swift
import AppKit

let rgb = CGColorSpaceCreateDeviceRGB()
func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    NSColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha).cgColor
}

// The palette. The tile is near white; all the color is in the drop: mint on top, blue below.
let tileColors: [UInt32] = [0xFFFFFF, 0xE6F2FF]                // top to bottom
let glassColors: [UInt32] = [0x6FF2CC, 0x1FC3D6, 0x2466F0]  // inside the drop, top to bottom
let shadeColor: UInt32 = 0x1B3FA8                           // shadows, inside and under the drop
let glowColor: UInt32 = 0x8FE0FF                            // light the lens gathers at its bottom

// Shapes are in a 1024 x 1024 design space with y pointing down; `t` maps it onto the tile.
func dropPath(_ t: CGAffineTransform) -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 512, y: 150), transform: t)
    p.addCurve(to: CGPoint(x: 222, y: 598), control1: CGPoint(x: 468, y: 256), control2: CGPoint(x: 222, y: 404), transform: t)
    p.addArc(center: CGPoint(x: 512, y: 598), radius: 290, startAngle: .pi, endAngle: 0, clockwise: true, transform: t)
    p.addCurve(to: CGPoint(x: 512, y: 150), control1: CGPoint(x: 802, y: 404), control2: CGPoint(x: 556, y: 256), transform: t)
    p.closeSubpath()
    return p
}

/// A triangle with rounded corners: the triangle plus a round-joined outline of itself.
func playPath(_ t: CGAffineTransform) -> CGPath {
    let triangle = CGMutablePath()
    triangle.move(to: CGPoint(x: 452, y: 486))
    triangle.addLine(to: CGPoint(x: 452, y: 710))
    triangle.addLine(to: CGPoint(x: 646, y: 598))
    triangle.closeSubpath()
    let p = CGMutablePath()
    p.addPath(triangle, transform: t)
    p.addPath(triangle.copy(strokingWithWidth: 54, lineCap: .round, lineJoin: .round, miterLimit: 10, transform: t))
    return p
}

/// A shadow cast inward from the edge of `path`: fill everything but the path, clipped to it.
func innerShadow(_ ctx: CGContext, _ path: CGPath, in tile: CGRect, offset: CGSize, blur: CGFloat, color shadow: CGColor) {
    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    ctx.setShadow(offset: offset, blur: blur, color: shadow)
    let around = CGMutablePath()
    around.addRect(tile.insetBy(dx: -tile.width, dy: -tile.width))
    around.addPath(path)
    ctx.addPath(around); ctx.setFillColor(color(0x000000)); ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()
}

func drawIcon(_ ctx: CGContext, in tile: CGRect, cornerRadius: CGFloat) {
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: tile, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)); ctx.clip()
    let k = tile.width / 1024
    let t = CGAffineTransform(a: k, b: 0, c: 0, d: -k, tx: tile.minX, ty: tile.maxY)
    func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: tile.minX + x * k, y: tile.maxY - y * k) }
    func gradient(_ stops: [(UInt32, CGFloat)], _ locations: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: rgb, colors: stops.map { color($0.0, $0.1) } as CFArray, locations: locations)!
    }
    ctx.drawLinearGradient(gradient(tileColors.map { ($0, 1) }, [0, 1]), start: pt(512, 0), end: pt(512, 1024), options: [])
    let drop = dropPath(t)

    // What the lens throws on the tile: a soft shadow, and the light it gathers below.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -34 * k), blur: 70 * k, color: color(shadeColor, 0.55))
    ctx.addPath(drop); ctx.setFillColor(color(shadeColor)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.translateBy(x: pt(512, 905).x, y: pt(512, 905).y); ctx.scaleBy(x: 1, y: 0.22)
    ctx.drawRadialGradient(gradient([(glowColor, 0.75), (glowColor, 0)], [0, 1]), startCenter: .zero, startRadius: 0,
                           endCenter: .zero, endRadius: 250 * k, options: [])
    ctx.restoreGState()

    // The glass itself: darker under the upper edge, light pooling along the lower one.
    ctx.saveGState()
    ctx.addPath(drop); ctx.clip()
    ctx.drawLinearGradient(gradient(glassColors.map { ($0, 1) }, [0, 0.55, 1]), start: pt(512, 150), end: pt(512, 888), options: [])
    ctx.restoreGState()
    innerShadow(ctx, drop, in: tile, offset: CGSize(width: 0, height: -26 * k), blur: 46 * k, color: color(shadeColor, 0.55))
    innerShadow(ctx, drop, in: tile, offset: CGSize(width: 0, height: 30 * k), blur: 50 * k, color: color(glowColor, 0.95))
    innerShadow(ctx, drop, in: tile, offset: .zero, blur: 14 * k, color: color(0xFFFFFF, 0.55))

    // Reflections: a window of light on the upper left, a thin one bouncing back on the lower right.
    let shine = CGMutablePath()
    shine.move(to: CGPoint(x: 488, y: 236), transform: t)
    shine.addCurve(to: CGPoint(x: 280, y: 560), control1: CGPoint(x: 400, y: 330), control2: CGPoint(x: 286, y: 440), transform: t)
    shine.addCurve(to: CGPoint(x: 352, y: 520), control1: CGPoint(x: 296, y: 590), control2: CGPoint(x: 344, y: 570), transform: t)
    shine.addCurve(to: CGPoint(x: 488, y: 236), control1: CGPoint(x: 366, y: 430), control2: CGPoint(x: 440, y: 320), transform: t)
    ctx.saveGState()
    ctx.addPath(shine); ctx.clip()
    ctx.drawLinearGradient(gradient([(0xFFFFFF, 0.85), (0xFFFFFF, 0.08)], [0, 1]), start: pt(470, 240), end: pt(300, 580), options: [])
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addArc(center: pt(512, 598), radius: 248 * k, startAngle: -.pi * 0.42, endAngle: -.pi * 0.08, clockwise: false)
    ctx.setLineWidth(16 * k); ctx.setLineCap(.round); ctx.setStrokeColor(color(0xFFFFFF, 0.5)); ctx.strokePath()
    ctx.restoreGState()

    // Rim: bright where the light comes from, fading round the far side.
    ctx.saveGState()
    ctx.addPath(drop.copy(strokingWithWidth: 7 * k, lineCap: .round, lineJoin: .round, miterLimit: 10)); ctx.clip()
    ctx.drawLinearGradient(gradient([(0xFFFFFF, 0.95), (0xFFFFFF, 0.25), (0xFFFFFF, 0.7)], [0, 0.6, 1]), start: pt(300, 180), end: pt(760, 900),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    // Play glyph, floating in the glass.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12 * k), blur: 26 * k, color: color(shadeColor, 0.5))
    ctx.addPath(playPath(t)); ctx.setFillColor(color(0xFFFFFF)); ctx.fillPath()
    ctx.restoreGState()
    ctx.restoreGState()
}

func render(_ size: Int, rounded: Bool) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let bounds = CGRect(x: 0, y: 0, width: s, height: s)
    // macOS icons sit on a transparent canvas with ~10% margin; iOS icons are full-bleed squares.
    let tile = rounded ? bounds.insetBy(dx: s * 0.1, dy: s * 0.1) : bounds
    drawIcon(NSGraphicsContext.current!.cgContext, in: tile, cornerRadius: rounded ? tile.width * 0.225 : 0)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

/// The Icon Composer document rendered by the system's own glass, or nil without Xcode's ictool.
func glass(_ size: Int) -> Data? {
    let developer = Process(), pipe = Pipe()
    developer.executableURL = URL(fileURLWithPath: "/usr/bin/xcode-select")
    developer.arguments = ["-p"]; developer.standardOutput = pipe
    guard (try? developer.run()) != nil else { return nil }
    developer.waitUntilExit()
    let dir = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    let tool = URL(fileURLWithPath: dir).deletingLastPathComponent().appendingPathComponent("Applications/Icon Composer.app/Contents/Executables/ictool")
    let out = FileManager.default.temporaryDirectory.appendingPathComponent("rinse-icon-\(size).png")
    let export = Process()
    export.executableURL = tool
    export.arguments = ["App/AppIcon.icon", "--export-image", "--output-file", out.path, "--platform", "macOS",
                        "--rendition", "Default", "--width", "\(size)", "--height", "\(size)", "--scale", "1"]
    export.standardOutput = FileHandle.nullDevice; export.standardError = FileHandle.nullDevice
    guard (try? export.run()) != nil else { return nil }
    export.waitUntilExit()
    defer { try? FileManager.default.removeItem(at: out) }
    return export.terminationStatus == 0 ? try? Data(contentsOf: out) : nil
}

func write(_ size: Int, rounded: Bool, to paths: String...) throws {
    let png = (rounded ? glass(size) : nil) ?? render(size, rounded: rounded)
    for path in paths { try png.write(to: URL(fileURLWithPath: path)) }
}

let fm = FileManager.default
let appIcon = "App/Assets.xcassets/AppIcon.appiconset"
try fm.createDirectory(atPath: appIcon, withIntermediateDirectories: true)
var images: [[String: String]] = [["filename": "ios-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"]]
try write(1024, rounded: false, to: "\(appIcon)/ios-1024.png")
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "mac-\(pt)@\(scale)x.png"
        try write(pt * scale, rounded: true, to: "\(appIcon)/\(name)")
        images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(pt)x\(pt)"])
    }
}
let info = ["author": "xcode", "version": 1] as [String: Any]
try JSONSerialization.data(withJSONObject: ["images": images, "info": info], options: [.prettyPrinted, .sortedKeys])
    .write(to: URL(fileURLWithPath: "\(appIcon)/Contents.json"))
try JSONSerialization.data(withJSONObject: ["info": info], options: .prettyPrinted)
    .write(to: URL(fileURLWithPath: "App/Assets.xcassets/Contents.json"))
for px in [48, 96, 128, 256, 512] {
    try write(px, rounded: true, to: "Extensions/YouTube/Resources/icon-\(px).png")
}
// The same picture elsewhere: the logo in the app's header, the site, the App Store mocks.
try write(256, rounded: true, to: "App/Assets.xcassets/Logo.imageset/logo.png", "site/icon.png", "docs/appstore/raw/icon.png")
try write(32, rounded: true, to: "site/favicon.png")
print("icons written")
