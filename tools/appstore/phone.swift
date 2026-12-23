// App Store screenshots with a phone in them: the light mint-and-blue background, a bold
// headline, and the shot inside a drawn phone (metal frame, Dynamic Island), big enough to
// run off the canvas.
//
// Layouts:
//   hero    one large leaning phone across two screenshots; --out twice, --title2 for the second
//   top     headline on top, the phone below, cut by the bottom edge
//   bottom  the phone on top, cut by the top edge, headline below
//   pair    two overlapping phones with a label each (--labels "Before|After")
//
// Usage:
//   swift tools/appstore/phone.swift --size 1320x2868 --layout top --out out.png --title "Headline" \
//     [--subtitle "Second line"] --in shot.png [--in second.png] [--bar light|dark] [--tilt degrees]
//     [--chips "Benefit|Another"] [--ad "AD"]
// --bar adds a status bar above a shot that has none (page mocks); app shots bring their own.
import AppKit

var args = Array(CommandLine.arguments.dropFirst())
func take(_ name: String) -> [String] {
    var values: [String] = []
    while let i = args.firstIndex(of: name), i + 1 < args.count {
        values.append(args[i + 1]); args.removeSubrange(i...(i + 1))
    }
    return values
}
let size = take("--size").first!.split(separator: "x").map { CGFloat(Double($0)!) }
let (W, H) = (size[0], size[1])
let outs = take("--out")
let layout = take("--layout").first ?? "top"
let title = take("--title").first ?? "", title2 = take("--title2").first ?? ""
let subtitle = take("--subtitle").first
let inputs = take("--in").map { NSImage(contentsOfFile: $0)! }
let labels = take("--labels").first?.split(separator: "|").map(String.init) ?? []
let bar = take("--bar").first
let tilt = CGFloat(Double(take("--tilt").first ?? "0")!)
let chips = take("--chips").first?.split(separator: "|").map(String.init) ?? []  // short benefits, floated in the empty corners
let adWord = take("--ad").first  // the word on the crossed-out red badges, e.g. "AD"

let panels: CGFloat = layout == "hero" ? 2 : 1
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * panels), pixelsHigh: Int(H), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
let space = CGColorSpaceCreateDeviceRGB()
func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func gradient(_ stops: [NSColor]) -> CGGradient { CGGradient(colorsSpace: space, colors: stops.map(\.cgColor) as CFArray, locations: nil)! }
let ink = rgb(0x0B1B3F)
let unit = min(W, H / 1.75)  // phones and type follow this, so an iPad canvas gets the same picture, smaller

// Background, once per screenshot so each one stands on its own: near white, lit in mint and blue.
for panel in 0..<Int(panels) {
    let x0 = CGFloat(panel) * W
    ctx.saveGState(); ctx.clip(to: CGRect(x: x0, y: 0, width: W, height: H))
    ctx.drawLinearGradient(gradient([rgb(0xFFFFFF), rgb(0xE8F1FF)]), start: CGPoint(x: 0, y: H), end: .zero, options: [])
    func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ hex: UInt32, _ alpha: CGFloat) {
        let c = CGPoint(x: x0 + x, y: y)
        ctx.drawRadialGradient(gradient([rgb(hex, alpha), rgb(hex, 0)]), startCenter: c, startRadius: 0, endCenter: c, endRadius: radius, options: [])
    }
    glow(W * 0.02, H * 0.98, W * 0.95, 0x4FE3C1, 0.55)
    glow(W, H * 0.62, W * 0.8, 0x3FA9FF, 0.38)
    glow(W * 0.92, 0, W * 0.95, 0x2466F0, 0.4)
    glow(W * 0.05, H * 0.12, W * 0.7, 0x7A6BFF, 0.16)
    ctx.restoreGState()
}

