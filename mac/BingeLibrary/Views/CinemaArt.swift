import CoreGraphics
import Foundation

/// A small cinema seen from the back row: curtains, a lit screen and rows of seats.
/// The install window and the first-run welcome are the same room, so both draw it from here
/// (scripts/make-dmg-background.swift is compiled together with this file).
/// All coordinates have a top-left origin, with y pointing down.
enum CinemaArt {
    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
    }

    private static func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
    }

    private static func glow(_ ctx: CGContext, _ center: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ color: CGColor) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: 1, y: ry / rx)
        ctx.drawRadialGradient(gradient([(0, color), (0.5, color.copy(alpha: color.alpha * 0.35)!), (1, color.copy(alpha: 0)!)]),
                               startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: rx, options: [])
        ctx.restoreGState()
    }

    /// The walls and curtains. `light` is how brightly the screen lights them, 0 to 1.
    static func room(_ ctx: CGContext, size: CGSize, screen: CGRect, light: CGFloat = 1) {
        let w = size.width, h = size.height
        ctx.setFillColor(rgb(16, 7, 10)); ctx.fill(CGRect(origin: .zero, size: size))

        // Curtains: soft vertical folds, brightest beside the screen and lost in the dark at the walls.
        let fold = max(20, w / 34)
        let count = Int((w / fold).rounded(.up))
        for i in 0..<count {
            let x = CGFloat(i) * fold
            let mid = x + fold / 2
            let away = mid < screen.minX ? (screen.minX - mid) / max(screen.minX, 1)
                : mid > screen.maxX ? (mid - screen.maxX) / max(w - screen.maxX, 1) : 0
            let lit = (0.2 + 0.8 * light) * (1 - 0.62 * min(1, away))
            // Folds aren't all the same: a small, fixed variation keeps them from looking printed.
            let vary = 0.86 + 0.14 * sin(CGFloat(i) * 2.4)
            let c = { (k: CGFloat) in rgb(158 * k * lit * vary, 30 * k * lit * vary, 44 * k * lit * vary) }
            ctx.saveGState()
            ctx.clip(to: CGRect(x: x, y: 0, width: fold + 0.5, height: h))
            ctx.drawLinearGradient(gradient([(0, c(0.30)), (0.34, c(0.98)), (0.52, c(0.78)), (1, c(0.22))]),
                                   start: CGPoint(x: x, y: 0), end: CGPoint(x: x + fold, y: 0), options: [])
            ctx.restoreGState()
        }
        // Darkness gathers at the ceiling, the floor and the side walls.
        ctx.drawLinearGradient(gradient([(0, rgb(12, 4, 7, 0.86)), (0.22, rgb(12, 4, 7, 0.12)), (0.55, rgb(12, 4, 7, 0.10)), (0.82, rgb(12, 4, 7, 0.94)), (1, rgb(12, 4, 7, 1))]),
                               start: .zero, end: CGPoint(x: 0, y: h), options: [])
        for (a, b) in [(CGFloat(0), screen.minX * 0.9), (w, w - (w - screen.maxX) * 0.9)] {
            ctx.drawLinearGradient(gradient([(0, rgb(12, 4, 7, 0.75)), (1, rgb(12, 4, 7, 0))]),
                                   start: CGPoint(x: a, y: 0), end: CGPoint(x: b, y: 0), options: [])
        }
        // Light spilling from the screen onto the curtains and the floor.
        if light > 0 {
            glow(ctx, CGPoint(x: screen.midX, y: screen.midY), screen.width * 0.78, screen.height * 1.05, rgb(255, 150, 124, 0.40 * light))
            glow(ctx, CGPoint(x: screen.midX, y: screen.maxY + screen.height * 0.10), screen.width * 0.62, screen.height * 0.30, rgb(255, 176, 150, 0.38 * light))
        }
    }

    /// The screen's own surface. Kept light, because Finder writes icon names in dark text.
    static func screen(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat) {
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: rect.width * 0.09, color: rgb(255, 170, 146, 0.75))
        ctx.addPath(path); ctx.setFillColor(rgb(255, 250, 248)); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(path); ctx.clip()
        // Brightest in the middle, with a breath of coral at the corners.
        ctx.setFillColor(rgb(255, 242, 238)); ctx.fill(rect)
        glow(ctx, CGPoint(x: rect.midX, y: rect.midY - rect.height * 0.05), rect.width * 0.85, rect.height * 1.15, rgb(255, 255, 255, 1))
        ctx.restoreGState()
    }

    /// Rows of seats, seen from behind. The screen catches the top edge of each one.
    static func seats(_ ctx: CGContext, size: CGSize, top: CGFloat, light: CGFloat = 1) {
        let w = size.width, h = size.height
        let room = h - top
        // Farthest row first: small, high and warm; the nearest is big and almost black.
        let rows: [(y: CGFloat, width: CGFloat, shade: CGFloat, rim: CGFloat)] = [
            (0.00, 0.072, 1.0, 0.95), (0.23, 0.098, 0.66, 0.70), (0.54, 0.140, 0.26, 0.34),
        ]
        for (n, row) in rows.enumerated() {
            let sw = w * row.width, gap = sw * 0.10
            let y = top + room * row.y
            let pitch = sw + gap
            // Alternate rows are staggered, as in a real cinema.
            let count = Int((w / pitch).rounded(.up)) + 2
            let start = w / 2 - pitch * CGFloat(count) / 2 + (n % 2 == 0 ? 0 : pitch / 2)
            for i in 0...count {
                let x = start + CGFloat(i) * pitch
                let mid = x + sw / 2
                let near = max(0, 1 - pow(abs(mid - w / 2) / (w * 0.56), 1.7))
                // Seats further from the middle sit slightly lower: the rows curve around the screen.
                let dip = pow(abs(mid - w / 2) / (w / 2), 2) * room * 0.05
                let rect = CGRect(x: x, y: y + dip, width: sw, height: h)
                let r = sw * 0.24
                let path = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
                let k = row.shade * (0.35 + 0.65 * near) * (0.25 + 0.75 * light)
                ctx.saveGState()
                ctx.addPath(path); ctx.clip()
                ctx.drawLinearGradient(gradient([(0, rgb(20 + 92 * k, 8 + 14 * k, 12 + 22 * k)), (1, rgb(14 + 22 * k, 5 + 4 * k, 8 + 6 * k))]),
                                       start: CGPoint(x: 0, y: rect.minY), end: CGPoint(x: 0, y: rect.minY + sw * 0.9), options: [.drawsAfterEndLocation])
                // The rim: a stroke along the top edge that fades down the sides.
                ctx.addPath(path); ctx.setLineWidth(max(1.4, sw * 0.030)); ctx.replacePathWithStrokedPath(); ctx.clip()
                ctx.drawLinearGradient(gradient([(0, rgb(255, 172, 148, row.rim * light * (0.15 + 0.85 * near))), (1, rgb(255, 122, 89, 0))]),
                                       start: CGPoint(x: 0, y: rect.minY), end: CGPoint(x: 0, y: rect.minY + sw * 0.42), options: [])
                ctx.restoreGState()
            }
        }
        // The front row sinks into the dark, leaving a quiet place at the bottom for a line of text.
        ctx.drawLinearGradient(gradient([(0, rgb(12, 4, 7, 0)), (0.75, rgb(12, 4, 7, 0.92)), (1, rgb(12, 4, 7, 1))]),
                               start: CGPoint(x: 0, y: top + room * 0.42), end: CGPoint(x: 0, y: h), options: [])
    }
}
