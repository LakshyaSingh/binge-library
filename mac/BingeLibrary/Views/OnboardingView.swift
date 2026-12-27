import SwiftUI

/// The first-run welcome, set in the same small cinema as the install window. The screen lights up,
/// "Get Started" moves you through it, and the first thing you do is the thing the app is for:
/// drop a screenshot and watch its shows land on a shelf. Then the TMDB key, alerts, and back out
/// to the cinema. Shown once, to people without a TMDB key; Help ▸ Welcome to Binge Library shows it again.
struct OnboardingView: View {
    enum Finish { case addScreenshots, library }
    enum Page: Int { case welcome, tryIt, connect, alerts, done }

    let finish: (Finish) -> Void
    var startPage = 0

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: Page = .welcome
    @State private var forward = true
    /// The cinema's screen comes on a moment after the window opens.
    @State private var lit = false
    @State private var triedIt = false

    /// Past the screen, on the pages in the middle.
    private var inside: Bool { page != .welcome && page != .done }

    var body: some View {
        ZStack {
            CinemaStage(lit: lit, inside: inside, reduceMotion: reduceMotion) { scale in
                if page == .welcome {
                    WelcomeScreen(scale: scale, start: lit, next: next)
                        .transition(.opacity)
                } else if page == .done {
                    DoneScreen(scale: scale, finish: finish)
                        .transition(.opacity)
                }
            }
            .ignoresSafeArea()

            if inside {
                VStack(spacing: 0) {
                    ZStack {
                        Group {
                            switch page {
                            case .tryIt: TryItPage(done: $triedIt)
                            case .connect: fitting { ConnectPage(next: next) }
                            default: fitting { AlertsPage() }
                            }
                        }
                        .id(page)
                        .transition(pageTransition)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // The dragged screenshot passes over the footer, not under it.
                    .zIndex(1)
                    footer.padding(.bottom, 26)
                }
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 0.94)).animation(.spring(response: 0.6, dampingFraction: 1).delay(0.4)),
                    removal: .opacity.animation(.easeOut(duration: 0.18))))
            }
        }
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .onAppear { page = Page(rawValue: startPage) ?? .welcome }
        .task {
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(350)) }
            withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .easeInOut(duration: 0.9)) { lit = true }
            // Get the reader ready behind the welcome, once its animation is over.
            try? await Task.sleep(for: .seconds(2.2))
            SampleReader.start()
        }
    }

    /// A page centered in the window, scrolling only when the window is too short for it.
    private func fitting<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let page = content().padding(.horizontal, 40).padding(.vertical, 16)
        return ViewThatFits(in: .vertical) {
            page
            ScrollView { page.frame(maxWidth: .infinity) }
        }
    }

    private var pageTransition: AnyTransition {
        if reduceMotion { return .opacity }
        let inset: CGFloat = 70
        return .asymmetric(
            insertion: .offset(x: forward ? inset : -inset).combined(with: .opacity).combined(with: .modifier(active: Blur(r: 12), identity: Blur(r: 0))),
            removal: .offset(x: forward ? -inset : inset).combined(with: .opacity).combined(with: .modifier(active: Blur(r: 12), identity: Blur(r: 0))))
    }

    private func next() { go(to: page.rawValue + 1) }

    private func go(to target: Int) {
        guard let target = Page(rawValue: target) else { return }
        forward = target.rawValue > page.rawValue
        let throughScreen = inside != (target != .welcome && target != .done)
        withAnimation(throughScreen ? .spring(response: 0.95, dampingFraction: 1) : .spring(response: 0.55, dampingFraction: 1)) { page = target }
    }

    /// A plain text button with a click area much larger than its word.
    private func quiet(_ title: String, alignment: Alignment, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).frame(width: 140, height: 44, alignment: alignment).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }

    /// Back, the page dots, and Continue.
    private var footer: some View {
        HStack {
            quiet("Back", alignment: .leading) { go(to: page.rawValue - 1) }
            Spacer()
            HStack(spacing: 7) {
                ForEach(1..<4, id: \.self) { i in
                    Capsule()
                        .fill(Color.primary.opacity(i == page.rawValue ? 0.85 : 0.18))
                        .frame(width: i == page.rawValue ? 22 : 7, height: 7)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 1), value: page)
            .accessibilityElement()
            .accessibilityLabel("Step \(page.rawValue) of 3")
            Spacer()
            Group {
                if page == .tryIt && !triedIt {
                    quiet("Skip", alignment: .trailing, action: next)
                } else if page == .connect && !model.hasTMDB {
                    quiet("Set Up Later", alignment: .trailing, action: next)
                } else {
                    Button("Continue", action: next)
                        .buttonStyle(OnboardingButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
            }
            .frame(width: 140, alignment: .trailing)
        }
        .font(.body.weight(.medium))
        .frame(height: 44)
        .frame(maxWidth: 700)
        .padding(.horizontal, 40)
    }
}

// MARK: The cinema

/// The room, with content on its screen. `inside` moves the camera through the screen until its
/// light is the whole window; the pages in the middle sit on that. Reduce Motion fades instead.
private struct CinemaStage<Content: View>: View {
    let lit: Bool
    let inside: Bool
    let reduceMotion: Bool
    /// Given how large to draw, relative to a screen 500 points tall.
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let screen = Self.screen(in: size)
            let anchor = UnitPoint(x: screen.midX / max(size.width, 1), y: screen.midY / max(size.height, 1))
            // Just enough for the screen to cover the window, corners included.
            let cover = 1.06 * max(2 * max(screen.midX, size.width - screen.midX) / max(screen.width, 1),
                                   2 * max(screen.midY, size.height - screen.midY) / max(screen.height, 1))
            let zoom = inside && !reduceMotion ? cover : 1
            ZStack {
                ZStack {
                    room(screen, light: 0)
                    room(screen, light: 1).opacity(lit ? 1 : 0)
                    Canvas { c, _ in c.withCGContext { CinemaArt.screen($0, screen, radius: 14) } }
                        .opacity(lit ? 1 : 0)
                    content(min(screen.height / 500, screen.width / 860))
                        .frame(width: screen.width, height: screen.height)
                        .position(x: screen.midX, y: screen.midY)
                        // The screen is always light, whatever the Mac's appearance.
                        .environment(\.colorScheme, .light)
                }
                .scaleEffect(zoom, anchor: anchor)
                // The seats are nearer than the screen, so they rush past sooner.
                ZStack {
                    seats(size, light: 0)
                    seats(size, light: 1).opacity(lit ? 1 : 0)
                }
                .scaleEffect(zoom == 1 ? 1 : zoom * 1.5, anchor: anchor)
                .accessibilityHidden(true)
                // This layer covers the window, so clicks have to pass through to the screen's buttons.
                .allowsHitTesting(false)
                // Fades in once the camera is nearly through the screen, and out at once on the way back.
                OnboardingSurface().opacity(inside ? 1 : 0).allowsHitTesting(false)
                    .animation(.easeInOut(duration: 0.35).delay(inside && !reduceMotion ? 0.32 : 0), value: inside)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
    }

    private func room(_ screen: CGRect, light: CGFloat) -> some View {
        Canvas { c, size in
            c.withCGContext { ctx in
                CinemaArt.room(ctx, size: size, screen: screen, light: light)
                // The screen before it lights up, so the curtain never shows through it.
                ctx.addPath(CGPath(roundedRect: screen, cornerWidth: 14, cornerHeight: 14, transform: nil))
                ctx.setFillColor(CinemaArt.rgb(34, 17, 22)); ctx.fillPath()
            }
        }
        .accessibilityHidden(true)
    }

    private func seats(_ size: CGSize, light: CGFloat) -> some View {
        Canvas { c, size in c.withCGContext { CinemaArt.seats($0, size: size, top: size.height * 0.815, light: light) } }
    }

    static func screen(in size: CGSize) -> CGRect {
        let top = size.height * 0.085, height = size.height * 0.67
        let width = min(size.width * 0.80, height * 1.95)
        return CGRect(x: (size.width - width) / 2, y: top, width: width, height: height)
    }
}

/// What the middle pages sit on: the lit screen up close, or the same place with the lights down in Dark Mode.
private struct OnboardingSurface: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        ZStack {
            dark ? Color(red: 0.085, green: 0.066, blue: 0.074) : Color(red: 1, green: 0.985, blue: 0.98)
            RadialGradient(colors: [dark ? Color.brand.opacity(0.13) : .white, .clear], center: .top, startRadius: 0, endRadius: 900)
        }
    }
}

