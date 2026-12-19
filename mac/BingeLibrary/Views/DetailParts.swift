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

    var body: some View {
        FlowLayout(spacing: 28) {
            ForEach(facts) { f in
                VStack(alignment: .leading, spacing: 3) {
                    Label(f.label, systemImage: f.symbol)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text(f.value).font(.headline)
                        if let s = f.suffix { Text(s).font(.caption).foregroundStyle(.secondary) }
                    }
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

    var body: some View {
        if let next = title.nextEpisodeToWatch ?? firstEpisode {
            HStack(spacing: 12) {
                Text("Next Episode").font(.headline)
                Text("S\(next.season) E\(next.episode)")
                    .font(.headline.monospacedDigit())
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.quaternary, in: Capsule())
                if let length = seasonLengths[next.season], length > 0 {
                    Text("of \(length)").font(.callout).foregroundStyle(.secondary)
                }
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
                ZStack {
                    RemoteImage(video.thumbnailURL, maxPixel: 600)
                        .aspectRatio(16 / 9, contentMode: .fill)
                    Image(systemName: "play.fill")
                        .font(.title3)
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                        .environment(\.colorScheme, .dark)
                        .opacity(hovering ? 1 : 0.85)
                }
                .frame(width: 256, height: 144)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .scaleEffect(hovering && !reduceMotion ? 1.03 : 1)
                Text(video.name).font(.callout.weight(.semibold)).lineLimit(1).frame(width: 256, alignment: .leading)
                Text(video.kind + (video.date.map { " · " + $0.formatted(.dateTime.month(.abbreviated).day().year()) } ?? ""))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(AppModel.ui) { hovering = h } }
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
