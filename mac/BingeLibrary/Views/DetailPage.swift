import SwiftUI
import SwiftData

/// Everything the detail page shows, from either a library title or a search preview.
struct ShowInfo {
    var tmdbID: Int
    var type: String
    var name: String
    var year: Int?
    var runtime: Int?
    var seasons: Int?
    var rating: Double?
    var genres: [String]
    var tagline: String
    var overview: String
    var poster: String?
    var backdrop: String?
    var providers: WatchProviders
    var region: String
    var trailerKey: String?
    /// Series: the next episode to air (date, season, episode).
    var nextAir: (date: Date, season: Int, episode: Int)? = nil
    var isTV: Bool { type == "tv" }

    /// "Season 3 starts Friday", "New episode tomorrow"… for upcoming episodes in the next 90 days.
    var upcoming: String? {
        guard let n = nextAir else { return nil }
        let days = AlertCenter.daysUntil(n.date)
        guard (0...90).contains(days) else { return nil }
        let when = AlertCenter.dayText(n.date)
        if n.episode == 1 && n.season == 1 { return days == 0 ? "Premieres today" : "Premieres \(when)" }
        if n.episode == 1 { return days == 0 ? "Season \(n.season) is out today" : "Season \(n.season) starts \(when)" }
        return "New episode \(when)"
    }

