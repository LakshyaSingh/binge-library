import SwiftUI

/// Every alert in one place: newly streaming with your subscriptions, new seasons, premieres.
/// Notifications can be dismissed; these stay until you remove them.
struct UpdatesView: View {
    let titles: [Title]
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @AppStorage("settingsTab") private var settingsTab = "general"
    @State private var confirmClear = false
    /// How many updates the list builds. It is a plain VStack (see `list`), so it is capped
    /// and grows on request rather than building all 500 the log can hold at once.
    @State private var shownCount = 100
    @State private var filter: Filter = .all
    @State private var columns = 2
    private var store: UpdatesStore { .shared }
    private var alerts: AlertCenter { .shared }
    private var covered: Bool { model.detail != nil || model.addPresented }

    var body: some View {
        Group {
            if store.items.isEmpty {
                empty
            } else {
                list
            }
        }
        .navigationTitle(covered ? "" : "Updates")
        .navigationSubtitle(covered || store.items.isEmpty ? "" : subtitle)
        .toolbar {
            if !covered {
                if alerts.enabled {
                    ToolbarItem {
                        Button {
                            Task { await alerts.check() }
                        } label: {
                            Label("Check Now", systemImage: "arrow.clockwise")
                        }
                        .disabled(alerts.checking)
                        .help("Look for new seasons and streaming changes now")
                    }
                }
                ToolbarItem {
                    Button {
                        withAnimation(AppModel.motion) { store.markAllRead() }
                    } label: {
                        Label("Mark All as Read", systemImage: "checkmark.circle")
                            .labelStyle(.titleAndIcon)
                    }
                    .disabled(store.unreadCount == 0)
                    .help("Mark all updates as read")
                }
                ToolbarItem {
                    Menu {
                        Button("Clear All Updates…", role: .destructive) { confirmClear = true }
                            .disabled(store.items.isEmpty)
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                    .menuIndicator(.hidden)
                    .help("More")
                }
            }
        }
        .confirmationDialog("Clear all updates?", isPresented: $confirmClear) {
            Button("Clear All Updates", role: .destructive) { withAnimation(AppModel.motion) { store.clear() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes every update from this page. Your library isn’t changed.")
        }
        // Leaving the page counts as having seen what was on it.
        .onDisappear { store.markAllRead() }
    }

    private var subtitle: String {
        store.unreadCount > 0 ? "\(store.unreadCount) unread" : "\(store.items.count) update\(store.items.count == 1 ? "" : "s")"
    }

    // MARK: List

    private enum Filter: String, CaseIterable, Identifiable {
        case all = "All", streaming = "New to Stream", season = "New Seasons", premiere = "Premieres"
        var id: String { rawValue }
        var kind: UpdatesStore.Kind? {
            switch self {
            case .all: nil
            case .streaming: .streaming
            case .season: .season
            case .premiere: .premiere
            }
        }
    }

    private var filtered: [UpdatesStore.Item] {
        guard let k = filter.kind else { return store.items }
        return store.items.filter { $0.kind == k }
    }

    /// The newest unread update (or the newest of all), shown large at the top.
    private var headline: UpdatesStore.Item? {
        guard filter == .all else { return nil }
        return store.items.first { !$0.read } ?? store.items.first
    }

    private var list: some View {
        let byID = titlesByID
        let top = headline
        return ScrollViewReader { reader in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if alerts.checking {
                    HStack(spacing: 10) {
                        ProgressView(value: alerts.progress).frame(maxWidth: 220)
                        Text("Checking your library…").foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 40)
                    .padding(.bottom, 18)
                }
                if let top {
                    HeadlineUpdate(item: top, title: byID[top.titleID]) { open(top) }
                        .padding(.horizontal, 40)
                        .padding(.bottom, 32)
                }
                if filter == .all, !comingUp.isEmpty {
                    ShelfRow(title: "Coming Up") {
                        ForEach(comingUp) { t in
                            ComingUpCard(title: t) { model.openDetail(.title(t.persistentModelID), from: DetailArea.anchorForCurrentClick()) }
                        }
                    }
                    .padding(.bottom, 32)
                }
                filterBar
                    .id("filters")
                    .padding(.horizontal, 40)
                    .padding(.bottom, 8)
                // Built eagerly on purpose: in lazy stacks each card was rebuilt whole every time it
                // scrolled back into view. The list is capped and grows on request instead.
                let groups = sections(excluding: top?.id)
                ForEach(groups, id: \.name) { section in
                    Text(section.name)
                        .font(.title2.bold())
                        .padding(.top, 22)
                        .padding(.bottom, 12)
                        .padding(.horizontal, 40)
                    Grid(horizontalSpacing: 18, verticalSpacing: 18) {
                        ForEach(rows(section.items), id: \.first!.id) { row in
                            GridRow(alignment: .top) {
                                ForEach(row) { item in
                                    UpdateCard(item: item, title: byID[item.titleID]) { open(item) }
                                }
                                ForEach(0..<(columns - row.count), id: \.self) { _ in Color.clear.gridCellUnsizedAxes([.horizontal, .vertical]) }
                            }
                        }
                    }
                    .padding(.horizontal, 40)
                }
                if groups.isEmpty {
                    Text("No \(filter.rawValue.lowercased()) updates.")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 40)
                        .padding(.top, 20)
                }
                if filtered.count > shownCount {
                    Button("Show \(min(100, filtered.count - shownCount)) Older Updates") { shownCount += 100 }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 24)
                }
                Text("Updates stay here after you dismiss a notification. Streaming data from JustWatch via TMDB.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 40)
                    .padding(.top, 28)
                    .id("end")
            }
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        #if DEBUG
        .task {
            if let to = UserDefaults.standard.string(forKey: "BLUpdatesScroll") {
                try? await Task.sleep(for: .seconds(5))
                reader.scrollTo(to == "bottom" ? "end" : "filters", anchor: to == "bottom" ? .bottom : .top)
            }
        }
        #endif
        }
        .onGeometryChange(for: Int.self) { max(1, min(3, Int(($0.size.width - 80 + 18) / (340 + 18)))) } action: { columns = $0 }
        // Cards drop their hover effect mid-scroll, as library posters do.
        .onScrollPhaseChange { _, phase in
            if !ScrollActivity.noHover, ScrollActivity.shared.isScrolling != phase.isScrolling { ScrollActivity.shared.isScrolling = phase.isScrolling }
        }
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ForEach(Filter.allCases) { f in
                let count = f.kind.map { k in store.items.filter { $0.kind == k }.count } ?? store.items.count
                if f == .all || count > 0 {
                    Button {
                        withAnimation(AppModel.ui) { filter = f; shownCount = 100 }
                    } label: {
                        HStack(spacing: 6) {
                            if let k = f.kind { Image(systemName: k.symbol).foregroundStyle(filter == f ? Color.white : k.tint) }
                            Text(f.rawValue)
                            Text("\(count)").monospacedDigit().foregroundStyle(filter == f ? Color.white.opacity(0.8) : Color.secondary)
                        }
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .foregroundStyle(filter == f ? Color.white : Color.primary)
                        .background(Capsule().fill(filter == f ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary)))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(filter == f ? .isSelected : [])
                }
            }
        }
    }