// MARK: Welcome

private struct WelcomeScreen: View {
    let scale: CGFloat
    /// Waits for the screen to light up.
    let start: Bool
    let next: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0

    var body: some View {
        VStack(spacing: 0) {
            FanMark(open: step >= 1, size: 0.68 * scale)
                .frame(height: 200 * scale)
                .padding(.bottom, 20 * scale)
            Text("Binge Library")
                .font(.system(size: 54 * scale, weight: .bold)).tracking(-1.8 * scale)
                .opacity(step >= 2 ? 1 : 0)
                .blur(radius: step >= 2 ? 0 : 12)
                .offset(y: step >= 2 ? 0 : 14)
            Text("Every show you screenshot. In one watchlist.")
                .font(.system(size: max(13, 19 * scale), weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.top, 6 * scale)
                .opacity(step >= 3 ? 1 : 0)
                .blur(radius: step >= 3 ? 0 : 8)
            Button("Get Started", action: next)
                .buttonStyle(OnboardingButtonStyle(large: scale > 0.8))
                .keyboardShortcut(.defaultAction)
                .padding(.top, 28 * scale)
                .opacity(step >= 4 ? 1 : 0)
                .scaleEffect(step >= 4 ? 1 : 0.92)
        }
        .task(id: start) {
            guard start else { return }
            if reduceMotion { step = 4; return }
            for s in 1...4 {
                try? await Task.sleep(for: .milliseconds(s == 1 ? 450 : 260))
                if Task.isCancelled { return }
                withAnimation(.spring(response: s == 1 ? 0.9 : 0.7, dampingFraction: s == 1 ? 0.72 : 1)) { step = s }
            }
        }
    }
}

// MARK: Try it

/// The whole app in one gesture: drag a screenshot onto the shelf, and its shows come out of it.
/// The sample is read by the same on-device recognizer that reads real screenshots.
private struct TryItPage: View {
    @Binding var done: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Phase { case waiting, reading, lifted }
    @State private var phase: Phase = .waiting
    @State private var drag: CGSize = .zero
    @State private var dragging = false
    @State private var overShelf = false
    @State private var nudge: CGFloat = 0
    /// How far the light has swept across the screenshot, 0 to 1.
    @State private var sweep: CGFloat = 0
    /// Where the recognizer found each title, as fractions of the screenshot.
    @State private var found: [SampleShow: CGRect] = [:]
    @State private var marked: Set<SampleShow> = []
    @State private var landed: Set<SampleShow> = []

