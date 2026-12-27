import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import AppKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Query(sort: \Title.addedAt, order: .reverse) private var titles: [Title]
    @AppStorage("appearance") private var appearance: AppearanceMode = .system
    @State private var dropTargeted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFocused: Bool
    @Environment(\.openSettings) private var openSettings
    @Environment(\.undoManager) private var undoManager
    /// Whether the sidebar is hidden, remembered between launches.
    @AppStorage("sidebarCollapsed") private var sidebarCollapsed = false
    @State private var columns: NavigationSplitViewVisibility = UserDefaults.standard.bool(forKey: "sidebarCollapsed") ? .detailOnly : .all

    /// First run: the welcome flow, for people who haven't connected TMDB yet.
    @AppStorage("onboarded") private var onboarded = false
    @State private var showOnboarding: Bool = {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "BLOnboarding") { return true }
        #endif
        return !UserDefaults.standard.bool(forKey: "onboarded") && (Keychain.get("tmdb") ?? "").isEmpty
    }()

    var body: some View {
        ZStack {
            if showOnboarding {
                OnboardingView(finish: finishOnboarding, startPage: Self.debugOnboardingPage)
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
                    .zIndex(1)
            } else {
                library
                    .transition(.opacity)
            }
        }
        .onAppear {
            // Anyone who already has a key has set the app up; don't show them the welcome.
            if !onboarded && model.hasTMDB && !showOnboarding { onboarded = true }
        }
        .onChange(of: appearance, initial: true) { appearance.apply() }
        .onChange(of: model.welcomeRequested, initial: true) {
            guard model.welcomeRequested else { return }
            model.welcomeRequested = false
            withAnimation(.easeInOut(duration: 0.4)) { showOnboarding = true }
        }
    }

    private static var debugOnboardingPage: Int {
        #if DEBUG
        return UserDefaults.standard.integer(forKey: "BLOnboardingPage")
        #else
        return 0
        #endif
    }

    private func finishOnboarding(_ next: OnboardingView.Finish) {
        onboarded = true
        withAnimation(.spring(response: 0.6, dampingFraction: 1)) { showOnboarding = false }
        if next == .addScreenshots {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { model.openAdd() }
        }
    }

    private var library: some View {
        @Bindable var model = model
        let covered = model.addPresented || model.detail != nil
        return NavigationSplitView(columnVisibility: $columns) {
            Sidebar(titles: titles)
                .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            ZStack {
                Group {
                    if !model.hasTMDB {
                        SetupView()
                    } else if model.selection == .forYou {
                        ForYouView(titles: titles)
                    } else if model.selection == .updates {
                        UpdatesView(titles: titles)
                    } else if model.selection == .review {
                        YearInReviewView(titles: titles)
                    } else {
                        LibraryView(filter: model.selection ?? .status(.want), titles: titles)
                    }
                }
                // Push the library back while a page is on top of it, for depth.
                .scaleEffect(covered && !reduceMotion ? 0.94 : 1)
                .opacity(covered ? 0 : 1)
                .allowsHitTesting(!covered)

                if model.addPresented {
                    AddView()
                        .scaleEffect(model.detail == nil || reduceMotion ? 1 : 0.94)
                        .opacity(model.detail == nil ? 1 : 0)
                        .allowsHitTesting(model.detail == nil)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.6, anchor: .topTrailing).combined(with: .opacity))
                        .zIndex(1)
                }

                if let item = model.detail {
                    DetailPage(item: item, titles: titles)
                        // A new title (from More Like This) gets a fresh page.
                        .id(item)
                        // Zooms from the poster you clicked; a plain fade with Reduce Motion.
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .scale(scale: 0.35, anchor: model.detailAnchor).combined(with: .opacity),
                            removal: .scale(scale: 0.35, anchor: model.detailAnchor).combined(with: .opacity)))
                        .zIndex(2)
                }
            }
            .coordinateSpace(.named("detailArea"))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { DetailArea.frame = $0; DetailArea.size = $0.size }
            .overlay { if dropTargeted { DropOverlay().transition(.opacity.combined(with: .scale(scale: 1.02))) } }
            .animation(AppModel.ui, value: dropTargeted)
            // One search field: filters the library, or finds new titles on the Add page.
            .searchable(text: model.addPresented ? $model.titleSearch : $model.librarySearch,
                        placement: .toolbar,
                        prompt: model.addPresented ? "Search Movies and TV Shows" : "Search Library")
            .searchFocused($searchFocused)
        }
        .overlay(alignment: .leading) { if columns == .detailOnly { SidebarPeek(titles: titles) } }
        .onChange(of: columns) { sidebarCollapsed = columns == .detailOnly }
        .onDrop(of: [.fileURL, .image], isTargeted: $dropTargeted) { providers in
            Task { model.enqueue(await ImageUtils.loadImages(from: providers)) }
            return true
        }
        .onChange(of: model.selection) {
            if model.selecting { model.toggleSelecting() }
            if model.detail != nil { model.closeDetail() }
            if model.addPresented { model.closeAdd() }
        }
        .onChange(of: model.focusSearchRequest) { searchFocused = true }
        // macOS puts the toolbar's search field in focus when the window opens, and nothing in the
        // page takes focus from it when clicked. Start unfocused, and let a click elsewhere end typing.
        .onAppear {
            SearchFocus.installReleaser()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                searchFocused = false
                SearchFocus.release(in: NSApp.keyWindow)
            }
        }
        .onChange(of: model.librarySearch) { _, text in
            // Searching from For You searches the whole library.
            if model.selection == .forYou && !text.isEmpty { model.selection = .all }
        }
        .onChange(of: titles.map(\.tmdbID), initial: true) {
            model.libraryKeys = Set(titles.map { "\($0.mediaType):\($0.tmdbID)" })
        }
        // Edit ▸ Undo (⌘Z) for adding, removing and changing titles, through the window's undo manager.
        .onChange(of: undoManager, initial: true) { context.undoManager = undoManager }
        .task {
            // Agents (MCP) edit the same data as this window, so changes show up here at once.
            MCPServer.shared.attach(model: model, context: context)
            AlertCenter.shared.attach(model: model, context: context)
            LegacyImport.runIfNeeded(model: model, context: context)
            ScrollBenchmark.runIfRequested()
            // Recompute stored platforms once after matching rules change (v2: exact provider names).
            // Shows marked Watched before season tracking existed: count every season they had then.
            if UserDefaults.standard.integer(forKey: "seasonsVersion") < 1 {
                for t in titles where t.isTV && t.status == .watched && t.seasonsWatched == 0 { t.seasonsWatched = t.seasons ?? 0 }
                UserDefaults.standard.set(1, forKey: "seasonsVersion")
            }
            if UserDefaults.standard.integer(forKey: "platformsVersion") < 2 {
                for t in titles where t.providersData != nil { t.providers = t.providers }
                UserDefaults.standard.set(2, forKey: "platformsVersion")
            }
            #if DEBUG
            if let s = UserDefaults.standard.string(forKey: "BLOpenDetail"), let i = Int(s), titles.indices.contains(i) {
                try? await Task.sleep(for: .seconds(1))
                model.openDetail(.title(titles[i].persistentModelID))
            }
            if UserDefaults.standard.string(forKey: "BLSelect") == "forYou" { model.selection = .forYou }
            if UserDefaults.standard.string(forKey: "BLSelect") == "review" { model.selection = .review }
            if UserDefaults.standard.string(forKey: "BLSelect") == "updates" { model.selection = .updates }
            if let name = UserDefaults.standard.string(forKey: "BLOpenTitle"), let t = titles.first(where: { $0.name == name }) {
                try? await Task.sleep(for: .seconds(1))
                model.openDetail(.title(t.persistentModelID))
            }
            StallTest.runIfRequested(model: model, context: context)
            // -BLImportTest "<file>,<file>" -BLImportReport <path>: run an import, write the result, quit.
            if let files = UserDefaults.standard.string(forKey: "BLImportTest") {
                let entries = ExternalImport.entries(from: files.split(separator: ",").map { URL(fileURLWithPath: String($0)) })
                let summary = await ExternalImport.run(entries, model: model, context: context) { _, _ in }
                let detail = entries.map { "\($0.title) (\($0.year.map(String.init) ?? "-")) watched=\($0.watched) stars=\($0.stars)" }.sorted().joined(separator: "\n")
                try? "\(summary.text) notFound=\(summary.notFound)\n\(detail)".write(toFile: UserDefaults.standard.string(forKey: "BLImportReport") ?? "/dev/null", atomically: true, encoding: .utf8)
                NSApp.terminate(nil)
            }
            if UserDefaults.standard.bool(forKey: "BLOpenSettings") {
                try? await Task.sleep(for: .seconds(1))
                openSettings()
            }
            if UserDefaults.standard.bool(forKey: "BLOpenAdd") {
                try? await Task.sleep(for: .seconds(1))
                model.openAdd()
            }
            #endif
        }
    }
}