    var meta: String {
        var parts = [isTV ? "Series" : "Movie"]
        if let year { parts.append(String(year)) }
        if let runtime { parts.append("\(runtime / 60) hr \(runtime % 60) min") }
        if let seasons { parts.append("\(seasons) season\(seasons == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }

    var streamingPlatforms: [Platform] { providers.stream.compactMap { Platform.exact($0.name) } }
}

extension Title {
    var info: ShowInfo {
        ShowInfo(tmdbID: tmdbID, type: mediaType, name: name, year: year, runtime: runtime, seasons: seasons,
                 rating: rating, genres: genres, tagline: tagline, overview: overview, poster: posterURL,
                 backdrop: backdropURL, providers: providers, region: region, trailerKey: trailerKey,
                 nextAir: nextAirDate.flatMap { d in nextSeason.flatMap { s in nextEpisodeNumber.map { (d, s, $0) } } })
    }
}

extension TMDBDetails {
    var info: ShowInfo {
        ShowInfo(tmdbID: tmdbID, type: mediaType, name: title, year: year, runtime: runtime, seasons: seasons,
                 rating: rating, genres: genres, tagline: tagline, overview: overview, poster: posterURL,
                 backdrop: backdropURL, providers: providers, region: region, trailerKey: trailerKey,
                 nextAir: nextEpisode.map { ($0.airDate, $0.season, $0.episode) })
    }
}

/// Netflix-style full page for one movie or show. Zooms out of the poster you clicked; Back zooms into it again.
struct DetailPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    let item: DetailItem
    let titles: [Title]

    @State private var details: TMDBDetails?
    @State private var error: String?
    @State private var busy = false
    @State private var confirmRemove = false
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrolledAway = false
    @State private var extras = TMDBExtras()
    @State private var scores: [OMDbClient.Score] = []
    @State private var tint: Color?
    @State private var newListName = ""
    @State private var askingNewList = false
    @State private var pageWidth: CGFloat = 1000

    private var libraryTitle: Title? {
        switch item {
        case .title(let id): titles.first { $0.persistentModelID == id }
        case .preview(let r): titles.first { $0.tmdbID == r.tmdbID && $0.mediaType == r.mediaType }
        }
    }

    private var info: ShowInfo? { libraryTitle?.info ?? details?.info }

    var body: some View {
        ZStack {
            // The page takes the artwork's color (a neutral dark until it's known), and only darkens
            // well below the backdrop, so the backdrop's fade meets the same color without a seam.
            (tint ?? Color(white: 0.11))
                .overlay(LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: .black.opacity(0.45), location: 1)],
                                        startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea()
            if let info {
                page(info)
            } else if let error {
                ContentUnavailableView("Couldn’t Load", systemImage: "exclamationmark.triangle", description: Text(error))
            } else {
                ProgressView()
            }
        }
        // Title pages are always dark, like a cinema: artwork and color read best there.
        .environment(\.colorScheme, .dark)
        .task(id: info.map { "\($0.type):\($0.tmdbID)" }) { await loadExtras() }
        .alert("New List", isPresented: $askingNewList) {
            TextField("Name", text: $newListName)
            Button("Create") {
                let list = ListsStore.shared.create(newListName)
                libraryTitle?.toggleList(list.id)
                newListName = ""
            }
            Button("Cancel", role: .cancel) { newListName = "" }
        } message: {
            Text("Add “\(info?.name ?? "")” to a new list.")
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { model.closeDetail() } label: { Label("Back", systemImage: "chevron.left") }
                    .help("Back to library (⌘[ or Esc)")
            }
        }
        .background {
            // Esc goes back too.
            Button("") { model.closeDetail() }.keyboardShortcut(.cancelAction).hidden()
        }
        // Apple TV links open in the TV app rather than the default browser.
        .environment(\.openURL, OpenURLAction { url in
            LinkResolver.openInBestApp(url)
            return .handled
        })
        .task(id: libraryTitle?.persistentModelID) {
            // Titles added before trailers existed: look the trailer up once.
            guard let t = libraryTitle, !t.trailerChecked else { return }
            if let key = try? await model.tmdb.trailerKey(type: t.mediaType, id: t.tmdbID) { t.trailerKey = key }
            t.trailerChecked = true
        }
        .task(id: previewID) {
            guard libraryTitle == nil, case .preview(let r) = item else { return }
            do { details = try await model.tmdb.details(type: r.mediaType, id: r.tmdbID) }
            catch { self.error = error.localizedDescription }
        }
        .onAppear {
            // With Reduce Motion, content is simply there: no swing, no slide.
            if reduceMotion { appeared = true } else {
                withAnimation(AppModel.reveal(0.6).delay(0.12)) { appeared = true }
            }
        }
        .confirmationDialog("Remove “\(libraryTitle?.name ?? "")” from your library?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) {
                guard let t = libraryTitle else { return }
                model.closeDetail()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { context.delete(t) }
            }
        }
    }

    private var previewID: String? {
        if case .preview(let r) = item { return r.id }
        return nil
    }

    // MARK: Page

    private func loadExtras() async {
        guard let info else { return }
        async let colorTask = ArtworkTint.color(for: info.poster?.tmdbSize("w185") ?? info.poster)
        if let e = try? await model.tmdb.extras(type: info.type, id: info.tmdbID) {
            withAnimation(AppModel.ui) { extras = e }
            if let imdb = e.imdbID, let omdb = model.omdb {
                let found = await omdb.scores(imdbID: imdb)
                withAnimation(AppModel.ui) { scores = found }
            }
        }
        if let c = await colorTask { withAnimation(.easeInOut(duration: 0.6)) { tint = c } }
    }

    /// Wide windows get a header anchored bottom-left over the backdrop and a
    /// side panel; narrower ones keep the centered, poster-first layout.
    private var wide: Bool { pageWidth >= 1100 }

    private func page(_ info: ShowInfo) -> some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(spacing: 0) {
                if wide { wideHeader(info) } else { narrowHeader(info) }

                Group {
                    if wide, let t = libraryTitle {
                        HStack(alignment: .top, spacing: 48) {
                            mainColumn(info).frame(maxWidth: .infinity, alignment: .leading)
                            LibraryPanel(title: t, seasonLengths: extras.seasonLengths) { askingNewList = true }
                                .frame(width: 340)
                        }
                    } else {
                        mainColumn(info).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 40)
                .padding(.top, wide ? 28 : 36)
                .id("facts")
                .offset(y: appeared ? 0 : 28)
                .opacity(appeared ? 1 : 0)

                if info.isTV, let count = info.seasons, count > 0 {
                    EpisodesRow(showID: info.tmdbID, seasonCount: count, tint: tint ?? Color(white: 0.25),
                                videoKeys: extras.videos.map(\.key), title: libraryTitle,
                                seasonLengths: extras.seasonLengths)
                        .padding(.top, 44)
                        .opacity(appeared ? 1 : 0)
                }
                if !extras.videos.isEmpty {
                    ShelfRow(title: "Trailers & Clips") {
                        ForEach(extras.videos) { v in
                            TrailerCard(video: v) {
                                model.theater = TheaterItem(key: v.key, title: v.name, start: 0)
                                model.openTrailerWindow?()
                            }
                        }
                    }
                    .padding(.top, 44)
                    .transition(.opacity)
                }
                if !extras.cast.isEmpty {
                    ShelfRow(title: "Cast") {
                        ForEach(extras.cast) { CastCard(person: $0) }
                    }
                    .padding(.top, 36)
                    .transition(.opacity)
                }
                if !extras.similar.isEmpty {
                    ShelfRow(title: "More Like This") {
                        ForEach(extras.similar) { r in
                            SimilarCard(result: r) { openSimilar(r) }
                        }
                    }
                    .padding(.top, 36)
                    .transition(.opacity)
                }

                // Room for the floating rating bar.
                Color.clear.frame(height: libraryTitle == nil ? 48 : 110).id("bottom")
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
        // While the page scrolls, cards sliding under a still pointer don't
        // switch their hover state on and off (as in the library and Updates).
        .onScrollPhaseChange { _, phase in
            if !ScrollActivity.noHover, ScrollActivity.shared.isScrolling != phase.isScrolling { ScrollActivity.shared.isScrolling = phase.isScrolling }
        }
        #if DEBUG
        // -BLDetailScroll YES: scroll to the facts and rows, for checking without a mouse.
        .task {
            guard UserDefaults.standard.string(forKey: "BLDetailScroll") != nil else { return }
            try? await Task.sleep(for: .seconds(5))
            let bottom = UserDefaults.standard.string(forKey: "BLDetailScroll") == "bottom"
            withAnimation { proxy.scrollTo(bottom ? "bottom" : "facts", anchor: bottom ? .bottom : .top) }
        }
        #endif
        .scrollEdgeEffectStyleCompat()
        .ignoresSafeArea(.container, edges: .top)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 360 } action: { _, away in scrolledAway = away }
        .overlay(alignment: .bottom) {
            if let t = libraryTitle {
                RatingBar(title: t)
                    .padding(.bottom, 20)
                    .opacity(appeared ? 1 : 0)
            }
        }
        }
    }

    /// Poster, title and actions centered under the backdrop (narrow windows).
    @ViewBuilder
    private func narrowHeader(_ info: ShowInfo) -> some View {
        Hero(backdrop: info.backdrop, trailerKey: info.trailerKey, title: info.name, scrolledAway: scrolledAway,
             fade: tint ?? Color(white: 0.11))

        VStack(spacing: 8) {
            PosterImage(url: info.poster?.tmdbSize("w500"), title: info.name, cornerRadius: 14, maxPixel: 900)
                .frame(width: 190)
                .shadow(color: .black.opacity(0.5), radius: 28, y: 14)
                .scaleEffect(appeared ? 1 : 0.92)
                .padding(.bottom, 10)
            Text(info.name)
                .font(.system(size: 38, weight: .bold))
                .tracking(-0.6)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
            metaLine(info)
            statusLine
            upcomingLabel(info)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 40)
        .padding(.top, -200)
        .offset(y: appeared ? 0 : 16)
        .opacity(appeared ? 1 : 0)

        actions(info, leading: false)
            .task(id: "\(info.type):\(info.tmdbID)") { await LinkResolver.shared.load(type: info.type, id: info.tmdbID, name: info.name) }
            .padding(.top, 22)
            .padding(.horizontal, 40)
            .offset(y: appeared ? 0 : 20)
            .opacity(appeared ? 1 : 0)

        if let t = libraryTitle, t.isTV {
            VStack(spacing: 14) {
                SeasonProgress(title: t)
                EpisodeProgress(title: t, seasonLengths: extras.seasonLengths)
            }
            .padding(.top, 22)
            .padding(.horizontal, 40)
            .opacity(appeared ? 1 : 0)
        }
    }

    /// A taller backdrop with the poster, title and actions in its lower left,
    /// on the same edge as everything below (wide windows).
    private func wideHeader(_ info: ShowInfo) -> some View {
        Hero(backdrop: info.backdrop, trailerKey: info.trailerKey, title: info.name, scrolledAway: scrolledAway,
             fade: tint ?? Color(white: 0.11), height: 560, sideFade: true)
            .overlay(alignment: .bottomLeading) {
                HStack(alignment: .bottom, spacing: 30) {
                    PosterImage(url: info.poster?.tmdbSize("w500"), title: info.name, cornerRadius: 14, maxPixel: 900)
                        .frame(width: 176)
                        .shadow(color: .black.opacity(0.5), radius: 28, y: 14)
                        .scaleEffect(appeared ? 1 : 0.94, anchor: .bottomLeading)
                    VStack(alignment: .leading, spacing: 8) {
                        upcomingLabel(info)
                        Text(info.name)
                            .font(.system(size: 44, weight: .bold))
                            .tracking(-0.8)
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                        metaLine(info)
                        statusLine
                        actions(info, leading: true)
                            .task(id: "\(info.type):\(info.tmdbID)") { await LinkResolver.shared.load(type: info.type, id: info.tmdbID, name: info.name) }
                            .padding(.top, 14)
                    }
                    .frame(maxWidth: 760, alignment: .leading)
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 4)
                .offset(y: appeared ? 0 : 16)
                .opacity(appeared ? 1 : 0)
            }
    }

    private func metaLine(_ info: ShowInfo) -> some View {
        HStack(spacing: 10) {
            Text(info.meta)
            if let r = info.rating {
                Label(r.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                    .foregroundStyle(.yellow)
                    .labelStyle(.titleAndIcon)
            }
        }
        .font(.title3)
        .foregroundStyle(.secondary)
    }

    /// "Watched on …" or "Up next: S2 E1". On wide windows the side panel says this instead.
    @ViewBuilder
    private var statusLine: some View {
        if !wide {
            if let t = libraryTitle, t.status == .watched, let when = t.watchedAt {
                Text("Watched on \(when.formatted(date: .long, time: .omitted))")
                    .font(.callout).foregroundStyle(.secondary)
            } else if let t = libraryTitle, let label = t.nextEpisodeLabel {
                Text("Up next: \(label)").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func upcomingLabel(_ info: ShowInfo) -> some View {
        if let upcoming = info.upcoming {
            Label(upcoming, systemImage: "calendar.badge.clock")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.tint)
                .padding(.top, 2)
        }
    }

    /// Facts, summary and Where to Watch.
    private func mainColumn(_ info: ShowInfo) -> some View {
        VStack(alignment: .leading, spacing: 36) {
            TimelineView(.everyMinute) { context in
                FactsStrip(facts: facts(info, now: context.date))
            }
            // The summary keeps a readable line length.
            about(info).frame(maxWidth: 680, alignment: .leading)
            WhereToWatch(info: info, title: libraryTitle)
        }
    }

    /// Opens a More Like This title: its library page if you have it, else a preview.
    private func openSimilar(_ r: TMDBResult) {
        if let t = titles.first(where: { $0.tmdbID == r.tmdbID && $0.mediaType == r.mediaType }) {
            model.openDetail(.title(t.persistentModelID))
        } else {
            model.openDetail(.preview(r))
        }
    }

    /// The facts strip: critic scores (with an OMDb key), runtime and when it would end, credits
    /// scenes, genre, certificate, seasons, money and origin. Only what's known is shown.
    private func facts(_ info: ShowInfo, now: Date) -> [Fact] {
        var out: [Fact] = []
        for s in scores {
            switch s.source {
            case "IMDb": out.append(Fact(label: "IMDb", symbol: "film", value: s.value, suffix: s.scale))
            case "Rotten Tomatoes": out.append(Fact(label: "Critics", symbol: "popcorn", value: s.value, help: "Rotten Tomatoes"))
            case "Metacritic": out.append(Fact(label: "Metacritic", symbol: "m.square", value: s.value, suffix: s.scale))
            default: break
            }
        }
        if scores.isEmpty, let r = info.rating {
            out.append(Fact(label: "TMDB", symbol: "star", value: r.formatted(.number.precision(.fractionLength(1))), suffix: "/10"))
        }
        let episodeMinutes = libraryTitle?.episodeRuntime ?? details?.episodeRuntime
        if let m = info.runtime {
            out.append(Fact(label: "Runtime", symbol: "clock", value: "\(m / 60)h \(m % 60)m"))
            out.append(Fact(label: "Ends At", symbol: "moon.stars",
                            value: now.addingTimeInterval(TimeInterval(m * 60)).formatted(.dateTime.hour().minute()),
                            help: "If you start it now"))
        } else if info.isTV, let m = episodeMinutes, m > 0 {
            out.append(Fact(label: "Episode", symbol: "clock", value: "\(m)m"))
            out.append(Fact(label: "Ends At", symbol: "moon.stars",
                            value: now.addingTimeInterval(TimeInterval(m * 60)).formatted(.dateTime.hour().minute()),
                            help: "If you start an episode now"))
        }
        if let scene = extras.creditsScene {
            out.append(Fact(label: "Credits Scene", symbol: "text.append", value: scene, help: "A scene during or after the credits"))
        }
        if let g = info.genres.first { out.append(Fact(label: "Genre", symbol: "theatermasks", value: g)) }
        if let c = extras.certificate { out.append(Fact(label: "Rated", symbol: "checkmark.shield", value: c)) }
        if let n = info.seasons { out.append(Fact(label: "Seasons", symbol: "rectangle.stack", value: "\(n)")) }
        if let b = extras.budget { out.append(Fact(label: "Budget", symbol: "dollarsign.circle", value: b.compactDollars)) }
        if let r = extras.revenue { out.append(Fact(label: "Box Office", symbol: "chart.line.uptrend.xyaxis", value: r.compactDollars)) }
        if let o = extras.origin { out.append(Fact(label: "Origin", symbol: "globe", value: o)) }
        return out
    }

    @ViewBuilder
    private func actions(_ info: ShowInfo, leading: Bool) -> some View {
        let platforms: [Platform] = {
            var out = libraryTitle?.watchPlatforms ?? []
            for p in info.streamingPlatforms where !out.contains(p) { out.append(p) }
            return out
        }()

        // The exact page on each service when we've found it, else that service's search.
        let resolver = LinkResolver.shared
        let link: (Platform) -> URL? = { p in
            resolver.url(for: p.rawValue, type: info.type, id: info.tmdbID) ?? p.link(for: info.name)
        }

        HStack(spacing: 12) {
            if let first = platforms.first, let url = link(first) {
                Link(destination: url) {
                    HStack(spacing: 8) {
                        PlatformLogo(platform: first, size: 20)
                        Text("Open in \(first.rawValue)")
                    }
                    .font(.headline)
                    .padding(.horizontal, 2)
                }
                .buttonStyle(.borderedProminent)
                .tint(first.tint)
                .controlSize(.extraLarge)
                .help("Opens “\(info.name)” in \(first.rawValue)")
            }

            if let t = libraryTitle {
                BigStatusButton(label: t.status == .watching ? "Watching" : "Up Next",
                                symbol: t.status == .watching ? "play.circle" : "list.bullet",
                                selected: t.status != .watched) {
                    withAnimation(AppModel.motion) { if t.status == .watched { t.status = .want } }
                }
                .help(t.status == .watching ? "You're watching this" : "On your Up Next list")
                BigStatusButton(label: "Watched", symbol: "checkmark", selected: t.status == .watched) {
                    withAnimation(AppModel.motion) { t.status = t.status == .watched ? .want : .watched }
                }
                .help(t.status == .watched ? "Click to move it back to Up Next" : "Mark as watched")
            } else {
                BigStatusButton(label: busy ? "Adding…" : "Up Next", symbol: "plus", selected: false) { addPreview(.want) }
                    .disabled(busy)
                    .help("Add to your Up Next list")
                BigStatusButton(label: "Watched", symbol: "checkmark", selected: false) { addPreview(.watched) }
                    .disabled(busy)
                    .help("Add to your library as watched")
            }

            Menu {
                if let t = libraryTitle {
                    Button {
                        withAnimation(AppModel.motion) { t.status = t.status == .watching ? .want : .watching }
                    } label: {
                        Label(t.status == .watching ? "Stop Watching" : "Mark as Watching", systemImage: "play.circle")
                    }
                    Menu("Add to List") {
                        ForEach(ListsStore.shared.lists) { list in
                            Toggle(isOn: Binding(get: { t.isInList(list.id) }, set: { _ in t.toggleList(list.id) })) {
                                Text(list.name)
                            }
                        }
                        if !ListsStore.shared.lists.isEmpty { Divider() }
                        Button("New List…") { askingNewList = true }
                    }
                    Menu("Spotted On") {
                        Button("None") { t.platform = nil }
                        ForEach(Platform.allCases) { p in
                            Toggle(isOn: Binding(get: { t.platform == p }, set: { if $0 { t.platform = p } })) {
                                PlatformMenuLabel(platform: p)
                            }
                        }
                    }
                    Button("Refresh Streaming Info") {
                        Task { busy = true; defer { busy = false }; try? await model.refresh(t) }
                    }
                    Divider()
                }
                ForEach(platforms.dropFirst()) { p in
                    if let url = link(p) { Link("Open in \(p.rawValue)", destination: url) }
                }
                if let link = info.providers.link, let url = URL(string: link) {
                    Link("Open in JustWatch", destination: url)
                }
                Link("View on TMDB", destination: URL(string: "https://www.themoviedb.org/\(info.type)/\(info.tmdbID)")!)
                if let imdb = extras.imdbID, let url = URL(string: "https://www.imdb.com/title/\(imdb)/") {
                    Link("View on IMDb", destination: url)
                }
                if libraryTitle != nil {
                    Divider()
                    Button("Remove from Library…", role: .destructive) { confirmRemove = true }
                }
            } label: {
                Image(systemName: "ellipsis")
            }
            .accessibilityLabel("More")
            .menuIndicator(.hidden)
            .controlSize(.extraLarge)
            .fixedSize()
            .help("More")
        }
        .frame(maxWidth: .infinity, alignment: leading ? .leading : .center)
    }

    /// Adds a search result to the library, as Up Next or already watched.
    private func addPreview(_ status: WatchStatus) {
        guard case .preview(let r) = item else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let t = try await model.add(r, spottedOn: nil, source: "search", context: context).title
                if status != .want { t.status = status }
                withAnimation(AppModel.ui) { model.detail = .title(t.persistentModelID) }
            } catch { self.error = error.localizedDescription }
        }
    }

    private func about(_ info: ShowInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !info.tagline.isEmpty {
                Text(info.tagline).font(.title2.weight(.semibold)).tracking(-0.3)
            }
            Text(info.overview.isEmpty ? "No summary available." : info.overview)
                .font(.title3)
                .foregroundStyle(.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if let t = libraryTitle, !wide {
                Text("Added \(t.addedAt.formatted(date: .abbreviated, time: .omitted)) from \(t.source == "screenshot" ? "a screenshot" : t.source == "recommendation" ? "For You" : "search")\(t.platform.map { " · Spotted on \($0.rawValue)" } ?? "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
            }
        }
    }
}

/// Large backdrop that turns into the trailer after a moment, like Netflix.
/// The backdrop has parallax on scroll and stretches when you pull down.
private struct Hero: View {
    @Environment(AppModel.self) private var model
    let backdrop: String?
    let trailerKey: String?
    let title: String
    /// True once the page has scrolled the hero out of view, so the trailer pauses.
    let scrolledAway: Bool
    /// The page's color, which the bottom of the backdrop fades into.
    var fade: Color = Color(nsColor: .windowBackgroundColor)
    var height: CGFloat = 440
    /// Darkens the left side too, for a header laid over the backdrop's lower left.
    var sideFade = false

    @AppStorage("autoplayTrailers") private var autoplay = true
    @AppStorage("trailerMuted") private var muted = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = false
    @State private var playing = false
    @State private var ended = false
    @State private var failed = false
    @State private var restart = 0
    @State private var userPaused = false
    @State private var controller = TrailerController()

    private var isPaused: Bool { userPaused || scrolledAway || model.theater != nil }

    var body: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            RemoteImage(backdrop, maxPixel: 2000)
                .visualEffect { [reduceMotion] content, proxy in
                    let minY = proxy.frame(in: .scrollView(axis: .vertical)).minY
                    return content
                        // Stretch on pull-down and parallax on scroll — both off with Reduce Motion.
                        .scaleEffect(minY > 0 && !reduceMotion ? 1 + minY / height : 1, anchor: .bottom)
                        .offset(y: reduceMotion ? 0 : (minY > 0 ? 0 : -minY * 0.4))
                }
            // The page sets model.detail to nil as it closes; drop the web view first so it never
            // gets caught in the zoom-out animation.
            if started, let trailerKey, !failed, model.detail != nil {
                TrailerPlayer(key: trailerKey, muted: muted || model.theater != nil, paused: isPaused, restartToken: restart,
                              controller: controller) { event in
                    withAnimation(.easeInOut(duration: 0.8)) {
                        switch event {
                        case .playing: playing = true; ended = false
                        case .paused: break
                        case .ended: playing = false; ended = true
                        case .failed: playing = false; failed = true
                        }
                    }
                }
                .opacity(playing || userPaused ? 1 : 0)
                .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            // Click the trailer to pause or resume it.
            guard started, playing || userPaused else { return }
            withAnimation(AppModel.ui) { userPaused.toggle() }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipped()
        .overlay(alignment: .bottom) {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: fade.opacity(0.85), location: 0.55),
                                   .init(color: fade, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: height * 0.75)
                .allowsHitTesting(false)
        }
        .overlay {
            if sideFade {
                LinearGradient(stops: [.init(color: fade.opacity(0.75), location: 0), .init(color: .clear, location: 0.6)],
                               startPoint: .leading, endPoint: .trailing)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottomTrailing) { controls.padding(.trailing, 40).padding(.bottom, 165) }
        .task(id: trailerKey) {
            // Reduce Motion also means no autoplaying video; the Play Trailer button is there instead.
            guard autoplay, !reduceMotion, trailerKey != nil else { return }
            // Let the zoom-in finish first, then start the trailer.
            try? await Task.sleep(for: .seconds(1.4))
            started = true
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "BLTestFullScreen") {
                try? await Task.sleep(for: .seconds(6))
                openFullScreen()
            }
            #endif
        }
    }

    @ViewBuilder
    private var controls: some View {
        if trailerKey != nil && !failed {
            HStack(spacing: 10) {
                if playing || userPaused {
                    HeroButton(symbol: userPaused ? "play.fill" : "pause.fill",
                               help: userPaused ? "Play" : "Pause") { userPaused.toggle() }
                    HeroButton(symbol: muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                               help: muted ? "Turn sound on" : "Mute") { muted.toggle() }
                    HeroButton(symbol: "arrow.up.left.and.arrow.down.right", help: "Watch full screen") { openFullScreen() }
                } else if ended || !started {
                    HeroButton(symbol: ended ? "arrow.counterclockwise" : "play.fill", label: ended ? "Replay Trailer" : "Play Trailer",
                               help: "Play the trailer") {
                        if started { restart += 1; ended = false } else { started = true }
                    }
                    HeroButton(symbol: "arrow.up.left.and.arrow.down.right", help: "Watch full screen") { openFullScreen() }
                }
            }
            .transition(.scale.combined(with: .opacity))
            .animation(AppModel.ui, value: playing)
            .animation(AppModel.ui, value: ended)
            .animation(AppModel.ui, value: userPaused)
        }
    }

    /// Continue the trailer, with sound and full controls, in its own full-screen window.
    private func openFullScreen() {
        guard let trailerKey else { return }
        Task {
            let time = (playing || userPaused) && !ended ? await controller.currentTime() : 0
            withAnimation(AppModel.ui) { userPaused = true }
            model.theater = TheaterItem(key: trailerKey, title: title, start: time)
            model.openTrailerWindow?()
        }
    }
}