    /// Shows in your library with an episode or season coming in the next 60 days.
    private var comingUp: [Title] {
        titles.filter { t in
            guard t.isTV, let d = t.nextAirDate else { return false }
            return (0...60).contains(AlertCenter.daysUntil(d))
        }
        .sorted { ($0.nextAirDate ?? .distantFuture) < ($1.nextAirDate ?? .distantFuture) }
    }

    /// Library titles by "type:id", built once per update instead of a search per row.
    private var titlesByID: [String: Title] {
        Dictionary(titles.map { ("\($0.mediaType):\($0.tmdbID)", $0) }, uniquingKeysWith: { a, _ in a })
    }

    private struct Section { var name: String; var items: [UpdatesStore.Item] }

    private func sections(excluding id: String?) -> [Section] {
        let cal = Calendar.current
        let weekAgo = cal.date(byAdding: .day, value: -7, to: cal.startOfDay(for: Date())) ?? .distantPast
        var groups: [(String, [UpdatesStore.Item])] = [("Today", []), ("Yesterday", []), ("This Week", []), ("Earlier", [])]
        for item in filtered.prefix(shownCount) where item.id != id {
            let i = cal.isDateInToday(item.date) ? 0 : cal.isDateInYesterday(item.date) ? 1 : item.date >= weekAgo ? 2 : 3
            groups[i].1.append(item)
        }
        return groups.filter { !$0.1.isEmpty }.map { Section(name: $0.0, items: $0.1) }
    }