    var body: some View {
        GeometryReader { geo in
            let l = Layout(size: geo.size)
            ZStack {
                headline(l)
                    .frame(width: geo.size.width - 60)
                    .position(x: geo.size.width / 2, y: l.headlineY)
                shelf(l)
                screenshot(l)
                ForEach(SampleShow.allCases) { show in
                    if phase == .lifted { poster(show, l) }
                }
            }
        }
        .task {
            SampleReader.start()
            #if DEBUG
            // -BLOnboardingRead YES: run the demo without a drag, to photograph it.
            if UserDefaults.standard.bool(forKey: "BLOnboardingRead") { try? await Task.sleep(for: .seconds(1)); read(); return }
            #endif
            // A small lift, twice, says "this one moves".
            guard !reduceMotion, !done else { return }
            for _ in 0..<2 {
                try? await Task.sleep(for: .seconds(1.6))
                guard phase == .waiting, !dragging, !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { nudge = -16 }
                try? await Task.sleep(for: .milliseconds(330))
                withAnimation(.spring(response: 0.6, dampingFraction: 0.62)) { nudge = 0 }
            }
        }
        .onAppear {
            // Coming back to this page shows how it ended.
            if done { phase = .lifted; landed = Set(SampleShow.allCases) }
        }
    }

    // MARK: Layout

    /// Everything is placed by hand, so posters can fly from the picture to the shelf.
    private struct Layout {
        let size: CGSize
        /// Designed for a page 640 points tall, and scaled down to fit shorter windows.
        var k: CGFloat { min(1.15, size.height / 640, size.width / 940) }
        var cx: CGFloat { size.width / 2 }
        var top: CGFloat { max(0, (size.height - 640 * k) / 2) }

        var headlineY: CGFloat { top + 62 * k }
        var shelf: CGRect { CGRect(x: cx - 370 * k, y: top + 134 * k, width: 740 * k, height: 214 * k) }
        /// The screenshot at rest, and while it's being read.
        var rest: CGRect { CGRect(x: cx - 180 * k, y: top + 384 * k, width: 360 * k, height: 225 * k) }
        var reading: CGRect { CGRect(x: cx - 344 * k, y: top + 150 * k, width: 688 * k, height: 430 * k) }

        func slot(_ i: Int) -> CGRect {
            CGRect(x: shelf.minX + (24 + CGFloat(i) * 141) * k, y: shelf.minY + 14 * k, width: 124 * k, height: 186 * k)
        }
        /// Where a poster ends up: the shelf, moved to the middle and larger once the screenshot is gone.
        func final(_ i: Int) -> CGRect {
            let w = 160 * k, gap = 24 * k, all = w * 5 + gap * 4
            return CGRect(x: cx - all / 2 + CGFloat(i) * (w + gap), y: top + 222 * k, width: w, height: w * 1.5)
        }
        func inPicture(_ show: SampleShow) -> CGRect {
            let s = reading.width / SampleScreenshot.size.width, f = SampleScreenshot.posterFrame(show)
            return CGRect(x: reading.minX + f.minX * s, y: reading.minY + f.minY * s, width: f.width * s, height: f.height * s)
        }
    }

    // MARK: Pieces

    private var words: (String, String) {
        switch phase {
        case .waiting: ("Drag the screenshot onto the shelf.", "This is how shows get into Binge Library. Try it with a sample.")
        case .reading: ("Looking for shows.", "Your Mac is reading the picture right now.")
        case .lifted: ("One screenshot. Five shows.", "With your own, each one comes with its episodes, trailers and where it streams.")
        }
    }