private struct HeroButton: View {
    let symbol: String
    var label: String? = nil
    let help: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).contentTransition(.symbolEffect(.replace))
                if let label { Text(label) }
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, label == nil ? 0 : 14)
            .frame(minWidth: 36, minHeight: 36)
            .background(.ultraThinMaterial.opacity(0.9), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(hovering ? 0.6 : 0.3)))
            .environment(\.colorScheme, .dark)
            .scaleEffect(hovering && !reduceMotion ? 1.06 : 1)
        }
        .buttonStyle(.plain)
        .modifier(HoverIf(on: !ScrollActivity.shared.isScrolling, hovering: $hovering))
        .help(help)
        .accessibilityLabel(label ?? help)
    }
}

/// The two big buttons under the title: Up Next and Watched. The active one is filled.
private struct BigStatusButton: View {
    let label: String
    let symbol: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label(label, systemImage: selected && symbol != "plus" ? (symbol == "checkmark" ? "checkmark" : symbol) : symbol)
                .font(.headline)
                .frame(minWidth: 150)
                .padding(.vertical, 11)
                .padding(.horizontal, 18)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(Capsule().fill(selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.white.opacity(hovering ? 0.2 : 0.12))))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .modifier(HoverIf(on: !ScrollActivity.shared.isScrolling, hovering: $hovering))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The standard segmented control: familiar, keyboard-accessible, and read correctly by VoiceOver.
