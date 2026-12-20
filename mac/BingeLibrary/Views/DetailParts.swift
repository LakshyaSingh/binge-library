import SwiftUI
import AppKit

// Pieces of the title page: the artwork tint, the facts strip, episode progress,
// the Trailers and Cast rows, and the floating rating bar.

// MARK: Artwork tint

/// The page takes its color from the title's artwork: a dark, saturated version of the
/// poster's average color, so a red poster gives a deep red page and a blue one a night blue.
enum ArtworkTint {
    static func color(for urlString: String?) async -> Color? {
        guard let s = urlString, let url = URL(string: s),
              let image = await ImagePipeline.shared.image(url, maxPixel: 200),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let w = 12, h = 18
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        // Weight colorful pixels more than grey ones, so a poster's accent color wins over its blacks.
        var r = 0.0, g = 0.0, b = 0.0, total = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let pr = Double(pixels[i]) / 255, pg = Double(pixels[i + 1]) / 255, pb = Double(pixels[i + 2]) / 255
            let maxC = max(pr, pg, pb), minC = min(pr, pg, pb)
            let weight = 0.15 + (maxC - minC) * 2
            r += pr * weight; g += pg * weight; b += pb * weight; total += weight
        }
        guard total > 0 else { return nil }
        let ns = NSColor(srgbRed: r / total, green: g / total, blue: b / total, alpha: 1)
        var hue: CGFloat = 0, sat: CGFloat = 0, bri: CGFloat = 0, a: CGFloat = 0
        ns.usingColorSpace(.sRGB)?.getHue(&hue, saturation: &sat, brightness: &bri, alpha: &a)
        // Dark enough for white text, rich enough to read as the film's color.
        return Color(hue: hue, saturation: min(max(sat, 0.35), 0.8), brightness: 0.24)
    }
}

// MARK: Facts strip

struct Fact: Identifiable {
    var label: String
    var symbol: String
    var value: String
    var suffix: String? = nil
    var help: String? = nil
    var id: String { label }
}

/// One line of label-over-value facts: scores, runtime, certificate, money, origin.
struct FactsStrip: View {
    let facts: [Fact]
    private static let iconWidth: CGFloat = 14
    private static let iconGap: CGFloat = 5

    var body: some View {
        FlowLayout(spacing: 28) {
            ForEach(facts) { f in
                // The icon sits in a fixed-width column, and the value is
                // indented by that column, so it lines up with the label's
                // text instead of the icon.
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: Self.iconGap) {
                        Image(systemName: f.symbol)
                            .frame(width: Self.iconWidth)
                        Text(f.label)
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text(f.value).font(.headline)
                        if let s = f.suffix { Text(s).font(.caption).foregroundStyle(.secondary) }
                    }
                    .padding(.leading, Self.iconWidth + Self.iconGap)
                }
                .help(f.help ?? "")
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// "Ends at 10:42 PM", kept current while the page is open.
struct EndsAt: View {
    let minutes: Int

    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(context.date.addingTimeInterval(TimeInterval(minutes * 60)), format: .dateTime.hour().minute())
        }
    }
}

// MARK: Episode progress

/// "Next: S2 E4" with a button to mark it watched (and a way to step back).
struct EpisodeProgress: View {
    @Bindable var title: Title
    let seasonLengths: [Int: Int]
    /// Label above the controls, for the narrow side panel on wide windows.
    var stacked = false