    /// Splits a section into grid rows of `columns` cards.
    private func rows(_ items: [UpdatesStore.Item]) -> [[UpdatesStore.Item]] {
        stride(from: 0, to: items.count, by: columns).map { Array(items[$0..<min($0 + columns, items.count)]) }
    }

    private func libraryTitle(_ item: UpdatesStore.Item) -> Title? {
        titlesByID[item.titleID]
    }

    private func open(_ item: UpdatesStore.Item) {
        store.setRead(item.id)
        if let t = libraryTitle(item) { model.openDetail(.title(t.persistentModelID), from: DetailArea.anchorForCurrentClick()) }
    }

    // MARK: Empty

    private var empty: some View {
        ContentUnavailableView {
            Label("No Updates Yet", systemImage: "bell")
        } description: {
            Text(alerts.enabled
                 ? "When something on your list starts streaming with a subscription, or a show you follow gets a new season, it shows up here, even if you dismiss the notification."
                 : "Turn on alerts to hear when something on your list starts streaming with a subscription or a show gets a new season. Every alert is kept here.")
        } actions: {
            if alerts.enabled {
                Button(alerts.checking ? "Checking…" : "Check Now") { Task { await alerts.check() } }
                    .disabled(alerts.checking)
            } else {
                Button("Turn On Alerts…") { settingsTab = "alerts"; openSettings() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

// MARK: Cards

extension UpdatesStore.Kind {
    var label: String {
        switch self {
        case .streaming: "New to Stream"
        case .season: "New Season"
        case .premiere: "Premiere"
        case .other: "Update"
        }
    }
}

/// Where an update can be watched, and the exact page there when it's known.
@MainActor
private func serviceLink(_ item: UpdatesStore.Item, _ title: Title?) -> (Platform, URL)? {
    guard let t = title else { return nil }
    let named = Platform.allCases.first { item.headline.contains($0.rawValue) || item.body.contains($0.rawValue) }
    guard let p = named ?? t.watchPlatforms.first else { return nil }
    guard let url = LinkResolver.shared.url(for: p.rawValue, type: t.mediaType, id: t.tmdbID) ?? p.link(for: t.name) else { return nil }
    return (p, url)
}

/// The update's title line and the line under it. Leads with the show's name, unless the
/// headline already says it ("Paradise: Season 3 announced").
private func lines(_ item: UpdatesStore.Item, _ title: Title?) -> (main: String, sub: String?) {
    guard let name = title?.name, !item.headline.localizedCaseInsensitiveContains(name) else { return (item.headline, nil) }
    return (name, item.headline)
}

/// The kind of update as a small colored label.
private struct KindLabel: View {
    let kind: UpdatesStore.Kind
    var body: some View {
        Label(kind.label, systemImage: kind.symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Capsule().fill(kind.tint.opacity(0.85)))
    }
}

/// The open-in-service button, with your own logo for the service if you've added one.
private struct OpenInService: View {
    let platform: Platform
    let url: URL
    var large = false
    var body: some View {
        Button {
            LinkResolver.openInBestApp(url)
        } label: {
            HStack(spacing: 8) {
                if ServiceLogos.added { PlatformLogo(platform: platform, size: large ? 20 : 16) }
                Text("Open in \(platform.rawValue)")
            }
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(platform.tint)
        .controlSize(large ? .large : .regular)
        .help("Open \(platform.rawValue)")
    }
}

/// The menu on each update: read state, Up Next for a new season, show, remove.
private struct UpdateMenu: View {
    let item: UpdatesStore.Item
    let title: Title?
    let show: () -> Void
    var body: some View {
        Menu {
            Button(item.read ? "Mark as Unread" : "Mark as Read") { UpdatesStore.shared.setRead(item.id, !item.read) }
            if let t = title, item.kind != .streaming, t.status == .watched {
                // Keep the seasons already marked; just bring the show back to Up Next.
                Button("Add to Up Next") { withAnimation(AppModel.ui) { t.statusRaw = WatchStatus.want.rawValue } }
            }
            if title != nil { Button("Show Title", action: show) }
            Divider()
            Button("Remove Update", role: .destructive) { withAnimation(AppModel.motion) { UpdatesStore.shared.remove(item.id) } }
        } label: {
            Image(systemName: "ellipsis")
        }
        .menuStyle(.button)
        .buttonBorderShape(.circle)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More")
    }
}

/// The newest update, large: its backdrop tinted to its artwork, with the actions on it.
private struct HeadlineUpdate: View {
    let item: UpdatesStore.Item
    let title: Title?
    let open: () -> Void
    @State private var tint: Color?

    var body: some View {
        let fade = tint ?? Color(white: 0.12)
        ZStack(alignment: .bottomLeading) {
            Color(white: 0.12)
                .overlay {
                    RemoteImage(title?.backdropURL?.tmdbSize("w1280") ?? item.poster, maxPixel: 1600)
                        .aspectRatio(contentMode: .fill)
                }
                .clipped()
                .overlay(LinearGradient(stops: [.init(color: fade.opacity(0.95), location: 0), .init(color: fade.opacity(0.6), location: 0.45),
                                                .init(color: .clear, location: 0.8)],
                                        startPoint: .leading, endPoint: .trailing))
                .overlay(LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom))
            HStack(alignment: .bottom, spacing: 24) {
                PosterImage(url: (item.poster ?? title?.posterURL)?.tmdbSize("w342"), title: title?.name ?? "", cornerRadius: 12, maxPixel: 500)
                    .frame(width: 130)
                    .shadow(color: .black.opacity(0.4), radius: 18, y: 10)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        KindLabel(kind: item.kind)
                        if !item.read { Text("New").font(.caption.weight(.bold)).foregroundStyle(Color.accentColor) }
                        Text(item.date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.white.opacity(0.7))
                    }
                    let l = lines(item, title)
                    Text(l.main)
                        .font(.system(size: 34, weight: .bold)).tracking(-0.6)
                        .lineLimit(2)
                    if let sub = l.sub { Text(sub).font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.95)) }
                    Text(item.body).font(.body).foregroundStyle(.white.opacity(0.8)).lineLimit(2)
                    HStack(spacing: 10) {
                        if let (p, url) = serviceLink(item, title) { OpenInService(platform: p, url: url, large: true) }
                        if title != nil {
                            Button("Show Title", action: open).controlSize(.large).buttonBorderShape(.capsule)
                        }
                        UpdateMenu(item: item, title: title, show: open).controlSize(.large)
                    }
                    .padding(.top, 6)
                }
                .foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            .padding(28)
        }
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .environment(\.colorScheme, .dark)
        .task(id: item.id) {
            if let c = await ArtworkTint.color(for: (item.poster ?? title?.posterURL)?.tmdbSize("w185")) {
                withAnimation(.easeInOut(duration: 0.5)) { tint = c }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// One update: its artwork, what happened, when, and what you can do about it.
private struct UpdateCard: View {
    let item: UpdatesStore.Item
    let title: Title?
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color(white: 0.15)
                .frame(height: 160)
                .overlay {
                    RemoteImage(title?.backdropURL?.tmdbSize("w780") ?? item.poster, maxPixel: 900)
                        .aspectRatio(contentMode: .fill)
                }
                .clipped()
                .overlay(alignment: .topLeading) { KindLabel(kind: item.kind).padding(10) }
                .overlay(alignment: .topTrailing) {
                    if !item.read {
                        Circle().fill(Color.accentColor).frame(width: 10, height: 10)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                            .padding(12)
                            .accessibilityHidden(true)
                    }
                }
            VStack(alignment: .leading, spacing: 5) {
                let l = lines(item, title)
                Text(l.main).font(.title3.weight(.semibold)).lineLimit(2)
                if let sub = l.sub { Text(sub).font(.callout.weight(.medium)) }
                Text(item.body).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                if let progress = title?.seasonProgressText, item.kind != .streaming {
                    Text("You’ve watched \(title?.seasonsWatchedShort ?? ""). \(progress).")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                HStack(spacing: 8) {
                    Text(item.date, format: .relative(presentation: .named))
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    if let (p, url) = serviceLink(item, title) { OpenInService(platform: p, url: url).controlSize(.small) }
                    UpdateMenu(item: item, title: title, show: open).controlSize(.small)
                }
            }
            .padding(14)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, minHeight: 300, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.background.secondary))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        // Unread cards carry the accent edge and full brightness; read ones step back a little.
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(item.read ? AnyShapeStyle(.primary.opacity(hovering ? 0.15 : 0.06)) : AnyShapeStyle(Color.accentColor.opacity(0.9)),
                          lineWidth: item.read ? 1 : 1.5))
        .opacity(item.read ? 0.9 : 1)
        .scaleEffect(hovering ? 1.01 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture { if title != nil { open() } }
        .modifier(HoverIf(on: !ScrollActivity.shared.isScrolling, hovering: $hovering))
        .help(title == nil ? "This title is no longer in your library" : "Open \(title!.name)")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(item.read ? "" : "Unread")
        .accessibilityAction { if title != nil { open() } }
        .contextMenu {
            Button(item.read ? "Mark as Unread" : "Mark as Read") { UpdatesStore.shared.setRead(item.id, !item.read) }
            if title != nil { Button("Show Title") { open() } }
            Divider()
            Button("Remove Update", role: .destructive) { withAnimation(AppModel.motion) { UpdatesStore.shared.remove(item.id) } }
        }
    }
}

/// A show with something coming soon, with a countdown.
private struct ComingUpCard: View {
    let title: Title
    let open: () -> Void
    @State private var hovering = false

    private var countdown: String {
        guard let d = title.nextAirDate else { return "" }
        let days = AlertCenter.daysUntil(d)
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case 2...6: return d.formatted(.dateTime.weekday(.wide))
        default: return "In \(days) days"
        }
    }

    private var what: String {
        guard let s = title.nextSeason, let e = title.nextEpisodeNumber else { return "New episode" }
        if e == 1 { return s == 1 ? "Series premiere" : "Season \(s) premiere" }
        return "S\(s) E\(e)"
    }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 6) {
                Color(white: 0.15)
                    .frame(width: 300, height: 169)
                    .overlay {
                        RemoteImage(title.backdropURL?.tmdbSize("w780") ?? title.posterURL, maxPixel: 900)
                            .aspectRatio(contentMode: .fill)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .bottomLeading) {
                        Text(countdown)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .environment(\.colorScheme, .dark)
                            .padding(10)
                    }
                    .scaleEffect(hovering ? 1.02 : 1)
                Text(title.name).font(.callout.weight(.semibold)).lineLimit(1)
                Text([what, title.nextAirDate?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 300, alignment: .leading)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .modifier(HoverIf(on: !ScrollActivity.shared.isScrolling, hovering: $hovering))
        .help("Open \(title.name)")
    }
}