/// Size of the content area, used to turn a click location into a zoom anchor.
enum DetailArea {
    @MainActor static var size: CGSize = CGSize(width: 1, height: 1)
    /// Content area's frame in window coordinates (top-left origin).
    @MainActor static var frame: CGRect = .zero

    @MainActor static func anchor(for point: CGPoint) -> UnitPoint {
        UnitPoint(x: point.x / max(size.width, 1), y: point.y / max(size.height, 1))
    }

    /// Where the current mouse click happened, as a zoom anchor. Keyboard activation opens from the center.
    @MainActor static func anchorForCurrentClick() -> UnitPoint {
        guard let event = NSApp.currentEvent,
              [.leftMouseUp, .leftMouseDown].contains(event.type),
              let content = event.window?.contentView, frame.width > 0 else { return .center }
        let p = event.locationInWindow   // bottom-left origin
        let point = CGPoint(x: p.x - frame.minX, y: (content.bounds.height - p.y) - frame.minY)
        return UnitPoint(x: min(max(point.x / frame.width, 0), 1), y: min(max(point.y / frame.height, 0), 1))
    }
}

struct DropOverlay: View {
    @State private var pulse = false
    var body: some View {
        RoundedRectangle(cornerRadius: 18)
            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.accentColor.opacity(0.08)))
            .overlay {
                Label("Drop screenshots to add them", systemImage: "photo.on.rectangle.angled")
                    .font(.title2.weight(.semibold))
                    .symbolEffect(.bounce, options: .repeating.speed(0.6), value: pulse)
                    .padding(.horizontal, 22).padding(.vertical, 14)
                    .background(.regularMaterial, in: Capsule())
            }
            .padding(14)
            .allowsHitTesting(false)
            .onAppear { pulse = true }
    }
}