    var body: some View {
        if let next = title.nextEpisodeToWatch ?? firstEpisode {
            if stacked {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Next Episode").font(.headline)
                    HStack(spacing: 10) {
                        episodeChip(next)
                        Spacer(minLength: 4)
                        buttons(next)
                    }
                }
            } else {
                HStack(spacing: 12) {
                    Text("Next Episode").font(.headline)
                    episodeChip(next)
                    buttons(next)
                }
            }
        }
    }

    private func episodeChip(_ next: (season: Int, episode: Int)) -> some View {
        HStack(spacing: 8) {
            Text("S\(next.season) E\(next.episode)")
                .font(.headline.monospacedDigit())
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(.quaternary, in: Capsule())
            if let length = seasonLengths[next.season], length > 0 {
                Text("of \(length)").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func buttons(_ next: (season: Int, episode: Int)) -> some View {
        Button {
            withAnimation(AppModel.ui) { title.markNextEpisode(seasonLength: seasonLengths[next.season]) }
        } label: {
            Label("Watched", systemImage: "checkmark")
        }
        .controlSize(.large)
        .help("Mark S\(next.season) E\(next.episode) as watched")
        if title.episodesIntoSeason > 0 {
            Button {
                withAnimation(AppModel.ui) { title.unmarkLastEpisode() }
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .controlSize(.large)
            .help("Undo the last episode")
            .accessibilityLabel("Undo the last episode")
        }
    }

    /// Before you've started: offer S1 E1 so tracking can begin from the first episode.
    private var firstEpisode: (season: Int, episode: Int)? {
        guard title.isTV, title.seasonsWatched == 0, title.episodesIntoSeason == 0, (title.seasons ?? 0) > 0 else { return nil }
        return (1, 1)
    }
}

// MARK: Rows

/// A titled, horizontally scrolling row.
struct ShelfRow<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.bold()).padding(.horizontal, 40)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 16) { content() }
                    .padding(.horizontal, 40)
            }
            .scrollClipDisabled()
        }
    }
}

struct TrailerCard: View {
    let video: TMDBExtras.Video
    let play: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: play) {
            VStack(alignment: .leading, spacing: 6) {
                // A fixed 16:9 box sets the size; the thumbnail (YouTube's are
                // 4:3 with letterbox bars) fills and is clipped to it, and the
                // play button is centered on the box, not on the image.
                Color.black
                    .frame(width: 256, height: 144)
                    .overlay {
                        RemoteImage(video.thumbnailURL, maxPixel: 600)
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 256, height: 192)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay {
                        Image(systemName: "play.fill")
                            .font(.title3)
                            .foregroundStyle(.white)
                            .offset(x: 1.5) // optical center of the triangle
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial, in: Circle())
                            .environment(\.colorScheme, .dark)
                            .opacity(hovering ? 1 : 0.85)
                    }
                .scaleEffect(hovering && !reduceMotion ? 1.03 : 1)
                Text(video.name).font(.callout.weight(.semibold)).lineLimit(1).frame(width: 256, alignment: .leading)
                Text(video.kind + (video.date.map { " · " + $0.formatted(.dateTime.month(.abbreviated).day().year()) } ?? ""))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .modifier(HoverIf(on: !ScrollActivity.shared.isScrolling, hovering: $hovering))
        .help("Play “\(video.name)”")
    }
}

struct CastCard: View {
    let person: TMDBExtras.Person

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().fill(.quaternary)
                if let url = person.photoURL {
                    RemoteImage(url, maxPixel: 240).aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "person.fill").font(.title).foregroundStyle(.secondary)
                }
            }
            .frame(width: 84, height: 84)
            .clipShape(Circle())
            Text(person.name).font(.callout.weight(.semibold)).lineLimit(2).multilineTextAlignment(.center)
            if !person.character.isEmpty {
                Text(person.character).font(.caption).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.center)
            }
        }
        .frame(width: 100)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Rating bar

/// Floating glass bar at the bottom of the page: thumbs (which steer recommendations) and 1–5 stars.
struct RatingBar: View {
    @Bindable var title: Title
    @State private var hoverStar = 0