    private func headline(_ l: Layout) -> some View {
        VStack(spacing: 8 * l.k) {
            Text(words.0).font(.system(size: 38 * l.k, weight: .bold)).tracking(-1 * l.k)
            Text(words.1).font(.system(size: max(13, 17 * l.k))).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .lineLimit(1).minimumScaleFactor(0.7)
        .id(phase)
        .transition(.opacity.combined(with: .modifier(active: Blur(r: reduceMotion ? 0 : 8), identity: Blur(r: 0))))
        .accessibilityElement(children: .combine)
    }

    private func shelf(_ l: Layout) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26 * l.k, style: .continuous)
                .fill(overShelf ? Color.brand.opacity(0.12) : Color.primary.opacity(0.035))
                .overlay(RoundedRectangle(cornerRadius: 26 * l.k, style: .continuous)
                    .strokeBorder(overShelf ? Color.brand : .clear, lineWidth: 2))
                .frame(width: l.shelf.width, height: l.shelf.height)
                .position(x: l.shelf.midX, y: l.shelf.midY)
            ForEach(SampleShow.allCases) { show in
                let f = l.slot(show.rawValue)
                RoundedRectangle(cornerRadius: 11 * l.k, style: .continuous)
                    .strokeBorder(overShelf ? Color.brand.opacity(0.7) : Color.primary.opacity(0.2),
                                  style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .frame(width: f.width, height: f.height)
                    .position(x: f.midX, y: f.midY)
            }
        }
        .scaleEffect(overShelf && !reduceMotion ? 1.015 : 1)
        .opacity(phase == .waiting ? 1 : 0)
        .animation(.spring(response: 0.3, dampingFraction: 1), value: overShelf)
        .accessibilityHidden(true)
    }

