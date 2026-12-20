import SwiftUI

/// The first-run welcome: what the app does, connecting TMDB, and alerts, over a slowly
/// moving coral backdrop. Shown once, to people who don't have a TMDB key yet.
struct OnboardingView: View {
    enum Finish { case addScreenshots, library }

    let finish: (Finish) -> Void
    var startPage = 0

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0
    @State private var forward = true

    private let pages = 5

    var body: some View {
        ZStack {
            OnboardingBackdrop(reduceMotion: reduceMotion)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ZStack {
                    Group {
                        switch page {
                        case 0: WelcomePage(next: next)
                        case 1: HowItWorksPage()
                        case 2: ConnectPage(next: next)
                        case 3: AlertsPage()
                        default: DonePage(finish: finish)
                        }
                    }
                    .id(page)
                    .transition(pageTransition)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if page > 0 && page < pages - 1 {
                    footer
                        .transition(.opacity)
                }
            }
            .padding(.bottom, 36)
        }
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .onAppear { page = startPage }
    }

    private var pageTransition: AnyTransition {
        if reduceMotion { return .opacity }
        let inset: CGFloat = 70
        return .asymmetric(
            insertion: .offset(x: forward ? inset : -inset).combined(with: .opacity).combined(with: .modifier(active: Blur(r: 12), identity: Blur(r: 0))),
            removal: .offset(x: forward ? -inset : inset).combined(with: .opacity).combined(with: .modifier(active: Blur(r: 12), identity: Blur(r: 0))))
    }

    private func next() { go(to: page + 1) }

    private func go(to target: Int) {
        forward = target > page
        withAnimation(.spring(response: 0.55, dampingFraction: 1)) { page = max(0, min(pages - 1, target)) }
    }

    /// Back, the page dots, and Continue.
    private var footer: some View {
        HStack {
            Button("Back") { go(to: page - 1) }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 140, alignment: .leading)
                .keyboardShortcut(.leftArrow, modifiers: [])
            Spacer()
            HStack(spacing: 7) {
                ForEach(0..<pages, id: \.self) { i in
                    Capsule()
                        .fill(.white.opacity(i == page ? 0.95 : 0.25))
                        .frame(width: i == page ? 22 : 7, height: 7)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 1), value: page)
            .accessibilityElement()
            .accessibilityLabel("Step \(page + 1) of \(pages)")
            Spacer()
            Group {
                if page == 2 && !model.hasTMDB {
                    Button("Set Up Later") { next() }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white.opacity(0.7))
                } else {
                    Button("Continue") { next() }
                        .buttonStyle(OnboardingButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
            }
            .frame(width: 140, alignment: .trailing)
        }
        .font(.body.weight(.medium))
        .frame(height: 44)
        .frame(maxWidth: 620)
        .padding(.horizontal, 40)
    }
}

// MARK: Pages

private struct WelcomePage: View {
    let next: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0

    var body: some View {
        VStack(spacing: 0) {
            FanMark(open: step >= 1, size: 1)
                .frame(height: 300)
                .padding(.bottom, 26)
            Text("Binge Library")
                .font(.system(size: 64, weight: .bold)).tracking(-2)
                .opacity(step >= 2 ? 1 : 0)
                .blur(radius: step >= 2 ? 0 : 12)
                .offset(y: step >= 2 ? 0 : 14)
            Text("Every show you screenshot. In one watchlist.")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .padding(.top, 10)
                .opacity(step >= 3 ? 1 : 0)
                .blur(radius: step >= 3 ? 0 : 8)
            Button("Get Started", action: next)
                .buttonStyle(OnboardingButtonStyle(large: true))
                .keyboardShortcut(.defaultAction)
                .padding(.top, 44)
                .opacity(step >= 4 ? 1 : 0)
                .scaleEffect(step >= 4 ? 1 : 0.92)
        }
        .padding(.bottom, 40)
        .task {
            if reduceMotion { step = 4; return }
            for s in 1...4 {
                try? await Task.sleep(for: .milliseconds(s == 1 ? 250 : 450))
                withAnimation(.spring(response: s == 1 ? 0.9 : 0.7, dampingFraction: s == 1 ? 0.72 : 1)) { step = s }
            }
        }
    }
}

