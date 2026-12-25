import SwiftUI
import SwiftData

/// Everything Year in Review shows for one year, worked out from the library.
struct YearStats {
    let year: Int
    let added: [Title]
    let watched: [Title]
    let minutes: Int
    let hoursAreEstimate: Bool
    let topGenres: [(Genre, Int)]
    /// The top genre's three best-rated titles, for its panel.
    let topGenreTitles: [Title]
    let topServices: [(Platform, Int)]
    /// Your ten favorites: thumbs up first, then everything else you watched, by rating.
    let top10: [Title]
    let biggestBinge: Title?
    let monthly: [(month: Int, added: [Title], watched: [Title])]
    let fromScreenshots: Int, fromSearch: Int, fromForYou: Int, fromAgents: Int

    var hours: Int { Int((Double(minutes) / 60).rounded()) }
    var movies: Int { watched.filter { !$0.isTV }.count }
    var series: Int { watched.filter(\.isTV).count }
    var isEmpty: Bool { added.isEmpty && watched.isEmpty }

    /// A playful title for the year, from the top genre.
    var persona: (name: String, line: String, symbol: String) {
        switch topGenres.first?.0 {
        case .mystery: ("The Detective", "Twists, secrets and whodunits kept you up.", "magnifyingglass")
        case .crime: ("The Case Cracker", "If there was a crime, you were on it.", "shield.lefthalf.filled")
        case .romance: ("The Romantic", "You were here for the love stories.", "heart.fill")
        case .comedy: ("The Laugh Seeker", "You chose a good laugh, again and again.", "face.smiling")
        case .drama: ("The Story Lover", "Big characters and bigger feelings.", "theatermasks.fill")
        case .sciFi: ("The Explorer", "Other worlds, other timelines, always more.", "sparkles")
        case .action: ("The Thrill Seeker", "Chases, fights and edge-of-your-seat moments.", "bolt.fill")
        case .documentary: ("The Curious Mind", "Real stories, told well.", "lightbulb.fill")
        case .horror: ("The Brave One", "You watched what others couldn’t.", "moon.haze.fill")
        case .animation: ("The Big Kid", "Animated, and proud of it.", "paintpalette.fill")
        case .reality: ("The People Watcher", "Real people, real drama.", "person.3.fill")
        case .history: ("The Time Traveler", "The past was your favorite channel.", "building.columns.fill")
        case .family: ("The Family Night Host", "Something everyone could watch.", "figure.2.and.child.holdinghands")
        case .music: ("The Music Lover", "Stories with a soundtrack.", "music.note")
        case .western: ("The Outlaw", "Dusty roads and showdowns.", "sun.dust.fill")
        case nil: ("The Collector", "Your watchlist grew all year.", "square.stack.3d.up.fill")
        }
    }

    init(year: Int, titles: [Title]) {
        let cal = Calendar.current
        func inYear(_ d: Date?) -> Bool { d.map { cal.component(.year, from: $0) == year } ?? false }
        self.year = year
        let added = titles.filter { inYear($0.addedAt) }
        let watched = titles.filter { inYear($0.watchedDate) }
        self.added = added
        self.watched = watched

        // Hours: movie runtimes plus every episode of watched series (assumes the whole show).
        var total = 0, estimated = false
        for t in watched {
            if let m = t.totalMinutes { total += m } else { total += t.isTV ? 8 * 45 : 110; estimated = true }
        }
        minutes = total
        hoursAreEstimate = estimated || watched.contains(where: \.isTV)

        let genreSource = watched.isEmpty ? added : watched
        var genres: [Genre: Int] = [:]
        for t in genreSource { for g in Genre.groups(names: t.genres) { genres[g, default: 0] += 1 } }
        topGenres = genres.sorted { $0.value == $1.value ? $0.key.rawValue < $1.key.rawValue : $0.value > $1.value }.prefix(5).map { ($0.key, $0.value) }

        if let g = topGenres.first?.0 {
            topGenreTitles = Array(genreSource.filter { Genre.groups(names: $0.genres).contains(g) && $0.posterURL != nil }
                .sorted { ($0.rating ?? 0) > ($1.rating ?? 0) }.prefix(3))
        } else {
            topGenreTitles = []
        }

        var services: [Platform: Int] = [:]
        for t in added { if let p = t.watchPlatforms.first { services[p, default: 0] += 1 } }
        topServices = services.sorted { $0.value > $1.value }.prefix(4).map { ($0.key, $0.value) }

        let favorites = watched.filter { $0.opinion == .liked } + added.filter { $0.opinion == .liked && $0.watchedDate == nil }
        let rest = watched.filter { $0.opinion != .liked && $0.opinion != .disliked }
        var seen = Set<ObjectIdentifier>()
        top10 = (favorites.sorted { ($0.rating ?? 0) > ($1.rating ?? 0) } + rest.sorted { ($0.rating ?? 0) > ($1.rating ?? 0) })
            .filter { seen.insert(ObjectIdentifier($0)).inserted }
            .prefix(10).map { $0 }
        biggestBinge = watched.filter(\.isTV).max { ($0.totalMinutes ?? 0) < ($1.totalMinutes ?? 0) }

        monthly = (1...12).map { m in
            (m, added.filter { cal.component(.month, from: $0.addedAt) == m },
             watched.filter { $0.watchedDate.map { cal.component(.month, from: $0) == m } ?? false })
        }
        fromScreenshots = added.filter { $0.source == "screenshot" }.count
        fromSearch = added.filter { $0.source == "search" }.count
        fromForYou = added.filter { $0.source == "recommendation" }.count
        fromAgents = added.filter { $0.source == "agent" }.count
    }
}