    private func screenshot(_ l: Layout) -> some View {
        let f = phase == .waiting ? l.rest : l.reading
        // Drawn at one size and scaled, so moving and growing it stays smooth.
        let s = f.width / SampleScreenshot.size.width
        return SampleScreenshot()
            .overlay(alignment: .topLeading) { marks }
            .overlay { beam }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1.5))
            // One flat picture, so it fades as a whole.
            .compositingGroup()
            .scaleEffect(s * (dragging ? 1.05 : 1))
            .frame(width: f.width, height: f.height)
            .shadow(color: .black.opacity(dragging ? 0.34 : 0.22), radius: dragging ? 34 : 18, y: dragging ? 22 : 9)
            .rotationEffect(.degrees(dragging && !reduceMotion ? max(-5, min(5, drag.width / 60)) : 0))
            .contentShape(Rectangle())
            .pointerStyle(phase == .waiting ? (dragging ? .grabActive : .grabIdle) : .default)
            .position(x: f.midX + drag.width, y: f.midY + drag.height + nudge)
            .gesture(dragGesture(l))
            // A click does it too, for anyone who can't or won't drag.
            .onTapGesture { read() }
            .opacity(phase == .lifted ? 0 : 1)
            .offset(y: phase == .lifted && !reduceMotion ? 60 : 0)
            .allowsHitTesting(phase == .waiting)
            .accessibilityElement()
            .accessibilityLabel("Sample screenshot with five shows")
            .accessibilityHint("Adds the shows to the shelf")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { read() }
            .accessibilityHidden(phase != .waiting)
    }

    private func dragGesture(_ l: Layout) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { g in
                guard phase == .waiting else { return }
                if !dragging { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { dragging = true; nudge = 0 } }
                drag = g.translation
                let center = CGPoint(x: l.rest.midX + drag.width, y: l.rest.midY + drag.height)
                overShelf = l.shelf.insetBy(dx: -60, dy: -46).contains(center)
            }
            .onEnded { g in
                guard phase == .waiting else { return }
                // Count where a flick was heading, not only where it was let go.
                let center = CGPoint(x: l.rest.midX + g.predictedEndTranslation.width, y: l.rest.midY + g.predictedEndTranslation.height)
                if overShelf || l.shelf.insetBy(dx: -60, dy: -120).contains(center) {
                    read()
                } else {
                    overShelf = false
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.78)) { drag = .zero; dragging = false }
                }
            }
    }

    /// Outlines around the titles the recognizer found, on the screenshot's own grid.
    private var marks: some View {
        ZStack(alignment: .topLeading) {
            ForEach(SampleShow.allCases) { show in
                if let box = found[show] {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.brand.opacity(0.22))
                        .strokeBorder(Color.brand, lineWidth: 2.5)
                        .frame(width: box.width * SampleScreenshot.size.width + 18, height: box.height * SampleScreenshot.size.height + 12)
                        .offset(x: box.minX * SampleScreenshot.size.width - 9, y: box.minY * SampleScreenshot.size.height - 6)
                        .opacity(marked.contains(show) ? 1 : 0)
                }
            }
        }
    }

    /// The light that sweeps the picture while it's read.
    private var beam: some View {
        LinearGradient(colors: [.clear, Color.brand.opacity(0.1), Color(red: 1, green: 0.75, blue: 0.68).opacity(0.75), .clear],
                       startPoint: .leading, endPoint: .trailing)
            .frame(width: 210)
            .offset(x: (sweep - 0.5) * (SampleScreenshot.size.width + 420))
            .blendMode(.plusLighter)
            .opacity(phase == .reading && !reduceMotion ? 1 : 0)
    }

    private func poster(_ show: SampleShow, _ l: Layout) -> some View {
        let home = landed.contains(show)
        let f = home ? l.final(show.rawValue) : l.inPicture(show)
        return VStack(spacing: 12 * l.k) {
            SamplePoster(show: show)
                .clipShape(RoundedRectangle(cornerRadius: 12 * l.k, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 14 * l.k, y: 8 * l.k)
                .frame(width: f.width, height: f.height)
            Text(show.name)
                .font(.system(size: max(11, 14 * l.k), weight: .medium))
                .lineLimit(1).fixedSize()
                .opacity(home ? 1 : 0)
                .frame(width: f.width, height: 18)
        }
        .position(x: f.midX, y: f.midY + (12 * l.k + 18) / 2)
        .transition(.identity)
    }

    // MARK: Reading

    private func read() {
        guard phase == .waiting else { return }
        overShelf = false
        withAnimation(.spring(response: 0.6, dampingFraction: 0.86)) {
            phase = .reading; drag = .zero; dragging = false; nudge = 0
        }
        SampleReader.start()
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            // The light passes over the picture until the reader is done, once at least. If macOS is
            // slow to load its text model, go on after three passes: the sample's titles are known.
            for pass in 0..<3 {
                sweep = 0
                withAnimation(.easeInOut(duration: 1.3)) { sweep = 1 }
                try? await Task.sleep(for: .milliseconds(pass == 0 && SampleReader.lines != nil ? 420 : 1350))
                if SampleReader.lines != nil { break }
            }
            let lines = SampleReader.lines ?? []
            for show in SampleShow.allCases {
                found[show] = lines.first { $0.text.compare(show.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }?.box
                    ?? SampleScreenshot.titleBox(show)
            }
            for show in SampleShow.allCases {
                try? await Task.sleep(for: .milliseconds(reduceMotion ? 60 : 210))
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { _ = marked.insert(show) }
            }
            try? await Task.sleep(for: .milliseconds(650))
            // Posters appear exactly over the ones in the picture, then leave it.
            withAnimation(reduceMotion ? .easeInOut(duration: 0.3) : .spring(response: 0.6, dampingFraction: 1)) { phase = .lifted }
            for show in SampleShow.allCases {
                withAnimation(reduceMotion ? .easeInOut(duration: 0.3) : .spring(response: 0.62, dampingFraction: 0.76).delay(Double(show.rawValue) * 0.07)) {
                    _ = landed.insert(show)
                }
            }
            try? await Task.sleep(for: .milliseconds(500))
            withAnimation(.easeOut(duration: 0.25)) { done = true }
        }
    }
}

/// Reads the sample screenshot, the very picture on screen, with the app's own recognizer.
/// macOS takes a few seconds to load its text model the first time an app uses it, so this starts early.
@MainActor private enum SampleReader {
    private(set) static var lines: [TextRecognizer.Line]?
    private static var started = false

    static func start() {
        guard !started else { return }
        started = true
        let renderer = ImageRenderer(content: SampleScreenshot())
        renderer.scale = 2
        guard let picture = renderer.cgImage else { lines = []; return }
        Task {
            #if DEBUG
            let began = Date()
            #endif
            lines = await Task.detached(priority: .userInitiated) { (try? TextRecognizer.lines(in: picture)) ?? [] }.value
            #if DEBUG
            FileHandle.standardError.write(Data("sample read in \(Date().timeIntervalSince(began))s: \(lines?.count ?? 0) lines\n".utf8))
            #endif
        }
    }
}

// MARK: Connect

private struct ConnectPage: View {
    let next: () -> Void
    @Environment(AppModel.self) private var model
    @State private var key = ""
    @State private var state: Check = .idle
    @State private var showExtras = false
    @State private var gemini = ""
    @State private var omdb = ""
    @FocusState private var focused: Bool