/// Draws text in a column `width` wide whose top edge is `top` below the canvas top; returns its height.
@discardableResult
func text(_ string: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, x: CGFloat, top: CGFloat, width: CGFloat,
          align: NSTextAlignment = .center) -> CGFloat {
    let style = NSMutableParagraphStyle()
    style.alignment = align; style.lineHeightMultiple = 0.92
    let str = NSAttributedString(string: string, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color,
                                                              .paragraphStyle: style, .kern: -size * 0.03])
    let box = str.boundingRect(with: NSSize(width: width, height: H), options: [.usesLineFragmentOrigin])
    str.draw(with: NSRect(x: x, y: H - top - box.height, width: width, height: box.height), options: [.usesLineFragmentOrigin])
    return box.height
}
let titleSize = unit * 0.108, subSize = unit * 0.046
/// Headline and the line under it; returns where they end, measured from the top.
func heading(_ title: String, _ subtitle: String?, x: CGFloat, top: CGFloat, width: CGFloat, align: NSTextAlignment = .center) -> CGFloat {
    var y = top + text(title, size: titleSize, weight: .bold, color: ink, x: x, top: top, width: width, align: align)
    if let subtitle { y += titleSize * 0.3; y += text(subtitle, size: subSize, weight: .medium, color: rgb(0x0B1B3F, 0.62), x: x, top: y, width: width, align: align) }
    return y
}

/// A phone `width` wide with `image` on its screen, centered at `center` (y measured from the top), leaning by `degrees`.
func phone(_ image: NSImage, center: CGPoint, width w: CGFloat, degrees: CGFloat, bar: String?) {
    let rim = w * 0.035, sw = w - 2 * rim, sh = sw * 956 / 440, h = sh + 2 * rim
    let body = CGRect(x: -w / 2, y: -h / 2, width: w, height: h), screen = body.insetBy(dx: rim, dy: rim)
    let radius = w * 0.165
    func round(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: H - center.y); ctx.rotate(by: degrees * .pi / 180)
    // Buttons, behind the body.
    ctx.setFillColor(rgb(0xAEB6C2).cgColor)
    for (side, y, len) in [(-1.0, 0.22, 0.05), (-1.0, 0.13, 0.085), (-1.0, 0.02, 0.085), (1.0, 0.1, 0.13)] as [(CGFloat, CGFloat, CGFloat)] {
        ctx.addPath(round(CGRect(x: side * (w / 2 + w * 0.006) - w * 0.008, y: h * y, width: w * 0.016, height: h * len), w * 0.006)); ctx.fillPath()
    }
    // Metal frame with a shadow, then the black glass edge.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -unit * 0.03), blur: unit * 0.09, color: rgb(0x1B3FA8, 0.4).cgColor)
    ctx.addPath(round(body, radius)); ctx.setFillColor(rgb(0xC9CFD8).cgColor); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState(); ctx.addPath(round(body, radius)); ctx.clip()
    ctx.drawLinearGradient(gradient([rgb(0xF4F6F9), rgb(0xB4BCC8), rgb(0xE6EAF0), rgb(0x9AA3B1)]), start: CGPoint(x: body.minX, y: body.maxY),
                           end: CGPoint(x: body.maxX, y: body.minY), options: [])
    ctx.restoreGState()
    ctx.addPath(round(body.insetBy(dx: w * 0.009, dy: w * 0.009), radius - w * 0.009)); ctx.setFillColor(rgb(0x05070C).cgColor); ctx.fillPath()
    // Screen.
    ctx.saveGState(); ctx.addPath(round(screen, radius - rim)); ctx.clip()
    let barHeight = bar == nil ? 0 : sw * 0.128
    ctx.setFillColor((bar == "dark" ? rgb(0x0F0F11) : NSColor.white).cgColor); ctx.fill(screen)
    let ih = sw * image.size.height / image.size.width
    image.draw(in: CGRect(x: screen.minX, y: screen.maxY - barHeight - ih, width: sw, height: ih))
    if let bar {
        let fg = bar == "dark" ? NSColor.white : NSColor.black
        let time = NSAttributedString(string: "9:41", attributes: [.font: NSFont.systemFont(ofSize: sw * 0.043, weight: .semibold), .foregroundColor: fg])
        time.draw(at: CGPoint(x: screen.minX + sw * 0.165 - time.size().width / 2, y: screen.maxY - sw * 0.074 - time.size().height / 2))
        let cell = CGRect(x: screen.maxX - sw * 0.2, y: screen.maxY - sw * 0.074 - sw * 0.015, width: sw * 0.068, height: sw * 0.03)
        ctx.setStrokeColor(fg.withAlphaComponent(0.4).cgColor); ctx.setLineWidth(sw * 0.003); ctx.addPath(round(cell, sw * 0.009)); ctx.strokePath()
        ctx.setFillColor(fg.cgColor); ctx.addPath(round(cell.insetBy(dx: sw * 0.005, dy: sw * 0.005), sw * 0.005)); ctx.fillPath()
        for i in 0..<4 {  // signal bars
            let bh = sw * (0.012 + 0.006 * CGFloat(i))
            ctx.addPath(round(CGRect(x: cell.minX - sw * 0.085 + sw * 0.012 * CGFloat(i), y: cell.minY, width: sw * 0.008, height: bh), sw * 0.002)); ctx.fillPath()
        }
    }
    // Dynamic Island.
    let island = CGRect(x: -sw * 0.15, y: screen.maxY - sw * 0.03 - sw * 0.086, width: sw * 0.3, height: sw * 0.086)
    ctx.addPath(round(island, island.height / 2)); ctx.setFillColor(rgb(0x05070C).cgColor); ctx.fillPath()
    ctx.restoreGState()
    ctx.restoreGState()
}

