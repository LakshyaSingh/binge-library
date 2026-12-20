// Draws the app icon's layer masks into BingeLibrary/AppIcon.icon/Assets.
// Each layer is a white silhouette on a 1024 canvas; AppIcon.icon/icon.json
// gives it its color, glass and shadow. Run from mac/:
//   swift scripts/make-icon-layers.swift
import AppKit

let canvas: CGFloat = 1024
let out = URL(fileURLWithPath: "BingeLibrary/AppIcon.icon/Assets")

// Poster-shaped cards (2:3), fanned from a pivot below the icon so the side
// cards spread outward, like a hand of cards. Sized so the fan fills about 72%
// of the 824-point tile.
let cardSize = CGSize(width: 340, height: 510)
let cardCenter = CGPoint(x: 512, y: 500)      // y measured from the top
let pivot = CGPoint(x: 512, y: 1060)
let spread: CGFloat = 15                      // degrees each side
let radius: CGFloat = 52

func render(_ name: String, _ draw: (CGContext) -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas), pixelsHigh: Int(canvas),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    // Top-left origin, like the layout above.
    cg.translateBy(x: 0, y: canvas); cg.scaleBy(x: 1, y: -1)
    cg.setFillColor(NSColor.white.cgColor)
    draw(cg)
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
}

func card(_ cg: CGContext, angle: CGFloat) {
    cg.saveGState()
    cg.translateBy(x: pivot.x, y: pivot.y)
    cg.rotate(by: angle * .pi / 180)
    cg.translateBy(x: -pivot.x, y: -pivot.y)
    let rect = CGRect(x: cardCenter.x - cardSize.width / 2, y: cardCenter.y - cardSize.height / 2,
                      width: cardSize.width, height: cardSize.height)
    cg.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    cg.fillPath()
    cg.restoreGState()
}

render("card-left.png") { card($0, angle: -spread) }
render("card-right.png") { card($0, angle: spread) }
render("card-front.png") { card($0, angle: 0) }

// A play triangle with rounded corners, optically centered on the front card
// (nudged right, since a triangle's visual center sits left of its box).
render("play.png") { cg in
    let h: CGFloat = 250, w = h * 0.88
    let cx = cardCenter.x + w * 0.1, cy = cardCenter.y
    let a = CGPoint(x: cx - w / 2, y: cy - h / 2), b = CGPoint(x: cx + w / 2, y: cy), c = CGPoint(x: cx - w / 2, y: cy + h / 2)
    let path = CGMutablePath()
    let r: CGFloat = 32
    path.move(to: CGPoint(x: (a.x + c.x) / 2, y: (a.y + c.y) / 2))
    path.addArc(tangent1End: a, tangent2End: b, radius: r)
    path.addArc(tangent1End: b, tangent2End: c, radius: r)
    path.addArc(tangent1End: c, tangent2End: a, radius: r)
    path.closeSubpath()
    cg.addPath(path)
    cg.fillPath()
}
print("Wrote 4 layers to \(out.path)")