/// A Wrapped-style look back at a year of watching.
struct YearInReviewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let titles: [Title]

    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var shown = false
    @State private var backfilling = false
    @State private var shareCard: Image?

    private var years: [Int] {
        let cal = Calendar.current
        var set = Set(titles.map { cal.component(.year, from: $0.addedAt) })
        for t in titles { if let d = t.watchedDate { set.insert(cal.component(.year, from: d)) } }
        set.insert(cal.component(.year, from: Date()))
        return set.sorted(by: >)
    }

    private var covered: Bool { model.detail != nil || model.addPresented }

    var body: some View {
        let stats = YearStats(year: year, titles: titles)
        Group {
            if stats.isEmpty {
                ContentUnavailableView {
                    Label("Nothing from \(String(year)) yet", systemImage: "calendar")
                } description: {
                    Text("Add titles and mark them Watched, and your year in review fills in here.")
                }
            } else {
                ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 44) {
                        hero(stats)
                        headlineNumbers(stats)
                        if let binge = stats.biggestBinge { BingePanel(title: binge, share: stats.minutes).id("binge") }
                        HStack(alignment: .top, spacing: 20) {
                            if !stats.topGenres.isEmpty { genrePanel(stats) }
                            if !stats.topServices.isEmpty { servicePanel(stats) }
                        }
                        if !stats.top10.isEmpty { top10Row(stats) }
                        monthsStrip(stats)
                        sourcesRow(stats)
                        Text(footnote(stats))
                            .font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id("bottom")
                    }
                    .padding(.horizontal, 40)
                    .padding(.vertical, 28)
                    .frame(maxWidth: 1500, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                #if DEBUG
                .task {
                    if let to = UserDefaults.standard.string(forKey: "BLReviewScroll") {
                        try? await Task.sleep(for: .seconds(6))
                        reader.scrollTo(to, anchor: to == "bottom" ? .bottom : .top)
                    }
                }
                #endif
                }
            }
        }
        .navigationTitle(covered ? "" : "Year in Review")
        .navigationSubtitle(covered ? "" : String(year))
        .toolbar {
            if !covered {
                ToolbarItem {
                    Picker("Year", selection: $year) {
                        ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                    }
                    .help("Choose a year")
                }
                if let shareCard, !stats.isEmpty {
                    ToolbarItem {
                        ShareLink(item: shareCard, preview: SharePreview("My \(String(year)) in Binge Library", image: shareCard)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        .help("Share an image of your year")
                    }
                }
            }
        }
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(AppModel.reveal(0.9).delay(0.1)) { shown = true } }
        }
        .onChange(of: year) {
            shown = false
            if reduceMotion { shown = true } else { withAnimation(AppModel.reveal(0.9)) { shown = true } }
        }
        .task(id: year) {
            shareCard = shareImage(YearStats(year: year, titles: titles))
            await backfill()
            shareCard = shareImage(YearStats(year: year, titles: titles))
        }
    }

    // MARK: Sections

    private func hero(_ s: YearStats) -> some View {
        let p = s.persona
        return ZStack(alignment: .bottomLeading) {
            // A mosaic of this year's posters behind the title.
            HStack(spacing: 0) {
                ForEach(Array((s.watched + s.added).prefix(7).enumerated()), id: \.offset) { _, t in
                    // Each poster fills its slice of the banner, cropped rather than letterboxed.
                    Color.clear
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay { RemoteImage(t.posterURL, maxPixel: 500, placeholder: "") }
                        .clipped()
                }
            }
            .frame(height: 360)
            .overlay(LinearGradient(stops: [.init(color: .black.opacity(0.05), location: 0),
                                            .init(color: .black.opacity(0.55), location: 0.45),
                                            .init(color: .black.opacity(0.9), location: 1)],
                                    startPoint: .top, endPoint: .bottom))
            .overlay(LinearGradient(colors: [Color.brandDeep.opacity(0.55), .clear], startPoint: .bottomLeading, endPoint: .center)
                .blendMode(.plusLighter).opacity(0.6))

            VStack(alignment: .leading, spacing: 10) {
                Text("Your \(String(s.year)) in Binge Library")
                    .font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.9))
                    .shadow(color: .black.opacity(0.5), radius: 6, y: 1)
                Label(p.name, systemImage: p.symbol)
                    .font(.system(size: 54, weight: .heavy)).tracking(-1.4)
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
                    .foregroundStyle(.white)
                Text(p.line).font(.title3).foregroundStyle(.white.opacity(0.85))
            }
            .padding(34)
            .offset(y: shown || reduceMotion ? 0 : 20)
            .opacity(shown ? 1 : 0)
        }
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// The year's big number, large, with what it adds up to; the rest as smaller lines beside it.
    private func headlineNumbers(_ s: YearStats) -> some View {
        HStack(alignment: .bottom, spacing: 48) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s.hoursAreEstimate ? "About" : "You watched").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                Text("\(shown ? s.hours : 0)")
                    .font(.system(size: 96, weight: .heavy, design: .rounded)).tracking(-2)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(LinearGradient(colors: [.brand, .brandDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text("hours of TV and movies").font(.title2.weight(.semibold))
                if let days = Self.daysLine(s.hours) {
                    Text(days).font(.title3).foregroundStyle(.secondary).padding(.top, 2)
                }
            }
            .accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: 14) {
                numberLine(s.watched.count, s.watched.count == 1 ? "title watched" : "titles watched", "checkmark.circle.fill")
                numberLine(s.series, s.series == 1 ? "series finished" : "series finished", "tv.fill")
                numberLine(s.movies, s.movies == 1 ? "movie watched" : "movies watched", "film.fill")
                numberLine(s.added.count, "added to your library", "plus.circle.fill")
            }
            .padding(.bottom, 6)
            Spacer(minLength: 0)
        }
    }

    /// One total: icon, number, then its label right after it, so nothing waits on a wider number.
    private func numberLine(_ n: Int, _ label: String, _ symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Color.brand).font(.title3)
            Text("\(shown ? n : 0)")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(label).font(.title3).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// "That's 42 days, around the clock." for a human sense of the hours.
    static func daysLine(_ hours: Int) -> String? {
        guard hours >= 24 else { return nil }
        let days = Int((Double(hours) / 24).rounded())
        return "That’s \(days) day\(days == 1 ? "" : "s") of watching, around the clock."
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.title2.bold())
    }

    /// Your top genre, large, on a coral panel with the runners-up under it.
    private func genrePanel(_ s: YearStats) -> some View {
        let top = s.topGenres[0]
        return VStack(alignment: .leading, spacing: 14) {
            Text(s.watched.isEmpty ? "Your top genre added" : "Your top genre").font(.headline).foregroundStyle(.white.opacity(0.85))
            Text(top.0.rawValue)
                .font(.system(size: 44, weight: .heavy)).tracking(-0.9)
            Text("\(top.1) title\(top.1 == 1 ? "" : "s")").font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
            Spacer(minLength: 8)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(s.topGenres.dropFirst().enumerated()), id: \.offset) { i, item in
                    HStack(spacing: 10) {
                        Text("\(i + 2)").font(.headline).monospacedDigit().frame(width: 18, alignment: .leading).foregroundStyle(.white.opacity(0.7))
                        Label(item.0.rawValue, systemImage: item.0.symbol).font(.body.weight(.medium))
                        Spacer()
                        GeometryReader { geo in
                            Capsule().fill(.white.opacity(0.85))
                                .frame(width: max(6, geo.size.width * CGFloat(item.1) / CGFloat(top.1) * (shown ? 1 : 0)))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(width: 110, height: 6)
                        Text("\(item.1)").monospacedDigit().foregroundStyle(.white.opacity(0.8)).frame(width: 30, alignment: .trailing)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(26)
        .frame(maxWidth: .infinity, minHeight: 340, alignment: .topLeading)
        .background(LinearGradient(colors: [.brand, .brandDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
        // The genre's own favorites, fanned in the corner: what "Drama" meant this year.
        .overlay(alignment: .topTrailing) {
            ZStack {
                ForEach(Array(s.topGenreTitles.enumerated().reversed()), id: \.offset) { i, t in
                    PosterImage(url: t.posterURL?.tmdbSize("w342"), title: t.name, cornerRadius: 10, maxPixel: 300)
                        .frame(width: 92)
                        .shadow(color: .black.opacity(0.3), radius: 10, y: 6)
                        .rotationEffect(.degrees(Double(i - 1) * 9), anchor: .bottom)
                        .offset(x: CGFloat(i - 1) * 34, y: i == 1 ? -6 : 4)
                }
            }
            .padding(.top, 30)
            .padding(.trailing, 60)
            .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Your top service, on its own color, with the others under it.
    private func servicePanel(_ s: YearStats) -> some View {
        let top = s.topServices[0]
        let base = top.0 == .appleTV || top.0 == .peacock ? Color(white: 0.16) : top.0.color
        return VStack(alignment: .leading, spacing: 14) {
            Text("Your top service").font(.headline).foregroundStyle(.white.opacity(0.85))
            HStack(spacing: 14) {
                if ServiceLogos.added { PlatformLogo(platform: top.0, size: 48) }
                Text(top.0.rawValue).font(.system(size: 40, weight: .heavy)).tracking(-0.8)
            }
            Text("\(top.1) of your titles stream there").font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
            Spacer(minLength: 8)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(s.topServices.dropFirst().enumerated()), id: \.offset) { i, item in
                    HStack(spacing: 10) {
                        Text("\(i + 2)").font(.headline).monospacedDigit().frame(width: 18, alignment: .leading).foregroundStyle(.white.opacity(0.7))
                        if ServiceLogos.added { PlatformLogo(platform: item.0, size: 24) }
                        Text(item.0.rawValue).font(.body.weight(.medium))
                        Spacer()
                        Text("\(item.1) title\(item.1 == 1 ? "" : "s")").monospacedDigit().foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(26)
        .frame(maxWidth: .infinity, minHeight: 340, alignment: .topLeading)
        .background(LinearGradient(colors: [base, base.mix(with: .black, by: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Your ten favorites, ranked, with big numbers beside the posters.
    private func top10Row(_ s: YearStats) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Your Top \(s.top10.count)")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 22) {
                    ForEach(Array(s.top10.enumerated()), id: \.element.persistentModelID) { i, t in
                        DetailOpener(item: .title(t.persistentModelID), accessibilityLabel: "Number \(i + 1), \(t.accessibilityDescription)") {
                            VStack(alignment: .leading, spacing: 6) {
                                // The rank sits beside the poster, its foot level with the poster's.
                                HStack(alignment: .bottom, spacing: -16) {
                                    Text("\(i + 1)")
                                        .font(.system(size: 120, weight: .heavy, design: .rounded)).tracking(-6)
                                        .foregroundStyle(LinearGradient(colors: [.brand, .brandDeep.opacity(0.5)], startPoint: .top, endPoint: .bottom))
                                        .frame(height: 100, alignment: .bottom)
                                        .padding(.bottom, -14)
                                    PosterImage(url: t.posterURL, title: t.name)
                                        .frame(width: 130)
                                        .shadow(color: .black.opacity(0.35), radius: 10, y: 5)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(t.name).font(.callout.weight(.medium)).lineLimit(1)
                                    HStack(spacing: 8) {
                                        if t.opinion == .liked { Image(systemName: "hand.thumbsup.fill").foregroundStyle(Color.brand) }
                                        if let r = t.rating {
                                            Label(r.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                                        }
                                    }
                                    .font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(width: 130, alignment: .leading)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                            }
                            .fixedSize()
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollClipDisabled()
        }
    }

    /// Each month with activity: what you added and watched, as a strip of posters.
    private func monthsStrip(_ s: YearStats) -> some View {
        let active = s.monthly.filter { !$0.added.isEmpty || !$0.watched.isEmpty }
        return VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Your year, month by month")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(active.enumerated()), id: \.element.month) { i, m in
                    if i > 0 { Divider().padding(.vertical, 14) }
                    HStack(alignment: .center, spacing: 24) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Calendar.current.monthSymbols[m.month - 1]).font(.title2.bold())
                            if !m.watched.isEmpty {
                                Label("\(m.watched.count) watched", systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(Color.brand)
                            }
                            Label("\(m.added.count) added", systemImage: "plus.circle")
                                .foregroundStyle(.secondary)
                        }
                        .font(.callout.weight(.medium))
                        .frame(width: 150, alignment: .leading)
                        // Watched first, then the rest of what was added, newest first.
                        let posters = (m.watched + m.added.filter { t in !m.watched.contains { $0 === t } }).prefix(24)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(posters)) { t in
                                    DetailOpener(item: .title(t.persistentModelID), accessibilityLabel: t.accessibilityDescription) {
                                        PosterImage(url: t.posterURL?.tmdbSize("w185"), title: t.name, cornerRadius: 6, maxPixel: 200)
                                            .frame(width: 62)
                                            .opacity(m.watched.contains { $0 === t } ? 1 : 0.55)
                                    }
                                }
                                if m.added.count + m.watched.count > posters.count {
                                    Text("+\(m.added.count + m.watched.count - posters.count)")
                                        .font(.headline).foregroundStyle(.secondary)
                                        .frame(width: 62, height: 93)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary))
                                }
                            }
                        }
                        .scrollClipDisabled()
                    }
                }
            }
            .padding(22)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(.background.secondary))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .id("months")
        }
    }

    /// How titles got into the library, as four big numbers.
    private func sourcesRow(_ s: YearStats) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("How you added titles")
            HStack(alignment: .top, spacing: 0) {
                sourceItem("From screenshots", s.fromScreenshots, "photo.on.rectangle.angled")
                sourceItem("From search", s.fromSearch, "magnifyingglass")
                sourceItem("From For You", s.fromForYou, "sparkles")
                if s.fromAgents > 0 { sourceItem("By your AI agents", s.fromAgents, "cpu") }
            }
        }
    }

    private func sourceItem(_ label: String, _ n: Int, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol).font(.title2).foregroundStyle(Color.brand)
            Text("\(shown ? n : 0)")
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(label).font(.callout).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func footnote(_ s: YearStats) -> String {
        var parts: [String] = []
        if s.hoursAreEstimate { parts.append("Hours count every episode of the series you marked Watched, so they’re an estimate.") }
        parts.append("Titles marked Watched before watch dates were recorded (November 2026) count in the year they were added.")
        return parts.joined(separator: " ")
    }

    // MARK: Data

    /// Fetch episode counts for watched series that don't have them yet, so hours are right.
    private func backfill() async {
        guard model.hasTMDB, !backfilling else { return }
        let missing = titles.filter { $0.isTV && $0.status == .watched && $0.episodeCount == nil }
        guard !missing.isEmpty else { return }
        backfilling = true
        defer { backfilling = false }
        for t in missing { _ = try? await model.refresh(t) }
    }

    // MARK: Sharing

    @MainActor
    private func shareImage(_ s: YearStats) -> Image {
        let renderer = ImageRenderer(content: ShareCard(stats: s).frame(width: 540, height: 675))
        renderer.scale = 2
        if let ns = renderer.nsImage { return Image(nsImage: ns) }
        return Image(systemName: "photo")
    }
}

/// The image you share: a compact summary of the year.
private struct ShareCard: View {
    let stats: YearStats

    var body: some View {
        let p = stats.persona
        VStack(alignment: .leading, spacing: 18) {
            Text("My \(String(stats.year)) in Binge Library").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            Label(p.name, systemImage: p.symbol).font(.system(size: 40, weight: .heavy)).foregroundStyle(.white)
            Text(p.line).font(.system(size: 18)).foregroundStyle(.white.opacity(0.85))
            Spacer()
            if let days = YearInReviewView.daysLine(stats.hours) {
                Text(days).font(.system(size: 16, weight: .medium)).foregroundStyle(.white.opacity(0.8))
            }
            HStack(spacing: 28) {
                big("\(stats.hours)", "hours")
                big("\(stats.watched.count)", "watched")
                big("\(stats.added.count)", "added")
            }
            if let g = stats.topGenres.first {
                Text("Top genre: \(g.0.rawValue)").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
            }
            if let s = stats.topServices.first {
                Text("Top service: \(s.0.rawValue)").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
            }
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            ZStack {
                LinearGradient(colors: [Color.brand, Color.brandDeep, Color(red: 0.25, green: 0.05, blue: 0.1)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: p.symbol)
                    .font(.system(size: 300, weight: .bold))
                    .foregroundStyle(.white.opacity(0.08))
                    .offset(x: 150, y: 40)
            }
            .clipped()
        )
    }

    private func big(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.system(size: 48, weight: .bold, design: .rounded)).foregroundStyle(.white)
            Text(label).font(.system(size: 16, weight: .medium)).foregroundStyle(.white.opacity(0.8))
        }
    }
}

/// Your biggest binge, as wide as the page: its backdrop tinted to its artwork.
private struct BingePanel: View {
    let title: Title
    /// All minutes watched this year, to say what share the binge was.
    let share: Int
    @State private var tint: Color?

    var body: some View {
        let fade = tint ?? Color(white: 0.12)
        DetailOpener(item: .title(title.persistentModelID), accessibilityLabel: "Your biggest binge, \(title.accessibilityDescription)") {
            ZStack(alignment: .leading) {
                Color(white: 0.12)
                    .overlay {
                        RemoteImage(title.backdropURL?.tmdbSize("w1280") ?? title.posterURL, maxPixel: 1600)
                            .aspectRatio(contentMode: .fill)
                    }
                    .clipped()
                    .overlay(LinearGradient(stops: [.init(color: fade, location: 0), .init(color: fade.opacity(0.75), location: 0.4), .init(color: .clear, location: 0.85)],
                                            startPoint: .leading, endPoint: .trailing))
                HStack(alignment: .center, spacing: 26) {
                    PosterImage(url: title.posterURL, title: title.name, cornerRadius: 12, maxPixel: 500)
                        .frame(width: 150)
                        .shadow(color: .black.opacity(0.4), radius: 18, y: 10)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your biggest binge").font(.headline).foregroundStyle(.white.opacity(0.8))
                        Text(title.name).font(.system(size: 46, weight: .heavy)).tracking(-1).lineLimit(2)
                        HStack(alignment: .firstTextBaseline, spacing: 26) {
                            if let n = title.episodeCount { stat("\(n)", "episodes") }
                            if let m = title.totalMinutes { stat("\(Int((Double(m) / 60).rounded()))", "hours") }
                            if let m = title.totalMinutes, share > 0 {
                                stat("\(Int((Double(m) / Double(share) * 100).rounded()))%", "of your year")
                            }
                        }
                        .padding(.top, 6)
                    }
                    .foregroundStyle(.white)
                    Spacer(minLength: 0)
                }
                .padding(32)
            }
            .frame(height: 320)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .environment(\.colorScheme, .dark)
        }
        .task(id: title.persistentModelID) {
            if let c = await ArtworkTint.color(for: title.posterURL?.tmdbSize("w185")) {
                withAnimation(.easeInOut(duration: 0.5)) { tint = c }
            }
        }
    }

    /// A number and its label on one baseline: "170 episodes".
    private func stat(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value).font(.system(size: 32, weight: .bold, design: .rounded)).monospacedDigit()
            Text(label).font(.title3.weight(.medium)).foregroundStyle(.white.opacity(0.75))
        }
    }
}
