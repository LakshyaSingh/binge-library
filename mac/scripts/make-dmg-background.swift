// Draws the DMG window's background: a dark stage with the icon's coral glow, a line telling
// you what to do, and an arrow from the app to Applications.
//   swift scripts/make-dmg-background.swift <out-dir>
// Writes background.png (660×420) and background@2x.png; make-dmg.sh joins them into one TIFF.
// Icon positions must match make-dmg.sh: app at (170, 220), Applications at (490, 220).
import AppKit

let width: CGFloat = 660, height: CGFloat = 420
let appX: CGFloat = 170, appsX: CGFloat = 490, iconY: CGFloat = 220   // Finder coordinates (top-left origin)

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

func render(scale: CGFloat) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    // Work in Finder's top-left coordinates.
    ctx.translateBy(x: 0, y: height)
    ctx.scaleBy(x: 1, y: -1)

    // Stage: near-black with a faint warm cast.
    NSGradient(colors: [rgb(22, 12, 16), rgb(10, 7, 9)])!.draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: 90)

    // The icon's raspberry and coral, glowing behind each icon and between them.
    func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: NSColor) {
        let g = NSGradient(colors: [color, color.withAlphaComponent(0)])!
        g.draw(fromCenter: NSPoint(x: x, y: y), radius: 0, toCenter: NSPoint(x: x, y: y), radius: r, options: [])
    }
    glow(appX, iconY, 210, rgb(232, 52, 74, 0.34))
    glow(appsX, iconY, 190, rgb(255, 122, 89, 0.22))
    glow(width / 2, iconY - 40, 260, rgb(255, 90, 82, 0.10))

    // Light frosted cards the icons sit on. Finder draws icon names in dark text whatever the
    // appearance, so the names need a light surface to be readable.
    for x in [appX, appsX] {
        let rect = NSRect(x: x - 94, y: iconY - 94, width: 188, height: 212)
        let plate = NSBezierPath(roundedRect: rect, xRadius: 36, yRadius: 36)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 14), blur: 40, color: NSColor.black.withAlphaComponent(0.55).cgColor)
        rgb(245, 240, 241).setFill(); plate.fill()
        ctx.restoreGState()
        ctx.saveGState()
        plate.addClip()
        NSGradient(colors: [rgb(255, 255, 255), rgb(238, 232, 233)])!.draw(in: rect, angle: -90)
        ctx.restoreGState()
        rgb(255, 255, 255, 0.9).setStroke(); plate.lineWidth = 1; plate.stroke()
    }

    // The arrow: a gentle arc from the app to Applications, fading in from the left.
    let start = NSPoint(x: appX + 104, y: iconY - 6), end = NSPoint(x: appsX - 110, y: iconY - 6)
    let path = NSBezierPath()
    path.move(to: start)
    path.curve(to: end, controlPoint1: NSPoint(x: start.x + 50, y: iconY - 48), controlPoint2: NSPoint(x: end.x - 55, y: end.y))
    path.lineWidth = 3
    path.lineCapStyle = .round
    ctx.saveGState()
    ctx.addPath(path.cgPath)
    ctx.setLineWidth(3); ctx.setLineCap(.round)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    NSGradient(colors: [rgb(255, 122, 89, 0.15), rgb(255, 122, 89, 0.95)])!
        .draw(in: NSRect(x: start.x, y: iconY - 50, width: end.x - start.x, height: 60), angle: 0)
    ctx.restoreGState()
    // Arrowhead, along the curve's final direction.
    let head = NSBezierPath()
    head.move(to: NSPoint(x: end.x - 11, y: end.y - 9))
    head.line(to: end)
    head.line(to: NSPoint(x: end.x - 11, y: end.y + 9))
    head.lineWidth = 3; head.lineCapStyle = .round; head.lineJoinStyle = .round
    rgb(255, 122, 89, 0.95).setStroke(); head.stroke()

    // Words, top-left origin means drawing text needs a local flip.
    func text(_ s: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, y: CGFloat, tracking: CGFloat = 0) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .kern: tracking,
        ]
        let str = NSAttributedString(string: s, attributes: attrs)
        let w = str.size().width
        ctx.saveGState()
        ctx.translateBy(x: 0, y: y + size)
        ctx.scaleBy(x: 1, y: -1)
        str.draw(at: NSPoint(x: (width - w) / 2, y: 0))
        ctx.restoreGState()
    }
    text("Drag Binge Library into Applications", size: 21, weight: .semibold, color: rgb(255, 255, 255, 0.92), y: 44, tracking: -0.3)
    text("Then open it from Launchpad or your Applications folder.", size: 13, weight: .regular, color: rgb(255, 255, 255, 0.5), y: 76)
    text("FREE FOR MAC  ·  NO ACCOUNT  ·  OPEN SOURCE", size: 10.5, weight: .semibold, color: rgb(255, 255, 255, 0.28), y: 378, tracking: 1.6)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
try render(scale: 1).write(to: out.appendingPathComponent("background.png"))
try render(scale: 2).write(to: out.appendingPathComponent("background@2x.png"))
print("Wrote background.png and background@2x.png")