/// Every number in the sidebar, from one pass over the library.
struct LibraryCounts {
    var status: [WatchStatus: Int] = [:]
    var platform: [Platform: Int] = [:]
    var list: [String: Int] = [:]

    init(_ titles: [Title]) {
        for t in titles {
            for s in WatchStatus.allCases where t.isIn(s) { status[s, default: 0] += 1 }
            for p in t.allPlatforms { platform[p, default: 0] += 1 }
            for id in Set(t.listIDs) { list[id, default: 0] += 1 }
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    let titles: [Title]
    /// The copy that slides out while the real sidebar is hidden.
    var floating = false
    @State private var lists = ListsStore.shared
    @State private var creating = false
    @State private var renaming: ListsStore.List?
    @State private var deleting: ListsStore.List?
    @State private var draftName = ""

    var body: some View {
        @Bindable var model = model
        let counts = LibraryCounts(titles)
        let platforms = Platform.allCases.filter { counts.platform[$0] != nil }
        List(selection: $model.selection) {
            Label("For You", systemImage: "sparkles")
                .tag(SidebarItem.forYou)
            Label("Updates", systemImage: "bell")
                .badge(UpdatesStore.shared.unreadCount)
                .tag(SidebarItem.updates)
            Label("Year in Review", systemImage: "calendar.badge.checkmark")
                .tag(SidebarItem.review)

            Section("Library") {
                ForEach(WatchStatus.allCases) { s in
                    Label(s.label, systemImage: s.symbol)
                        .badge(counts.status[s] ?? 0)
                        .tag(SidebarItem.status(s))
                }
                Label("All Titles", systemImage: "square.grid.2x2")
                    .badge(titles.count)
                    .tag(SidebarItem.all)
            }

            Section {
                ForEach(lists.lists) { list in
                    Label(list.name, systemImage: list.symbol)
                        .badge(counts.list[list.id] ?? 0)
                        .tag(SidebarItem.list(list.id))
                        .contextMenu {
                            Button("Rename…") { renaming = list; draftName = list.name }
                            Button("Delete List…", role: .destructive) { deleting = list }
                        }
                }
                .onMove { lists.move(from: $0, to: $1) }
                Button {
                    draftName = ""; creating = true
                } label: {
                    Label("New List", systemImage: "plus")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Make a list of your own, like “Date Night” or “Best of 2026”")
            } header: { Text("My Lists") }

            if !platforms.isEmpty {
                Section("Platforms") {
                    ForEach(platforms) { p in
                        Label { Text(p.rawValue) } icon: { PlatformLogo(platform: p, size: 18) }
                            .badge(counts.platform[p] ?? 0)
                            .tag(SidebarItem.platform(p))
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .alert("New List", isPresented: $creating) {
            TextField("Name", text: $draftName)
            Button("Create") {
                let list = lists.create(draftName)
                model.selection = .list(list.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Add titles to it from a title’s page, or by right-clicking a poster.") }
        .alert("Rename List", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $draftName)
            Button("Rename") { if let r = renaming { lists.rename(r.id, to: draftName) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("Delete “\(deleting?.name ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete List", role: .destructive) {
                if let d = deleting {
                    if model.selection == .list(d.id) { model.selection = .status(.want) }
                    lists.delete(d.id, from: titles)
                }
                deleting = nil
            }
        } message: { Text("The titles stay in your library.") }
        // "New List…" from a poster's menu or from Select mode. Only the real sidebar asks, never both.
        .alert("New List", isPresented: Binding(get: { !floating && (model.newListFor != nil || model.newListForSelection) },
                                                set: { if !$0 { model.newListFor = nil; model.newListForSelection = false } })) {
            TextField("Name", text: $draftName)
            Button("Create") {
                let list = lists.create(draftName)
                for t in titles where t.persistentModelID == model.newListFor
                    || (model.newListForSelection && model.selectedTitles.contains(t.persistentModelID)) {
                    if !t.isInList(list.id) { t.listIDs.append(list.id) }
                }
                draftName = ""; model.newListFor = nil; model.newListForSelection = false
            }
            Button("Cancel", role: .cancel) { draftName = ""; model.newListFor = nil; model.newListForSelection = false }
        }
    }
}

struct SetupView: View {
    var body: some View {
        ContentUnavailableView {
            Label("Welcome to Binge Library", systemImage: "play.rectangle.on.rectangle")
        } description: {
            Text("Add your free TMDB key in Settings to get posters, summaries and where to watch.")
        } actions: {
            SettingsLink { Text("Open Settings…") }
                .buttonStyle(.borderedProminent)
        }
    }
}


/// Ends typing in the toolbar search field when you click anywhere that isn't a text field.
@MainActor
enum SearchFocus {
    private static var monitor: Any?

    static func installReleaser() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            guard let window = event.window, isSearching(window) else { return event }
            // The whole window, toolbar included, so clicks in the search field itself are kept.
            let root = window.contentView?.superview ?? window.contentView
            var view = root?.hitTest(event.locationInWindow)
            while let v = view {
                if v is NSTextField || v is NSTextView { return event }
                view = v.superview
            }
            window.makeFirstResponder(nil)
            return event
        }
    }

    static func release(in window: NSWindow?) {
        guard let window, isSearching(window) else { return }
        window.makeFirstResponder(nil)
    }

    /// True while the search field is the one being typed in.
    private static func isSearching(_ window: NSWindow) -> Bool {
        guard let editor = window.firstResponder as? NSTextView, editor.isFieldEditor else { return false }
        return editor.delegate is NSSearchField
    }
}