    var body: some View {
        HStack(spacing: 14) {
            thumb(.liked, "hand.thumbsup")
            thumb(.disliked, "hand.thumbsdown")
            Divider().frame(height: 22)
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { n in
                    let lit = n <= (hoverStar > 0 ? hoverStar : title.stars)
                    Button {
                        withAnimation(AppModel.ui) { title.stars = title.stars == n ? 0 : n }
                    } label: {
                        Image(systemName: lit ? "star.fill" : "star")
                            .font(.title3)
                            .foregroundStyle(lit ? Color.yellow : Color.secondary)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in hoverStar = inside ? n : (hoverStar == n ? 0 : hoverStar) }
                    .help(title.stars == n ? "Clear your rating" : "Rate \(n) star\(n == 1 ? "" : "s")")
                    .accessibilityLabel("\(n) star\(n == 1 ? "" : "s")")
                    .accessibilityAddTraits(title.stars == n ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.15)))
        .shadow(color: .black.opacity(0.3), radius: 16, y: 6)
    }

    private func thumb(_ opinion: Opinion, _ symbol: String) -> some View {
        let active = title.opinion == opinion
        return Button {
            withAnimation(AppModel.ui) { title.opinion = active ? .none : opinion }
        } label: {
            Image(systemName: active ? symbol + ".fill" : symbol)
                .font(.title3)
                .foregroundStyle(active ? (opinion == .liked ? Color.accentColor : Color.primary) : Color.secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(opinion == .liked ? "I like this. Recommendations lean toward titles like it." : "Not for me. It won’t be used for recommendations.")
        .accessibilityLabel(opinion.label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

// MARK: Money

extension Int {
    /// $225.0M, $2.3B
    var compactDollars: String {
        let d = Double(self)
        if d >= 1_000_000_000 { return "$" + (d / 1_000_000_000).formatted(.number.precision(.fractionLength(1))) + "B" }
        if d >= 1_000_000 { return "$" + (d / 1_000_000).formatted(.number.precision(.fractionLength(1))) + "M" }
        return "$" + self.formatted()
    }
}

// MARK: Wide layout

/// The side panel on wide windows: your own state for this title (status,
/// seasons, next episode, lists, where it came from), kept apart from the
/// facts about the title itself.
struct LibraryPanel: View {
    @Bindable var title: Title
    let seasonLengths: [Int: Int]
    let newList: () -> Void
    private let lists = ListsStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("In Your Library").font(.title3.bold())
                Label(statusText, systemImage: title.status.symbol)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
            }
            if title.isTV {
                SeasonProgress(title: title, stacked: true)
                EpisodeProgress(title: title, seasonLengths: seasonLengths, stacked: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Lists").font(.headline)
                let mine = lists.lists.filter { title.isInList($0.id) }
                if !mine.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(mine) { list in
                            Label(list.name, systemImage: list.symbol)
                                .font(.callout.weight(.medium))
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(.quaternary, in: Capsule())
                        }
                    }
                }
                Menu {
                    ForEach(lists.lists) { list in
                        Toggle(isOn: Binding(get: { title.isInList(list.id) }, set: { _ in title.toggleList(list.id) })) {
                            Text(list.name)
                        }
                    }
                    if !lists.lists.isEmpty { Divider() }
                    Button("New List…", action: newList)
                } label: {
                    Label(mine.isEmpty ? "Add to a List" : "Edit Lists", systemImage: "plus")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            Text(addedText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.08)))
    }

    private var statusText: String {
        switch title.status {
        case .watched:
            if let d = title.watchedAt { return "Watched on \(d.formatted(date: .long, time: .omitted))" }
            return "Watched"
        case .watching:
            return title.nextEpisodeLabel.map { "Watching · \($0) next" } ?? "Watching"
        case .want:
            if let label = title.nextEpisodeLabel { return "Up Next · \(label) next" }
            return "Up Next"
        }
    }

    private var addedText: String {
        let how = title.source == "screenshot" ? "a screenshot" : title.source == "recommendation" ? "For You"
            : title.source == "import" ? "an import" : "search"
        var s = "Added \(title.addedAt.formatted(date: .abbreviated, time: .omitted)) from \(how)"
        if let p = title.platform { s += " · Spotted on \(p.rawValue)" }
        return s
    }
}

// MARK: Episodes

/// A season's episodes with stills, starting at the next one to watch. Each
/// episode can be marked watched, which marks everything before it too.
struct EpisodesRow: View {
    @Environment(AppModel.self) private var model
    let showID: Int
    let seasonCount: Int
    /// The page's color, for the numbered card used when there's no artwork at all.
    var tint: Color = Color(white: 0.2)
    /// The show's YouTube videos: their frames add variety when TMDB has few backdrops.
    var videoKeys: [String] = []
    let title: Title?
    let seasonLengths: [Int: Int]

    @State private var season = 0
    @State private var episodes: [TMDBEpisode] = []
    @State private var loading = false
    /// The show's backdrops, fetched only if some episodes have no still.
    @State private var backdrops: [String]?

    private var startSeason: Int {
        let next = title?.nextEpisodeToWatch?.season ?? 1
        return min(max(next, 1), max(seasonCount, 1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Episodes").font(.title2.bold())
                if seasonCount > 1 {
                    Picker("Season", selection: $season) {
                        ForEach(1...seasonCount, id: \.self) { Text("Season \($0)").tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                } else {
                    Text("Season 1").font(.headline).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 40)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 16) {
                        if episodes.isEmpty {
                            ForEach(0..<5, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.quaternary)
                                    .frame(width: 280, height: 158)
                            }
                            .redacted(reason: .placeholder)
                        }
                        ForEach(episodes) { ep in
                            EpisodeCard(episode: ep, title: title, seasonLength: seasonLengths[ep.season] ?? episodes.count,
                                        fallback: fallback(for: ep), tint: tint)
                                .id(ep.id)
                        }
                    }
                }
                // A content margin rather than padding, so jumping to the next episode stops at the
                // page's left edge instead of the window's.
                .contentMargins(.horizontal, 40, for: .scrollContent)
                .scrollClipDisabled()
                .onChange(of: episodes) { _, eps in
                    // Start at the next episode to watch in this season.
                    guard let t = title, let next = t.nextEpisodeToWatch, next.season == season,
                          eps.contains(where: { $0.number == next.episode }) else { return }
                    proxy.scrollTo("\(season)x\(next.episode)", anchor: .leading)
                }
            }
        }
        .task { if season == 0 { season = startSeason } }
        .task(id: season) {
            guard season > 0 else { return }
            episodes = []
            if let eps = try? await model.tmdb.season(id: showID, number: season) {
                withAnimation(AppModel.ui) { episodes = eps }
                // Newer shows often have no episode stills on TMDB yet: borrow the show's backdrops.
                if backdrops == nil, eps.contains(where: { $0.stillURL == nil }) {
                    let found = (try? await model.tmdb.backdrops(type: "tv", id: showID)) ?? []
                    withAnimation(AppModel.ui) { backdrops = found }
                }
            }
        }
    }
}

extension EpisodesRow {
    /// Stand-in artwork: the show's backdrops, then frames from a quarter, half and
    /// three quarters of the way through each of its videos.
    private var pool: [String] {
        (backdrops ?? []) + videoKeys.prefix(4).flatMap { key in (1...3).map { "https://i.ytimg.com/vi/\(key)/hq\($0).jpg" } }
    }