/// A rounded label; the "good" one wears the brand colors.
func pill(_ string: String, center: CGPoint, good: Bool) {
    let size = unit * 0.042
    let label = NSAttributedString(string: string, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .bold), .foregroundColor: good ? NSColor.white : ink])
    let t = label.size()
    let box = CGRect(x: center.x - t.width / 2 - size * 0.9, y: H - center.y - size, width: t.width + size * 1.8, height: size * 2)
    let path = CGPath(roundedRect: box, cornerWidth: size, cornerHeight: size, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -unit * 0.008), blur: unit * 0.03, color: rgb(0x1B3FA8, 0.25).cgColor)
    ctx.addPath(path); ctx.setFillColor(NSColor.white.cgColor); ctx.fillPath()
    ctx.restoreGState()
    if good {
        ctx.saveGState(); ctx.addPath(path); ctx.clip()
        ctx.drawLinearGradient(gradient([rgb(0x2FD0B8), rgb(0x2466F0)]), start: CGPoint(x: box.minX, y: box.maxY), end: CGPoint(x: box.maxX, y: box.minY), options: [])
        ctx.restoreGState()
    }
    label.draw(at: CGPoint(x: box.midX - t.width / 2, y: box.midY - t.height / 2))
}

/// A white card with a check mark and a short benefit, leaning a little.
func chip(_ index: Int, center: CGPoint, degrees: CGFloat) {
    guard index < chips.count else { return }
    let size = unit * 0.04
    let label = NSAttributedString(string: chips[index], attributes: [.font: NSFont.systemFont(ofSize: size, weight: .bold), .foregroundColor: ink, .kern: -size * 0.02])
    let t = label.size(), mark = size * 1.25
    let box = CGRect(x: -(t.width + mark + size * 2.1) / 2, y: -size * 1.15, width: t.width + mark + size * 2.1, height: size * 2.3)
    let path = CGPath(roundedRect: box, cornerWidth: size * 0.75, cornerHeight: size * 0.75, transform: nil)
    ctx.saveGState()
    // Keep the whole card inside its screenshot.
    let left = (center.x / W).rounded(.down) * W, half = box.width / 2 + W * 0.035
    ctx.translateBy(x: min(max(center.x, left + half), left + W - half), y: H - center.y); ctx.rotate(by: degrees * .pi / 180)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -unit * 0.012), blur: unit * 0.04, color: rgb(0x1B3FA8, 0.3).cgColor)
    ctx.addPath(path); ctx.setFillColor(NSColor.white.cgColor); ctx.fillPath()
    ctx.restoreGState()
    let dot = CGRect(x: box.minX + size * 0.65, y: -mark / 2, width: mark, height: mark)
    ctx.saveGState(); ctx.addEllipse(in: dot); ctx.clip()
    ctx.drawLinearGradient(gradient([rgb(0x2FD0B8), rgb(0x2466F0)]), start: CGPoint(x: dot.minX, y: dot.maxY), end: CGPoint(x: dot.maxX, y: dot.minY), options: [])
    ctx.restoreGState()
    ctx.setStrokeColor(NSColor.white.cgColor); ctx.setLineWidth(mark * 0.13); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.move(to: CGPoint(x: dot.minX + mark * 0.28, y: dot.midY)); ctx.addLine(to: CGPoint(x: dot.minX + mark * 0.44, y: dot.midY - mark * 0.17))
    ctx.addLine(to: CGPoint(x: dot.minX + mark * 0.73, y: dot.midY + mark * 0.18)); ctx.strokePath()
    label.draw(at: CGPoint(x: dot.maxX + size * 0.45, y: -t.height / 2))
    ctx.restoreGState()
}