    enum Check: Equatable { case idle, checking, bad, offline }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: model.hasTMDB ? "checkmark.seal.fill" : "key.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(model.hasTMDB ? Color.green : Color.brand)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 64, height: 64)
                .background(Circle().fill(Color.primary.opacity(0.06)))
                .padding(.bottom, 22)
            Text(model.hasTMDB ? "You’re connected." : "Connect The Movie Database.")
                .font(.system(size: 40, weight: .bold)).tracking(-1)
                .contentTransition(.opacity)
            Text("This is where posters, episodes and streaming services come from. A key is free, and takes about a minute to get.")
                .font(.system(size: 17)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)

            if model.hasTMDB {
                Label("Your key is saved in your Mac’s Keychain.", systemImage: "lock.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.top, 30)
                    .transition(.opacity.combined(with: .offset(y: 8)))
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    step(1, "Create a free account, then open the API page.") {
                        Link(destination: URL(string: "https://www.themoviedb.org/settings/api")!) {
                            Label("Open themoviedb.org", systemImage: "arrow.up.right")
                                .labelStyle(TrailingIconLabel())
                        }
                        .buttonStyle(OnboardingButtonStyle(secondary: true))
                    }
                    step(2, "Copy your API Key and paste it here. It connects by itself.") {
                        HStack(spacing: 10) {
                            SecureField("", text: $key, prompt: Text("API key or read access token").foregroundStyle(.tertiary))
                                .textFieldStyle(.plain)
                                .font(.system(size: 16, design: .monospaced))
                                .focused($focused)
                                .onSubmit(connect)
                                .padding(.horizontal, 16)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(state == .bad ? Color.red.opacity(0.8) : Color.primary.opacity(focused ? 0.35 : 0.12), lineWidth: 1))
                                .onChange(of: key) {
                                    if state != .checking { state = .idle }
                                    if Self.looksComplete(key) { connect() }
                                }
                            Button(action: connect) {
                                if state == .checking { ProgressView().controlSize(.small) } else { Text("Connect") }
                            }
                            .buttonStyle(OnboardingButtonStyle())
                            .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty || state == .checking)
                        }
                    }
                    if state == .bad || state == .offline {
                        Text(state == .bad ? "TMDB didn’t accept that key. Check you copied the whole API Key."
                                           : "Couldn’t reach TMDB. Check your internet connection and try again.")
                            .font(.callout).foregroundStyle(Color.red)
                            .padding(.leading, 44)
                            .transition(.opacity)
                    }
                }
                .padding(.top, 30)
                .transition(.opacity)
            }

            // Optional keys, folded away so the one that matters stays clear.
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 1)) { showExtras.toggle() }
                } label: {
                    Label("Optional: sharper screenshot reading and critic scores", systemImage: "chevron.right")
                        .labelStyle(RotatingChevronLabel(open: showExtras))
                }
                .buttonStyle(.plain)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                if showExtras {
                    extraField("Gemini", text: $gemini, saved: model.hasGemini,
                               note: "Reads screenshots most accurately. Without it, your Mac reads them on its own.",
                               link: "https://aistudio.google.com/apikey")
                    extraField("OMDb", text: $omdb, saved: model.hasOMDb,
                               note: "Adds IMDb, Rotten Tomatoes and Metacritic scores to title pages.",
                               link: "https://www.omdbapi.com/apikey.aspx")
                        .onDisappear(perform: saveExtras)
                }
            }
            .padding(.top, 30)
        }
        .frame(maxWidth: 560, alignment: .leading)
        .animation(.spring(response: 0.45, dampingFraction: 1), value: model.hasTMDB)
        .animation(.easeOut(duration: 0.2), value: state)
        .onAppear { if !model.hasTMDB { focused = true } }
        #if DEBUG
        // -BLOnboardingKey <text>: puts a made-up key in the field, to check what happens after a paste.
        .task { if let k = UserDefaults.standard.string(forKey: "BLOnboardingKey") { try? await Task.sleep(for: .seconds(1)); key = k } }
        #endif
        .onDisappear(perform: saveExtras)
    }

    private func step<Content: View>(_ n: Int, _ text: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text("\(n)")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.primary.opacity(0.08)))
            VStack(alignment: .leading, spacing: 10) {
                Text(text).font(.system(size: 15, weight: .medium)).padding(.top, 4)
                content()
            }
        }
    }

    private func extraField(_ name: String, text: Binding<String>, saved: Bool, note: String, link: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(name).font(.system(size: 14, weight: .semibold)).frame(width: 60, alignment: .leading)
                SecureField("", text: text, prompt: Text(saved ? "Saved" : "API key").foregroundStyle(.tertiary))
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, design: .monospaced))
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.06)))
                Link("Get a key", destination: URL(string: link)!)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.brand)
            }
            Text(note).font(.system(size: 12.5)).foregroundStyle(.secondary).padding(.leading, 70)
        }
    }

    /// A v3 key is 32 hex characters; a v4 read access token is a long JWT with three parts.
    private static func looksComplete(_ text: String) -> Bool {
        let k = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if k.count == 32 { return k.allSatisfy(\.isHexDigit) }
        return k.count > 150 && k.hasPrefix("eyJ") && k.split(separator: ".").count == 3
    }

    private func connect() {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty, state != .checking else { return }
        state = .checking
        Task {
            do {
                // A quick search proves the key works before it's saved.
                _ = try await TMDBClient(key: k).search("Severance")
                model.saveKeys(tmdb: k)
                key = ""
                state = .idle
                try? await Task.sleep(for: .milliseconds(900))
                next()
            } catch TMDBError.badKey {
                state = .bad
            } catch TMDBError.http(let code, _) where code == 401 || code == 404 {
                state = .bad
            } catch {
                state = .offline
            }
        }
    }

    private func saveExtras() {
        let g = gemini.trimmingCharacters(in: .whitespacesAndNewlines)
        let o = omdb.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !g.isEmpty || !o.isEmpty else { return }
        model.saveKeys(gemini: g.isEmpty ? nil : g, omdb: o.isEmpty ? nil : o)
        gemini = ""; omdb = ""
    }
}