private struct StatusControl: View {
    @Bindable var title: Title

    var body: some View {
        Picker("Status", selection: Binding(get: { title.status },
                                            set: { new in withAnimation(AppModel.motion) { title.status = new } })) {
            ForEach(WatchStatus.allCases) { s in
                Label(s.label, systemImage: s.symbol).tag(s)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.extraLarge)
        .fixedSize()
        .help("Watching status")
    }
}

/// Thumbs up / thumbs down. Click the active one again to clear it.
struct OpinionControl: View {
    @Bindable var title: Title
    var controlSize: ControlSize = .extraLarge

    var body: some View {
        HStack(spacing: 6) {
            button(.liked, symbol: "hand.thumbsup", help: "I like this. Recommendations lean toward titles like it.")
            button(.disliked, symbol: "hand.thumbsdown", help: "Not for me. It won’t be used for recommendations.")
        }
    }

    private func button(_ opinion: Opinion, symbol: String, help: String) -> some View {
        let active = title.opinion == opinion
        return Button {
            withAnimation(AppModel.ui) { title.opinion = active ? .none : opinion }
        } label: {
            Image(systemName: active ? symbol + ".fill" : symbol)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: active)
                .frame(minWidth: 18)
        }
        .buttonStyle(.bordered)
        .tint(active ? (opinion == .liked ? .accentColor : .secondary) : nil)
        .controlSize(controlSize)
        .help(active ? "\(help) Click again to clear." : help)
        .accessibilityLabel(opinion.label)
        .accessibilityValue(active ? "Selected" : "Not selected")
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct WhereToWatch: View {
    let info: ShowInfo
    let title: Title?

    /// One entry per service: streaming first, then everything you can rent
    /// or buy, merged so a service sold both ways appears once.
    private struct Offer: Identifiable {
        let provider: ProviderInfo
        let caption: String
        var id: String { provider.name }
    }

    private var streaming: [Offer] {
        info.providers.stream.map { Offer(provider: $0, caption: "Subscription") }
    }

    private var rentOrBuy: [Offer] {
        let rent = Set(info.providers.rent.map(\.name)), buy = Set(info.providers.buy.map(\.name))
        var seen = Set<String>()
        return (info.providers.rent + info.providers.buy).compactMap { p in
            guard seen.insert(p.name).inserted else { return nil }
            let caption = rent.contains(p.name) && buy.contains(p.name) ? "Rent or Buy"
                : rent.contains(p.name) ? "Rent" : "Buy"
            return Offer(provider: p, caption: caption)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Where to Watch").font(.title2.bold())
                Text(info.region).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            }
            if info.providers.stream.isEmpty && info.providers.rent.isEmpty && info.providers.buy.isEmpty {
                Text("No \(info.region) streaming info right now.").foregroundStyle(.secondary)
                if let p = title?.platform, let url = p.link(for: info.name) {
                    ProviderTile(name: p.rawValue, caption: "Spotted here", logo: nil, platform: p, url: url, prominent: true)
                }
            } else {
                group("Stream", streaming, prominent: true)
                group("Rent or Buy", rentOrBuy, prominent: false)
            }
            Text("Opens this title on each service. Data from JustWatch via TMDB.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func group(_ label: String, _ offers: [Offer], prominent: Bool) -> some View {
        if !offers.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(label.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                FlowLayout(spacing: 10) {
                    ForEach(offers) { offer in
                        let p = offer.provider
                        let platform = Platform.exact(p.name)
                        if let url = LinkResolver.shared.url(for: p.name, type: info.type, id: info.tmdbID)
                            ?? platform?.link(for: info.name) ?? info.providers.link.flatMap(URL.init(string:)) {
                            ProviderTile(name: p.name, caption: offer.caption, logo: p.logoURL,
                                         platform: platform, url: url, prominent: prominent)
                        }
                    }
                }
            }
        }
    }
}

/// A service tile: logo, name and how it's offered. Streaming tiles are
/// filled so they read first; rent and buy tiles are outlined.
private struct ProviderTile: View {
    let name: String
    let caption: String
    let logo: String?
    let platform: Platform?
    let url: URL
    let prominent: Bool
    @State private var hovering = false