/// A white card with a red cross and the word struck out: an ad that didn't make it.
func blocked(center: CGPoint, size: CGFloat, degrees: CGFloat, alpha: CGFloat = 1) {
    guard let adWord else { return }
    let points = size * 0.26
    let label = NSAttributedString(string: adWord, attributes: [
        .font: NSFont.systemFont(ofSize: points, weight: .bold), .foregroundColor: rgb(0x0B1B3F, 0.55), .kern: -points * 0.02,
        .strikethroughStyle: NSUnderlineStyle.thick.rawValue, .strikethroughColor: rgb(0xFF3B30)])
    let t = label.size(), mark = points * 1.25
    let box = CGRect(x: -(t.width + mark + points * 2.1) / 2, y: -points * 1.15, width: t.width + mark + points * 2.1, height: points * 2.3)
    let path = CGPath(roundedRect: box, cornerWidth: points * 0.75, cornerHeight: points * 0.75, transform: nil)
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.translateBy(x: center.x, y: H - center.y); ctx.rotate(by: degrees * .pi / 180)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -unit * 0.012), blur: unit * 0.04, color: rgb(0x1B3FA8, 0.3).cgColor)
    ctx.addPath(path); ctx.setFillColor(NSColor.white.cgColor); ctx.fillPath()
    ctx.restoreGState()
    let dot = CGRect(x: box.minX + points * 0.65, y: -mark / 2, width: mark, height: mark)
    ctx.setFillColor(rgb(0xFF3B30).cgColor); ctx.fillEllipse(in: dot)
    ctx.setStrokeColor(NSColor.white.cgColor); ctx.setLineWidth(mark * 0.13); ctx.setLineCap(.round)
    let arm = mark * 0.2
    ctx.move(to: CGPoint(x: dot.midX - arm, y: dot.midY - arm)); ctx.addLine(to: CGPoint(x: dot.midX + arm, y: dot.midY + arm))
    ctx.move(to: CGPoint(x: dot.midX - arm, y: dot.midY + arm)); ctx.addLine(to: CGPoint(x: dot.midX + arm, y: dot.midY - arm)); ctx.strokePath()
    label.draw(at: CGPoint(x: dot.maxX + points * 0.45, y: -t.height / 2))
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