    /// A different image for each episode in turn, so neighbors don't repeat. With
    /// fewer than three to rotate through, numbered cards look better than repeats.
    fileprivate func fallback(for ep: TMDBEpisode) -> String? {
        guard ep.stillURL == nil, backdrops != nil else { return nil }
        let all = pool
        guard all.count >= 3 else { return nil }
        return all[(ep.number - 1 + (ep.season - 1) * 3) % all.count]
    }
}

private struct EpisodeCard: View {
    let episode: TMDBEpisode
    let title: Title?
    let seasonLength: Int
    var fallback: String? = nil
    var tint: Color = Color(white: 0.2)
    @State private var hovering = false

    private var watched: Bool { title?.hasWatched(season: episode.season, episode: episode.number) ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.black
                .frame(width: 280, height: 158)
                .overlay {
                    if let still = episode.stillURL {
                        RemoteImage(still, maxPixel: 600).aspectRatio(contentMode: .fill)
                    } else if let fallback {
                        // The show's artwork, slightly dimmed so it reads as a stand-in.
                        // YouTube frames are 4:3 with letterbox bars; a 4:3 box centered on
                        // the card crops the bars away.
                        RemoteImage(fallback, maxPixel: 800).aspectRatio(contentMode: .fill)
                            .frame(width: 280, height: fallback.contains("ytimg") ? 210 : 158)
                            .overlay(Color.black.opacity(0.2))
                    } else {
                        // No artwork at all: the page's color with the episode number.
                        LinearGradient(colors: [tint.opacity(0.9), tint.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            .overlay(alignment: .bottomLeading) {
                                Text("\(episode.number)")
                                    .font(.system(size: 64, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .padding(.horizontal, 16).padding(.bottom, 6)
                            }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if title != nil, episode.hasAired { checkButton.padding(8) }
                }
                .overlay(alignment: .bottomLeading) {
                    if !episode.hasAired, let d = episode.airDate {
                        Text("Airs \(d.formatted(.dateTime.month(.abbreviated).day()))")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(8)
                    }
                }
                .opacity(episode.hasAired ? 1 : 0.6)
            Text("\(episode.number). \(episode.name)")
                .font(.callout.weight(.semibold))
                .lineLimit(1)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
            if !episode.overview.isEmpty {
                Text(episode.overview)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: 280, alignment: .leading)
        .modifier(HoverIf(on: !ScrollActivity.shared.isScrolling, hovering: $hovering))
    }

    private var detail: String {
        var parts: [String] = []
        if let d = episode.airDate { parts.append(d.formatted(.dateTime.month(.abbreviated).day().year())) }
        if let m = episode.runtime, m > 0 { parts.append("\(m)m") }
        return parts.joined(separator: " · ")
    }

    /// Filled when watched. Clicking an unwatched episode marks everything up to
    /// it; clicking the last watched one steps back to the episode before.
    private var checkButton: some View {
        Button {
            guard let t = title else { return }
            withAnimation(AppModel.ui) {
                if watched {
                    t.markWatched(throughSeason: episode.season, episode: episode.number - 1, seasonLength: seasonLength)
                } else {
                    t.markWatched(throughSeason: episode.season, episode: episode.number, seasonLength: seasonLength)
                }
            }
        } label: {
            // Watched: a filled accent check. Not watched: an empty ring on a
            // dark disc, so it never reads as a check on a bright still.
            Image(systemName: watched ? "checkmark.circle.fill" : "circle")
                .font(.title2.weight(watched ? .regular : .semibold))
                .symbolRenderingMode(watched ? .palette : .monochrome)
                .foregroundStyle(Color.white, Color.accentColor)
                .background(Circle().fill(.black.opacity(watched ? 0 : 0.35)).padding(2))
                .contentTransition(.symbolEffect(.replace))
                .opacity(watched || hovering ? 1 : 0.8)
        }
        .buttonStyle(.plain)
        .help(watched ? "Mark as not watched" : "Mark watched (and every episode before it)")
        .accessibilityLabel(watched ? "Watched" : "Mark watched")
    }
}

// MARK: More Like This

struct SimilarCard: View {
    let result: TMDBResult
    let open: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 6) {
                PosterImage(url: result.posterURL?.tmdbSize("w342"), title: result.title, cornerRadius: 10, maxPixel: 500)
                    .frame(width: 150)
                    // A fixed shadow: animating its blur redraws it every frame.
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                    .scaleEffect(hovering && !reduceMotion ? 1.03 : 1)
                Text(result.title).font(.callout.weight(.semibold)).lineLimit(1)
                Text([result.isTV ? "Series" : "Movie", result.year.map(String.init)].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 150, alignment: .leading)
        }
        .buttonStyle(.plain)
        .modifier(HoverIf(on: !ScrollActivity.shared.isScrolling, hovering: $hovering))
        .help("Open “\(result.title)”")
    }
}
