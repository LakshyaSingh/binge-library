// Draws the DMG window's background: a small cinema from the back row, with the app and the
// Applications folder on its lit screen. The room itself is BingeLibrary/Views/CinemaArt.swift,
// which the app's first-run welcome also uses. make-dmg.sh compiles the two files together:
//   swiftc BingeLibrary/Views/CinemaArt.swift scripts/make-dmg-background.swift -o <tool> && <tool> <out-dir>
// Writes background.png (720×480) and background@2x.png; make-dmg.sh joins them into one TIFF.
// Icon positions must match make-dmg.sh: app at (216, 206), Applications at (504, 206).
import AppKit

@main
struct MakeBackground {
    static let size = CGSize(width: 720, height: 480)
    static let screen = CGRect(x: 66, y: 30, width: 588, height: 304)
    static let appX: CGFloat = 216, appsX: CGFloat = 504, iconY: CGFloat = 206   // Finder's icon centers

    static func main() throws {
        let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
        try render(scale: 1).write(to: out.appendingPathComponent("background.png"))
        try render(scale: 2).write(to: out.appendingPathComponent("background@2x.png"))
        print("Wrote background.png and background@2x.png")
    }

    static func render(scale: CGFloat) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let ctx = NSGraphicsContext.current!.cgContext
        // Work in Finder's top-left coordinates.
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)

        CinemaArt.room(ctx, size: size, screen: screen)
        CinemaArt.screen(ctx, screen, radius: 10)
        CinemaArt.seats(ctx, size: size, top: 364)

        text(ctx, "Drag to Applications", size: 25, weight: .bold, color: rgb(38, 14, 20), y: 60, tracking: -0.7)
        trail(ctx)
        // The app isn't notarized, so macOS stops its first opening. Say what to do before it happens.
        text(ctx, "Won’t open the first time? System Settings  ›  Privacy & Security  ›  Open Anyway",
             size: 12, weight: .medium, color: rgb(255, 226, 218, 0.78), y: 451)

        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
        NSColor(cgColor: CinemaArt.rgb(r, g, b, a))!
    }

    /// The way to Applications: dots that grow into the icon's play mark.
    static func trail(_ ctx: CGContext) {
        let y = iconY - 4, from = appX + 88, to = appsX - 88
        let dots = 5
        for i in 0..<dots {
            let t = CGFloat(i) / CGFloat(dots)
            let r = 2.2 + 1.5 * t
            ctx.setFillColor(CinemaArt.rgb(255, 106 - 16 * t, 88 - 6 * t, 0.25 + 0.7 * t))
            ctx.fillEllipse(in: CGRect(x: from + (to - from - 26) * t - r, y: y - r, width: r * 2, height: r * 2))
        }
        // The play mark, with the icon's rounded corners.
        let play = CGMutablePath()
        let x = to - 24, half: CGFloat = 15
        play.move(to: CGPoint(x: x, y: y - half)); play.addLine(to: CGPoint(x: x + 25, y: y)); play.addLine(to: CGPoint(x: x, y: y + half)); play.closeSubpath()
        ctx.setFillColor(CinemaArt.rgb(240, 62, 72)); ctx.setStrokeColor(CinemaArt.rgb(240, 62, 72))
        ctx.setLineWidth(6); ctx.setLineJoin(.round)
        ctx.addPath(play); ctx.drawPath(using: .fillStroke)
    }

    static func text(_ ctx: CGContext, _ s: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, y: CGFloat, tracking: CGFloat = 0) {
        let str = NSAttributedString(string: s, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .kern: tracking,
        ])
        ctx.saveGState()
        ctx.translateBy(x: 0, y: y + size)
        ctx.scaleBy(x: 1, y: -1)
        str.draw(at: NSPoint(x: (Self.size.width - str.size().width) / 2, y: 0))
        ctx.restoreGState()
    }
}