let margin = W * 0.08
func height(of width: CGFloat) -> CGFloat { (width * 0.93) * 956 / 440 + width * 0.07 }
switch layout {
case "hero":
    // The phone lies across the seam: its top in the first screenshot, its bottom in the second.
    phone(inputs[0], center: CGPoint(x: W * 1.0, y: H * 0.47), width: unit * 1.02, degrees: 26, bar: bar)
    let top = H * 0.985 - titleSize * 2.9 - (subtitle == nil ? 0 : subSize * 2)
    _ = heading(title, subtitle, x: margin, top: top, width: W * 0.8, align: .left)
    _ = heading(title2, nil, x: W + W * 0.2, top: H * 0.06, width: W * 0.8 - margin, align: .right)
    blocked(center: CGPoint(x: W * 0.17, y: H * 0.55), size: unit * 0.2, degrees: -12)
    blocked(center: CGPoint(x: W * 0.11, y: H * 0.665), size: unit * 0.13, degrees: 9, alpha: 0.75)
    chip(0, center: CGPoint(x: W * 1.7, y: H * 0.245), degrees: 4)
    chip(1, center: CGPoint(x: W * 1.73, y: H * 0.31), degrees: -3)
    chip(2, center: CGPoint(x: W * 1.76, y: H * 0.375), degrees: 3)
    blocked(center: CGPoint(x: W * 1.86, y: H * 0.47), size: unit * 0.15, degrees: 11, alpha: 0.85)
case "bottom":
    let pw = unit * 0.86, textTop = H * 0.74
    phone(inputs[0], center: CGPoint(x: W / 2, y: textTop - H * 0.05 - height(of: pw) / 2), width: pw, degrees: tilt, bar: bar)
    let end = heading(title, subtitle, x: margin, top: textTop, width: W - 2 * margin)
    chip(0, center: CGPoint(x: W * 0.5, y: end + (H - end) * 0.5), degrees: -2)
    blocked(center: CGPoint(x: W / 2 - pw * 0.52, y: H * 0.5), size: unit * 0.17, degrees: -10)
    blocked(center: CGPoint(x: W / 2 + pw * 0.53, y: H * 0.34), size: unit * 0.13, degrees: 12, alpha: 0.8)
case "pair":
    let y = heading(title, subtitle, x: margin, top: H * 0.055, width: W - 2 * margin)
    let back = unit * 0.6, front = unit * 0.66
    let c1 = CGPoint(x: W / 2 - unit * 0.2, y: y + H * 0.085 + height(of: back) / 2), c2 = CGPoint(x: W / 2 + unit * 0.2, y: y + H * 0.15 + height(of: front) / 2)
    phone(inputs[0], center: c1, width: back, degrees: 5, bar: bar)
    phone(inputs[1], center: c2, width: front, degrees: -4, bar: bar)
    if labels.count == 2 {
        pill(labels[0], center: CGPoint(x: c1.x - back * 0.18, y: y + H * 0.06), good: false)
        pill(labels[1], center: CGPoint(x: c2.x + front * 0.2, y: y + H * 0.128), good: true)
    }
    blocked(center: CGPoint(x: c1.x - back * 0.26, y: c1.y - height(of: back) * 0.14), size: unit * 0.17, degrees: -14)
    blocked(center: CGPoint(x: c1.x - back * 0.28, y: c1.y + height(of: back) * 0.2), size: unit * 0.13, degrees: 8, alpha: 0.85)
    chip(0, center: CGPoint(x: c2.x - front * 0.05, y: H * 0.93), degrees: -3)
default:
    let y = heading(title, subtitle, x: margin, top: H * 0.055, width: W - 2 * margin)
    let pw = unit * 0.86
    phone(inputs[0], center: CGPoint(x: W / 2, y: y + H * 0.055 + height(of: pw) / 2), width: pw, degrees: tilt, bar: bar)
    chip(0, center: CGPoint(x: W / 2 - pw * 0.3, y: H * 0.655), degrees: -5)
    chip(1, center: CGPoint(x: W / 2 + pw * 0.27, y: H * 0.9), degrees: 4)
}
NSGraphicsContext.restoreGraphicsState()

for (i, out) in outs.enumerated() {
    let part = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8, samplesPerPixel: 4,
                                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: part)
    NSGraphicsContext.current!.cgContext.draw(rep.cgImage!, in: CGRect(x: -CGFloat(i) * W, y: 0, width: W * panels, height: H))
    NSGraphicsContext.restoreGraphicsState()
    try! part.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
    print("wrote \(out) (\(Int(W))x\(Int(H)))")
}