// MARK: Alerts

private struct AlertsPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var alerts = AlertCenter.shared.enabled
    @State private var login = AlertCenter.shared.openAtLogin
    /// The sample alert drops in when the page opens, and again when alerts are turned on.
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            banner
                .offset(y: shown || reduceMotion ? 0 : -90)
                .scaleEffect(shown || reduceMotion ? 1 : 0.94)
                .opacity(shown ? 1 : 0)
                .padding(.bottom, 38)
            Text("Never miss a new season.")
                .font(.system(size: 40, weight: .bold)).tracking(-1)
            Text("Once a day, Binge Library checks your list and tells you what changed.")
                .font(.system(size: 17)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 10)

            VStack(spacing: 0) {
                toggleRow("Turn on alerts", "When a show returns, a season premieres, or a title becomes free on a service you pay for.", isOn: $alerts)
                Divider().padding(.leading, 18)
                toggleRow("Check in the background", "Opens Binge Library quietly when you log in, so the daily check still runs.", isOn: $login)
                    .disabled(!alerts)
                    .opacity(alerts ? 1 : 0.45)
            }
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(0.045)))
            .padding(.top, 32)
        }
        .frame(maxWidth: 560)
        .onChange(of: alerts) { _, on in
            AlertCenter.shared.enabled = on
            if on { drop() } else if login { login = false }
        }
        .onChange(of: login) { _, on in AlertCenter.shared.openAtLogin = on }
        .task { try? await Task.sleep(for: .milliseconds(420)); drop() }
    }

    private func drop() {
        shown = false
        withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .spring(response: 0.55, dampingFraction: 0.74)) { shown = true }
    }

    /// What an alert looks like, about one of the sample shows.
    private var banner: some View {
        HStack(spacing: 13) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text("Orbit Café is back").font(.system(size: 14, weight: .semibold))
                Text("Season 2 premieres tomorrow.").font(.system(size: 14)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            SamplePoster(show: .orbit)
                .frame(width: 30, height: 45)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .padding(.horizontal, 15).padding(.vertical, 12)
        .frame(width: 370)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
        .shadow(color: .black.opacity(0.16), radius: 24, y: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example alert: Orbit Café is back. Season 2 premieres tomorrow.")
    }

    private func toggleRow(_ title: String, _ text: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 16, weight: .semibold))
                Text(text).font(.system(size: 13.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Color.brand)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
    }
}

// MARK: Done