    private let logoSize: CGFloat = 40
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }

    var body: some View {
        Link(destination: url) {
            HStack(spacing: 12) {
                Group {
                    if let platform {
                        // Bundled full-resolution logo for the major services…
                        PlatformLogo(platform: platform, size: logoSize)
                    } else {
                        // …and TMDB's 300 px logo for everyone else.
                        let r = RoundedRectangle(cornerRadius: logoSize * 0.225, style: .continuous)
                        ZStack {
                            r.fill(.quaternary)
                            if let logo { RemoteImage(logo.tmdbSize("w300"), maxPixel: 300) }
                        }
                        .frame(width: logoSize, height: logoSize)
                        .clipShape(r)
                        .overlay(r.strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.body.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                    Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.forward")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .offset(x: hovering ? 2 : 0, y: hovering ? -2 : 0)
            }
            .padding(10)
            .padding(.trailing, 4)
            .frame(width: 256)
            .background(shape.fill(.white.opacity(prominent ? (hovering ? 0.14 : 0.09) : (hovering ? 0.08 : 0))))
            .overlay(shape.strokeBorder(.white.opacity(prominent ? 0.06 : 0.12), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .modifier(HoverIf(on: !ScrollActivity.shared.isScrolling, hovering: $hovering))
        .help("Open in \(name)")
        .accessibilityLabel("\(name), \(caption)")
        .accessibilityHint("Opens this title in \(name)")
    }
}

/// Type-erased button style so a single button can switch between prominent and bordered.
struct AnyPrimitiveButtonStyle: PrimitiveButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: PrimitiveButtonStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}

/// Simple wrapping layout.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

extension View {
    /// Soft scroll edge under the toolbar on newer macOS; no-op elsewhere.
    @ViewBuilder func scrollEdgeEffectStyleCompat() -> some View {
        if #available(macOS 26.0, *) { self.scrollEdgeEffectStyle(.soft, for: .top) } else { self }
    }
}