private struct HowItWorksPage: View {
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let items: [(symbol: String, tint: Color, title: String, text: String)] = [
        ("photo.on.rectangle.angled", Color(red: 1, green: 0.48, blue: 0.35), "Drop in your screenshots",
         "From Netflix, Prime Video or Apple TV. Every title is found, even whole rows of posters."),
        ("play.tv.fill", Color(red: 0.36, green: 0.62, blue: 1), "See where everything streams",
         "Across eight services, and open the exact show, not a search page."),
        ("checklist", Color(red: 0.3, green: 0.8, blue: 0.55), "Track every episode",
         "Pick up right where you left off, season after season."),
        ("bell.badge.fill", Color(red: 1, green: 0.75, blue: 0.25), "Hear what’s new",
         "New seasons, premieres, and shows that become free on a service you pay for."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your watchlist,\nbuilt from screenshots.")
                .font(.system(size: 44, weight: .bold)).tracking(-1.2)
                .lineSpacing(2)
                .padding(.bottom, 40)
            VStack(alignment: .leading, spacing: 28) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    HStack(alignment: .top, spacing: 20) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(item.tint)
                            .symbolEffect(.bounce, value: shown)
                            .frame(width: 54, height: 54)
                            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(item.tint.opacity(0.16)))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title).font(.system(size: 19, weight: .semibold))
                            Text(item.text).font(.system(size: 15)).foregroundStyle(.white.opacity(0.65))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : 16)
                    .animation(.spring(response: 0.6, dampingFraction: 1).delay(0.15 + Double(i) * 0.09), value: shown)
                }
            }
        }
        .frame(maxWidth: 560, alignment: .leading)
        .onAppear { shown = true }
    }
}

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
                .foregroundStyle(model.hasTMDB ? Color(red: 0.3, green: 0.85, blue: 0.55) : Color.brand)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 64, height: 64)
                .background(Circle().fill(.white.opacity(0.08)))
                .padding(.bottom, 22)
            Text(model.hasTMDB ? "You’re connected." : "Connect The Movie Database.")
                .font(.system(size: 40, weight: .bold)).tracking(-1)
                .contentTransition(.opacity)
            Text("Binge Library uses TMDB for posters, episodes and where everything streams. A key is free, and takes about a minute to get.")
                .font(.system(size: 17)).foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)

            if model.hasTMDB {
                Label("Your key is saved in your Mac’s Keychain.", systemImage: "lock.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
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
                    step(2, "Copy your API Key and paste it here.") {
                        HStack(spacing: 10) {
                            SecureField("", text: $key, prompt: Text("API key or read access token").foregroundStyle(.white.opacity(0.35)))
                                .textFieldStyle(.plain)
                                .font(.system(size: 16, design: .monospaced))
                                .focused($focused)
                                .onSubmit(connect)
                                .padding(.horizontal, 16)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.08)))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(state == .bad ? Color.red.opacity(0.8) : .white.opacity(focused ? 0.35 : 0.12), lineWidth: 1))
                                .onChange(of: key) { if state != .checking { state = .idle } }
                            Button(action: connect) {
                                if state == .checking { ProgressView().controlSize(.small).tint(.black) } else { Text("Connect") }
                            }
                            .buttonStyle(OnboardingButtonStyle())
                            .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty || state == .checking)
                        }
                    }
                    if state == .bad || state == .offline {
                        Text(state == .bad ? "TMDB didn’t accept that key. Check you copied the whole API Key."
                                           : "Couldn’t reach TMDB. Check your internet connection and try again.")
                            .font(.callout).foregroundStyle(Color(red: 1, green: 0.55, blue: 0.5))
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
                .foregroundStyle(.white.opacity(0.6))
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
        .onDisappear(perform: saveExtras)
    }

    private func step<Content: View>(_ n: Int, _ text: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text("\(n)")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .frame(width: 28, height: 28)
                .background(Circle().fill(.white.opacity(0.12)))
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
                SecureField("", text: text, prompt: Text(saved ? "Saved" : "API key").foregroundStyle(.white.opacity(0.35)))
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, design: .monospaced))
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.08)))
                Link("Get a key", destination: URL(string: link)!)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.brand)
            }
            Text(note).font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.5)).padding(.leading, 70)
        }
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

private struct AlertsPage: View {
    @State private var alerts = AlertCenter.shared.enabled
    @State private var login = AlertCenter.shared.openAtLogin
    @State private var ring = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 30, weight: .semibold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.brand, .white)
                .symbolEffect(.wiggle, value: ring)
                .frame(width: 64, height: 64)
                .background(Circle().fill(.white.opacity(0.08)))
                .padding(.bottom, 22)
            Text("Never miss a new season.")
                .font(.system(size: 40, weight: .bold)).tracking(-1)
            Text("Once a day, Binge Library checks your list and lets you know what changed. Every alert is also kept on the Updates page.")
                .font(.system(size: 17)).foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)

            VStack(spacing: 0) {
                toggleRow("Turn on alerts", "When a show returns, a season premieres, or a title becomes free on a service you pay for.",
                          symbol: "bell.fill", isOn: $alerts)
                Divider().overlay(.white.opacity(0.1)).padding(.leading, 58)
                toggleRow("Check in the background", "Opens Binge Library quietly when you log in, so the daily check still runs.",
                          symbol: "clock.arrow.circlepath", isOn: $login)
                    .disabled(!alerts)
                    .opacity(alerts ? 1 : 0.45)
            }
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.08)))
            .padding(.top, 32)
        }
        .frame(maxWidth: 560, alignment: .leading)
        .onChange(of: alerts) { _, on in
            AlertCenter.shared.enabled = on
            if on { ring.toggle() } else if login { login = false }
        }
        .onChange(of: login) { _, on in AlertCenter.shared.openAtLogin = on }
        .task { try? await Task.sleep(for: .milliseconds(450)); ring.toggle() }
    }

    private func toggleRow(_ title: String, _ text: String, symbol: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.brand)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 16, weight: .semibold))
                Text(text).font(.system(size: 13.5)).foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Color.brand)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
    }
}