/// Back in the cinema, with posters on the screen: this week's popular ones once TMDB is
/// connected, or the sample shows before that.
private struct DoneScreen: View {
    let scale: CGFloat
    let finish: (OnboardingView.Finish) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0
    @State private var posters: [String] = []

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16 * scale) {
                ForEach(0..<5, id: \.self) { i in
                    // A shallow arc, like the cards in the icon.
                    let away = CGFloat(i - 2)
                    Group {
                        if posters.count >= 5 { PosterImage(url: posters[i], cornerRadius: 10 * scale) }
                        else { SamplePoster(show: SampleShow.allCases[i]).clipShape(RoundedRectangle(cornerRadius: 10 * scale, style: .continuous)) }
                    }
                    .frame(width: 118 * scale, height: 177 * scale)
                    .shadow(color: Color(red: 0.35, green: 0.05, blue: 0.1).opacity(0.25), radius: 12 * scale, y: 7 * scale)
                    .rotationEffect(.degrees(reduceMotion ? 0 : away * 3.2))
                    .offset(y: away * away * 5 * scale)
                    .offset(y: step >= 1 || reduceMotion ? 0 : 60 * scale)
                    .opacity(step >= 1 ? 1 : 0)
                    .animation(.spring(response: 0.7, dampingFraction: 0.78).delay(Double(abs(i - 2)) * 0.07), value: step)
                }
            }
            .accessibilityHidden(true)
            .padding(.bottom, 40 * scale)
            Text(model.hasTMDB ? "You’re all set." : "Almost there.")
                .font(.system(size: 48 * scale, weight: .bold)).tracking(-1.5 * scale)
                .opacity(step >= 2 ? 1 : 0)
                .blur(radius: step >= 2 ? 0 : 10)
            Text(model.hasTMDB
                 ? "Now try it with your own screenshots. You can also drop them on the Dock icon."
                 : "Add your TMDB key in Settings, under Services, and your library is ready to fill.")
                .font(.system(size: max(12.5, 17 * scale))).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 6 * scale)
                .opacity(step >= 2 ? 1 : 0)
            HStack(spacing: 12) {
                if model.hasTMDB {
                    Button("Add Screenshots") { finish(.addScreenshots) }
                        .buttonStyle(OnboardingButtonStyle(large: scale > 0.8))
                        .keyboardShortcut(.defaultAction)
                    Button("Open Library") { finish(.library) }
                        .buttonStyle(OnboardingButtonStyle(large: scale > 0.8, secondary: true))
                } else {
                    Button("Open Binge Library") { finish(.library) }
                        .buttonStyle(OnboardingButtonStyle(large: scale > 0.8))
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.top, 24 * scale)
            .opacity(step >= 3 ? 1 : 0)
            .offset(y: step >= 3 ? 0 : 10)
        }
        .task {
            if model.hasTMDB, let urls = try? await model.tmdb.trendingPosters(), urls.count >= 5 { posters = Array(urls.prefix(5)) }
        }
        .task {
            if reduceMotion { step = 3; return }
            for s in 1...3 {
                try? await Task.sleep(for: .milliseconds(s == 1 ? 420 : 300))
                withAnimation(.spring(response: 0.7, dampingFraction: 1)) { step = s }
            }
        }
    }
}

// MARK: The mark

/// The app icon's three cards, drawn live so they can fan open: raspberry left, coral right,
/// white in front with the play mark. Geometry follows scripts/make-icon-layers.swift.
private struct FanMark: View {
    var open: Bool
    var size: CGFloat = 1
    var celebrate = false

    private let raspberry = Color(red: 232 / 255, green: 52 / 255, blue: 74 / 255)
    private let coral = Color(red: 1, green: 122 / 255, blue: 89 / 255)
    private let play = Color(red: 240 / 255, green: 62 / 255, blue: 72 / 255)

    var body: some View {
        let w = 170 * size, h = 255 * size
        // The icon pivots its cards around a point well below them, so they fan like a hand of cards.
        let pivot = UnitPoint(x: 0.5, y: 1.6)
        ZStack {
            card(raspberry, w, h)
                .rotationEffect(.degrees(open ? -15 : 0), anchor: pivot)
            card(coral, w, h)
                .rotationEffect(.degrees(open ? 15 : 0), anchor: pivot)
            card(.white, w, h)
                .overlay {
                    Image(systemName: "play.fill")
                        .font(.system(size: 88 * size, weight: .black))
                        .foregroundStyle(play)
                        .offset(x: 6 * size)
                }
                .scaleEffect(celebrate ? 1.04 : 1)
        }
        .scaleEffect(open ? 1 : 0.82)
        .opacity(open ? 1 : 0)
        .blur(radius: open ? 0 : 14)
        .accessibilityHidden(true)
    }

    private func card(_ fill: Color, _ w: CGFloat, _ h: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 26 * size, style: .continuous)
            .fill(fill.gradient)
            .frame(width: w, height: h)
            .shadow(color: Color(red: 0.35, green: 0.05, blue: 0.1).opacity(0.22), radius: 20 * size, y: 10 * size)
    }
}

// MARK: Styles

/// A blur that pages pass through as they move in and out.
private struct Blur: ViewModifier {
    let r: CGFloat
    func body(content: Content) -> some View { content.blur(radius: r) }
}

private struct OnboardingButtonStyle: ButtonStyle {
    var large = false
    var secondary = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: large ? 17 : 15, weight: .semibold))
            .foregroundStyle(secondary ? Color.primary : scheme == .dark ? Color.black : .white)
            .padding(.horizontal, large ? 28 : 20)
            .frame(height: large ? 46 : 38)
            .background(Capsule().fill(secondary ? Color.primary.opacity(0.08) : scheme == .dark ? .white : Color(red: 0.12, green: 0.06, blue: 0.08)))
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 1), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

private struct TrailingIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) { configuration.title; configuration.icon.font(.system(size: 12, weight: .bold)) }
    }
}

private struct RotatingChevronLabel: LabelStyle {
    let open: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
                .font(.system(size: 11, weight: .bold))
                .rotationEffect(.degrees(open ? 90 : 0))
            configuration.title
        }
    }
}
