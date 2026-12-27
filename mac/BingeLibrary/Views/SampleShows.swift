import SwiftUI

/// Five made-up shows for the first-run demo, with posters drawn in code, so people can try the app
/// before connecting anything. None of them exist, and nothing here is saved to the library.
enum SampleShow: Int, CaseIterable, Identifiable {
    case moth, orbit, bakery, fox, salt
    var id: Int { rawValue }

    var name: String {
        switch self {
        case .moth: "The Moth Hotel"
        case .orbit: "Orbit Café"
        case .bakery: "Midnight Bakery"
        case .fox: "Fox Weather"
        case .salt: "Salt and Signal"
        }
    }
}

/// A sample show's poster: flat paper-cut shapes, sharp at any size.
struct SamplePoster: View {
    let show: SampleShow

    var body: some View {
        Canvas { c, size in
            // Drawn on a 200 × 300 grid.
            c.scaleBy(x: size.width / 200, y: size.height / 300)
            switch show {
            case .moth: moth(&c)
            case .orbit: orbit(&c)
            case .bakery: bakery(&c)
            case .fox: fox(&c)
            case .salt: salt(&c)
            }
        }
        .aspectRatio(2 / 3, contentMode: .fit)
        .accessibilityLabel(show.name)
    }

    private func hex(_ v: UInt32, _ a: Double = 1) -> Color {
        Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, opacity: a)
    }
    private func sky(_ c: inout GraphicsContext, _ a: UInt32, _ b: UInt32) {
        c.fill(Path(CGRect(x: 0, y: 0, width: 200, height: 300)),
               with: .linearGradient(Gradient(colors: [hex(a), hex(b)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: 300)))
    }
    private func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
    private func shape(_ points: [CGPoint]) -> Path { Path { $0.addLines(points); $0.closeSubpath() } }
    private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// A tall hotel at night, one window lit, and a moth across the moon.
    private func moth(_ c: inout GraphicsContext) {
        sky(&c, 0x1B2350, 0x4A3B78)
        c.fill(disc(100, 92, 62), with: .color(hex(0xF6E3B4)))
        for side in [CGFloat(1), -1] {
            var wing = Path()
            wing.move(to: p(100, 84))
            wing.addCurve(to: p(100 + side * 74, 66), control1: p(100 + side * 18, 48), control2: p(100 + side * 58, 40))
            wing.addCurve(to: p(100 + side * 34, 110), control1: p(100 + side * 72, 92), control2: p(100 + side * 52, 104))
            wing.addCurve(to: p(100 + side * 30, 142), control1: p(100 + side * 48, 120), control2: p(100 + side * 44, 138))
            wing.addCurve(to: p(100, 106), control1: p(100 + side * 14, 142), control2: p(100 + side * 4, 124))
            c.fill(wing, with: .color(hex(0x2A2458)))
            c.fill(disc(100 + side * 46, 72, 7), with: .color(hex(0xF08A5D)))
        }
        c.fill(Path(ellipseIn: CGRect(x: 95, y: 72, width: 10, height: 52)), with: .color(hex(0x17133A)))
        c.fill(Path(CGRect(x: 48, y: 190, width: 104, height: 110)), with: .color(hex(0x17133A)))
        c.fill(shape([p(40, 192), p(100, 166), p(160, 192)]), with: .color(hex(0x17133A)))
        for row in 0..<4 { for col in 0..<4 {
            let lit = row == 1 && col == 2
            c.fill(Path(roundedRect: CGRect(x: 60 + CGFloat(col) * 21.5, y: 204 + CGFloat(row) * 25, width: 14, height: 16), cornerRadius: 1),
                   with: .color(lit ? hex(0xFFC65C) : hex(0x4A3B78)))
        } }
    }

    /// A coffee cup for a planet, with a saucer of rings.
    private func orbit(_ c: inout GraphicsContext) {
        sky(&c, 0xF26B4E, 0xF9B277)
        for (x, y, r) in [(28, 40, 2.2), (170, 30, 1.8), (150, 84, 2.6), (40, 110, 1.6), (22, 250, 2), (178, 236, 2.4), (96, 34, 1.5)] as [(CGFloat, CGFloat, CGFloat)] {
            c.fill(disc(x, y, r), with: .color(hex(0xFFF3DF)))
        }
        c.drawLayer { l in
            l.translateBy(x: 100, y: 166); l.rotate(by: .degrees(-14))
            l.stroke(Path(ellipseIn: CGRect(x: -86, y: -24, width: 172, height: 52)), with: .color(hex(0xFFF3DF)), lineWidth: 9)
            l.fill(Path(ellipseIn: CGRect(x: -52, y: -52, width: 104, height: 104)), with: .color(hex(0x7A2438)))
            l.fill(Path(ellipseIn: CGRect(x: -36, y: -46, width: 72, height: 30)), with: .color(hex(0x4B1526)))
            // The near half of the ring passes in front.
            l.clip(to: Path(CGRect(x: -100, y: 4, width: 200, height: 60)))
            l.stroke(Path(ellipseIn: CGRect(x: -86, y: -24, width: 172, height: 52)), with: .color(hex(0xFFF3DF)), lineWidth: 9)
        }
        for i in 0..<3 {
            let x = 76 + CGFloat(i) * 22
            var steam = Path()
            steam.move(to: p(x, 106)); steam.addCurve(to: p(x, 58), control1: p(x + 16, 90), control2: p(x - 16, 74))
            c.stroke(steam, with: .color(hex(0xFFF3DF, 0.85)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
    }

    /// A croissant moon over a street of dark roofs.
    private func bakery(_ c: inout GraphicsContext) {
        sky(&c, 0x0F4C5C, 0x1F7A7A)
        c.drawLayer { l in
            l.fill(disc(100, 112, 58), with: .color(hex(0xF4B860)))
            l.blendMode = .destinationOut
            l.fill(disc(124, 94, 48), with: .color(.black))
        }
        for (a, b) in [(p(44, 96), p(72, 116)), (p(48, 132), p(80, 134)), (p(68, 162), p(94, 144)), (p(104, 172), p(112, 146))] {
            c.stroke(Path { $0.move(to: a); $0.addLine(to: b) }, with: .color(hex(0xC97B2D)), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
        }
        for (x, y) in [(150, 60), (166, 124), (30, 46), (132, 102)] as [(CGFloat, CGFloat)] { c.fill(disc(x, y, 2), with: .color(hex(0xFDF0D5))) }
        c.fill(shape([p(0, 300), p(0, 236), p(34, 208), p(68, 236), p(68, 222), p(104, 194), p(140, 222), p(140, 240), p(170, 216), p(200, 240), p(200, 300)]), with: .color(hex(0x08303B)))
        c.fill(Path(roundedRect: CGRect(x: 88, y: 238, width: 32, height: 40), cornerRadius: 16), with: .color(hex(0xF4B860)))
        c.fill(Path(CGRect(x: 88, y: 262, width: 32, height: 38)), with: .color(hex(0xF4B860)))
    }

    /// A fox's face, in the rain.
    private func fox(_ c: inout GraphicsContext) {
        sky(&c, 0xE9DFCB, 0xCBD8D2)
        for i in 0..<16 {
            let x = CGFloat((i * 53) % 200), y = CGFloat((i * 37) % 130)
            c.stroke(Path { $0.move(to: p(x, y)); $0.addLine(to: p(x - 7, y + 22)) }, with: .color(hex(0x3F6C74, 0.55)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        c.fill(shape([p(30, 104), p(76, 146), p(34, 178)]), with: .color(hex(0xD9572B)))
        c.fill(shape([p(170, 104), p(124, 146), p(166, 178)]), with: .color(hex(0xD9572B)))
        c.fill(shape([p(40, 124), p(64, 146), p(42, 164)]), with: .color(hex(0x4A1C14)))
        c.fill(shape([p(160, 124), p(136, 146), p(158, 164)]), with: .color(hex(0x4A1C14)))
        c.fill(shape([p(64, 140), p(136, 140), p(172, 184), p(100, 268), p(28, 184)]), with: .color(hex(0xE8693A)))
        c.fill(shape([p(28, 184), p(84, 200), p(100, 268)]), with: .color(hex(0xFFF6E9)))
        c.fill(shape([p(172, 184), p(116, 200), p(100, 268)]), with: .color(hex(0xFFF6E9)))
        c.fill(disc(72, 184, 6), with: .color(hex(0x2B1210)))
        c.fill(disc(128, 184, 6), with: .color(hex(0x2B1210)))
        c.fill(disc(100, 262, 9), with: .color(hex(0x2B1210)))
    }

    /// A lighthouse sending rings of radio over the sea.
    private func salt(_ c: inout GraphicsContext) {
        sky(&c, 0xF7C9B6, 0xF3E3D3)
        for (i, r) in [CGFloat(34), 58, 82, 106].enumerated() {
            c.stroke(disc(100, 84, r), with: .color(hex(0xD8344A, 0.9 - Double(i) * 0.2)), lineWidth: 6)
        }
        c.fill(shape([p(84, 96), p(116, 96), p(126, 250), p(74, 250)]), with: .color(hex(0xFFFDF8)))
        c.fill(shape([p(81.5, 134), p(118.5, 134), p(121, 168), p(79, 168)]), with: .color(hex(0xD8344A)))
        c.fill(shape([p(76.6, 206), p(123.4, 206), p(126, 240), p(74, 240)]), with: .color(hex(0xD8344A)))
        c.fill(Path(CGRect(x: 86, y: 74, width: 28, height: 22)), with: .color(hex(0xFFC65C)))
        c.fill(shape([p(80, 76), p(100, 56), p(120, 76)]), with: .color(hex(0x1E3A5F)))
        for (y, v) in [(236, 0x2E6E8E), (256, 0x1E3A5F)] as [(CGFloat, UInt32)] {
            var sea = Path(); sea.move(to: p(0, 300)); sea.addLine(to: p(0, y))
            for i in 0..<5 {
                let x = CGFloat(i) * 40
                sea.addQuadCurve(to: p(x + 20, y), control: p(x + 10, y - 11)); sea.addQuadCurve(to: p(x + 40, y), control: p(x + 30, y + 11))
            }
            sea.addLine(to: p(200, 300)); sea.closeSubpath()
            c.fill(sea, with: .color(hex(v)))
        }
    }
}

/// A pretend screenshot of a streaming app, with the sample shows in it. The demo reads this very
/// picture with the same text recognizer that reads real screenshots.
struct SampleScreenshot: View {
    static let size = CGSize(width: 800, height: 500)
    static let poster = CGSize(width: 126, height: 189)

    /// Where a show's poster sits in the picture.
    static func posterFrame(_ show: SampleShow) -> CGRect {
        CGRect(x: 41 + CGFloat(show.rawValue) * 148, y: 242, width: poster.width, height: poster.height)
    }

    /// Roughly where a show's name is written, as fractions of the picture.
    static func titleBox(_ show: SampleShow) -> CGRect {
        let f = posterFrame(show)
        return CGRect(x: f.minX / size.width, y: (f.maxY + 11) / size.height, width: f.width / size.width, height: 16 / size.height)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0.055, green: 0.06, blue: 0.08)
            // The featured show, with the picture fading into the page.
            Rectangle()
                .fill(LinearGradient(colors: [Color(red: 0.95, green: 0.42, blue: 0.3), Color(red: 0.98, green: 0.7, blue: 0.47)], startPoint: .top, endPoint: .bottom))
                .frame(width: 800, height: 450)
                .overlay(alignment: .trailing) { SamplePoster(show: .orbit).frame(width: 300, height: 450).offset(x: -60) }
                .offset(y: -20)
                .frame(width: 800, height: 210)
                .clipped()
                .overlay(LinearGradient(colors: [Color(red: 0.055, green: 0.06, blue: 0.08), .clear], startPoint: .leading, endPoint: .center))
                .overlay(LinearGradient(colors: [.clear, Color(red: 0.055, green: 0.06, blue: 0.08)], startPoint: .center, endPoint: UnitPoint(x: 0.5, y: 0.97)))
            // Covers the featured picture's bottom edge, which shows as a hairline when scaled.
            Color(red: 0.055, green: 0.06, blue: 0.08).frame(width: 800, height: 8).offset(y: 205)
            HStack(spacing: 26) {
                Text("Home").foregroundStyle(.white)
                Text("TV Shows"); Text("Movies"); Text("My List")
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.white.opacity(0.6))
            .offset(x: 41, y: 24)
            HStack(spacing: 10) {
                Label("Play", systemImage: "play.fill").foregroundStyle(.black)
                    .padding(.horizontal, 18).frame(height: 34).background(Capsule().fill(.white))
                Text("More Info").foregroundStyle(.white)
                    .padding(.horizontal, 18).frame(height: 34).background(Capsule().fill(.white.opacity(0.18)))
            }
            .font(.system(size: 14, weight: .semibold))
            .offset(x: 41, y: 128)
            Text("Continue Watching")
                .font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                .offset(x: 41, y: 206)
            ForEach(SampleShow.allCases) { show in
                let f = Self.posterFrame(show)
                SamplePoster(show: show)
                    .frame(width: f.width, height: f.height)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .offset(x: f.minX, y: f.minY)
                Text(show.name)
                    .font(.system(size: 14.5, weight: .medium)).foregroundStyle(.white.opacity(0.92))
                    .frame(width: f.width + 18)
                    .offset(x: f.minX - 9, y: f.maxY + 10)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .dark)
    }
}

#if DEBUG
#Preview { SampleScreenshot() }
#endif
