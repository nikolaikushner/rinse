// Turns raw screenshots into App Store screenshots: a light background lit in the icon's mint
// and blue, a bold headline, and the screenshot (or two side by side) in a dark bezel, tilted a little.
//
// Usage:
//   swift tools/appstore/frame.swift --size 1320x2868 --out out.png --title "Headline" \
//     [--subtitle "Second line"] --in shot.png [--in second.png --labels "Before|After"] [--tilt degrees]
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
let out = take("--out").first!
let title = take("--title").first ?? ""
let subtitle = take("--subtitle").first
let inputs = take("--in").map { NSImage(contentsOfFile: $0)! }
let labels = take("--labels").first?.split(separator: "|").map(String.init)
let tilt = CGFloat(Double(take("--tilt").first ?? "0")!)  // a pair leans apart: the first shot one way, the second the other

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: W, height: H)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
let space = CGColorSpaceCreateDeviceRGB()
let landscape = W > H
let unit = landscape ? H : W          // sizes follow the short side
let ink = rgb(0x0B1B3F), mint: UInt32 = 0x4FE3C1, blue: UInt32 = 0x2466F0

// Background: near white, with the icon's two colors as soft light in opposite corners.
ctx.drawLinearGradient(CGGradient(colorsSpace: space, colors: [rgb(0xFFFFFF).cgColor, rgb(0xE8F1FF).cgColor] as CFArray, locations: [0, 1])!,
                       start: CGPoint(x: 0, y: H), end: CGPoint(x: 0, y: 0), options: [])
func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ hex: UInt32, _ alpha: CGFloat) {
    let g = CGGradient(colorsSpace: space, colors: [rgb(hex, alpha).cgColor, rgb(hex, 0).cgColor] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(g, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: radius, options: [])
}
glow(W * 0.02, H * 0.98, unit * 0.95, mint, 0.55)
glow(W * 1.0, H * (landscape ? 0.55 : 0.62), unit * 0.8, 0x3FA9FF, 0.38)
glow(W * 0.92, H * 0.0, unit * 0.95, blue, 0.4)
glow(W * 0.05, H * 0.12, unit * 0.7, 0x7A6BFF, 0.16)

// Headline (AppKit's origin is bottom-left, so y counts up from the bottom).
let margin = W * (landscape ? 0.06 : 0.07)
let titleSize = unit * (landscape ? 0.078 : 0.092)
func font(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont { NSFont.systemFont(ofSize: size, weight: weight) }
func draw(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, top: CGFloat) -> CGFloat {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.lineHeightMultiple = 0.92
    let str = NSAttributedString(string: text, attributes: [.font: font(size, weight), .foregroundColor: color,
                                                            .paragraphStyle: style, .kern: -size * 0.028])
    let box = str.boundingRect(with: NSSize(width: W - 2 * margin, height: H), options: [.usesLineFragmentOrigin])
    str.draw(with: NSRect(x: margin, y: H - top - box.height, width: W - 2 * margin, height: box.height), options: [.usesLineFragmentOrigin])
    return top + box.height
}
var y = draw(title, size: titleSize, weight: .bold, color: ink, top: H * (landscape ? 0.065 : 0.055))
if let subtitle { y = draw(subtitle, size: titleSize * 0.44, weight: .medium, color: rgb(0x0B1B3F, 0.6), top: y + titleSize * 0.28) }

// Screenshot(s): fill the rest, keep aspect ratio, inside a device bezel with a blue-tinted shadow.
let areaTop = y + titleSize * (labels == nil ? 0.75 : 1.75)
let area = NSRect(x: margin, y: H * 0.035, width: W - 2 * margin, height: H - areaTop - H * 0.035)
let gap = inputs.count > 1 ? W * 0.04 : 0
let slotWidth = (area.width - gap * CGFloat(inputs.count - 1)) / CGFloat(inputs.count)
for (i, image) in inputs.enumerated() {
    let bezel = unit * (landscape ? 0.008 : 0.016) / CGFloat(inputs.count)
    let aspect = image.size.width / image.size.height
    var w = slotWidth - 2 * bezel, h = w / aspect
    if h > area.height - 2 * bezel { h = area.height - 2 * bezel; w = h * aspect }
    let x = area.minX + CGFloat(i) * (slotWidth + gap) + (slotWidth - w) / 2
    let rect = NSRect(x: x, y: area.maxY - bezel - h, width: w, height: h)
    let radius = min(w, h) * (landscape ? 0.022 : 0.085)
    let outer = rect.insetBy(dx: -bezel, dy: -bezel)
    // Lean the device about its center, and shrink it a touch so the corners stay on the canvas.
    let angle = (inputs.count > 1 && i > 0 ? -tilt : tilt) * .pi / 180
    let shrink: CGFloat = tilt == 0 ? 1 : (landscape ? 0.96 : 0.93)
    ctx.saveGState()
    ctx.translateBy(x: outer.midX, y: outer.midY); ctx.rotate(by: angle); ctx.scaleBy(x: shrink, y: shrink); ctx.translateBy(x: -outer.midX, y: -outer.midY)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -unit * 0.022), blur: unit * 0.07, color: rgb(0x1B3FA8, 0.38).cgColor)
    rgb(0x0A1024).setFill()
    NSBezierPath(roundedRect: outer, xRadius: radius + bezel, yRadius: radius + bezel).fill()
    ctx.restoreGState()
    ctx.saveGState()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).addClip()
    NSColor.white.setFill(); rect.fill()
    image.draw(in: rect)
    ctx.restoreGState()
    if let labels, i < labels.count {
        // A pill above each shot; the last one ("With Rinse") gets the brand colors.
        let good = i == labels.count - 1
        let size = titleSize * 0.36
        let label = NSAttributedString(string: labels[i], attributes: [.font: font(size, .bold), .foregroundColor: good ? NSColor.white : ink])
        let text = label.size()
        let pill = NSRect(x: x + (w - text.width) / 2 - size * 0.8, y: outer.maxY + titleSize * 0.3, width: text.width + size * 1.6, height: size * 1.9)
        ctx.saveGState()
        NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).addClip()
        if good {
            ctx.drawLinearGradient(CGGradient(colorsSpace: space, colors: [rgb(0x2FD0B8).cgColor, rgb(blue).cgColor] as CFArray, locations: [0, 1])!,
                                   start: CGPoint(x: pill.minX, y: pill.maxY), end: CGPoint(x: pill.maxX, y: pill.minY), options: [])
        } else { rgb(0xFFFFFF, 0.85).setFill(); pill.fill() }
        ctx.restoreGState()
        label.draw(at: NSPoint(x: pill.midX - text.width / 2, y: pill.midY - text.height / 2))
    }
    ctx.restoreGState()
}
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out) (\(Int(W))x\(Int(H)))")