private struct DonePage: View {
    let finish: (OnboardingView.Finish) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                // A soft bloom behind the mark as it lands.
                Circle()
                    .fill(RadialGradient(colors: [Color.brand.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: 190))
                    .frame(width: 380, height: 380)
                    .scaleEffect(step >= 1 ? 1 : 0.4)
                    .opacity(step >= 1 ? 1 : 0)
                FanMark(open: true, size: 0.72, celebrate: step >= 1)
            }
            .frame(height: 260)
            .padding(.bottom, 20)
            Text(model.hasTMDB ? "You’re all set." : "Almost there.")
                .font(.system(size: 52, weight: .bold)).tracking(-1.6)
                .opacity(step >= 2 ? 1 : 0)
                .blur(radius: step >= 2 ? 0 : 10)
            Text(model.hasTMDB
                 ? "Drop in a few screenshots, or drag them onto the Dock icon, and your library builds itself."
                 : "Add your TMDB key in Settings ▸ Services whenever you’re ready, and your library will fill in.")
                .font(.system(size: 18)).foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
                .padding(.top, 12)
                .opacity(step >= 2 ? 1 : 0)
            HStack(spacing: 14) {
                if model.hasTMDB {
                    Button("Add Screenshots") { finish(.addScreenshots) }
                        .buttonStyle(OnboardingButtonStyle(large: true))
                        .keyboardShortcut(.defaultAction)
                    Button("Open Library") { finish(.library) }
                        .buttonStyle(OnboardingButtonStyle(large: true, secondary: true))
                } else {
                    Button("Open Binge Library") { finish(.library) }
                        .buttonStyle(OnboardingButtonStyle(large: true))
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(.top, 40)
            .opacity(step >= 3 ? 1 : 0)
            .offset(y: step >= 3 ? 0 : 10)
        }
        .padding(.bottom, 40)
        .task {
            if reduceMotion { step = 3; return }
            for s in 1...3 {
                try? await Task.sleep(for: .milliseconds(s == 1 ? 150 : 320))
                withAnimation(.spring(response: 0.7, dampingFraction: s == 1 ? 0.75 : 1)) { step = s }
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
            .shadow(color: .black.opacity(0.35), radius: 24 * size, y: 14 * size)
    }
}

// MARK: Backdrop

/// A dark mesh of the icon's raspberry and coral, drifting slowly.
private struct OnboardingBackdrop: View {
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            let d = { (speed: Double, phase: Double, amount: Double) -> Float in Float(sin(t * speed + phase) * amount) }
            MeshGradient(width: 3, height: 3, points: [
                [0, 0], [0.5 + d(0.11, 0, 0.12), 0], [1, 0],
                [0, 0.5 + d(0.09, 1, 0.12)], [0.5 + d(0.13, 2, 0.16), 0.5 + d(0.1, 3, 0.14)], [1, 0.5 + d(0.08, 4, 0.12)],
                [0, 1], [0.5 + d(0.1, 5, 0.14), 1], [1, 1],
            ], colors: [
                Color(red: 0.05, green: 0.03, blue: 0.05), Color(red: 0.22, green: 0.04, blue: 0.1), Color(red: 0.06, green: 0.03, blue: 0.06),
                Color(red: 0.3, green: 0.06, blue: 0.1), Color(red: 0.55, green: 0.17, blue: 0.14), Color(red: 0.2, green: 0.05, blue: 0.12),
                Color(red: 0.04, green: 0.02, blue: 0.04), Color(red: 0.16, green: 0.04, blue: 0.08), Color(red: 0.03, green: 0.02, blue: 0.03),
            ])
        }
        // A vignette keeps the edges quiet and the center luminous.
        .overlay(RadialGradient(colors: [.clear, .black.opacity(0.55)], center: .center, startRadius: 200, endRadius: 900))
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

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: large ? 17 : 15, weight: .semibold))
            .foregroundStyle(secondary ? Color.white : Color.black)
            .padding(.horizontal, large ? 30 : 20)
            .frame(height: large ? 50 : 40)
            .background(Capsule().fill(secondary ? AnyShapeStyle(.white.opacity(0.12)) : AnyShapeStyle(.white)))
            .overlay(Capsule().strokeBorder(.white.opacity(secondary ? 0.15 : 0)))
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
