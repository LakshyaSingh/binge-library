import SwiftUI

/// The one Filter menu in the toolbar: movies or TV, then genre (only genres present, with counts).
struct GenreFilterMenu: View {
    /// Genre.rawValue, or "" for all genres.
    @Binding var selection: String
    let counts: [Genre: Int]
    /// Movies / TV / both, when the page offers it.
    var type: Binding<TypeFilter>? = nil

    private var current: Genre? { Genre(rawValue: selection) }
    private var typeValue: TypeFilter { type?.wrappedValue ?? .all }
    private var isFiltering: Bool { current != nil || typeValue != .all }

    /// "TV Shows · Drama", "Movies", "Drama", or "Filter".
    private var summary: String {
        let parts = [typeValue == .all ? nil : typeValue.rawValue, current?.rawValue].compactMap { $0 }
        return parts.isEmpty ? "Filter" : parts.joined(separator: " · ")
    }

    var body: some View {
        Menu {
            if let type {
                Picker("Show", selection: type.animation(AppModel.motion)) {
                    ForEach(TypeFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.inline)
            }
            Picker("Genre", selection: $selection.animation(AppModel.motion)) {
                Text("All Genres").tag("")
                Divider()
                ForEach(Genre.allCases.filter { (counts[$0] ?? 0) > 0 || $0 == current }) { g in
                    Label("\(g.rawValue) (\(counts[g] ?? 0))", systemImage: g.symbol).tag(g.rawValue)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label(summary, systemImage: isFiltering ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                .labelStyle(.titleAndIcon)
        }
        .help(isFiltering ? "Showing \(summary) only. Click to change." : "Filter by movies, TV shows or genre")
        .accessibilityLabel("Filter, \(isFiltering ? summary : "showing everything")")
    }
}

/// Shown when a genre filter leaves nothing to show.
struct GenreEmptyView: View {
    let genre: Genre
    let clear: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("No \(genre.rawValue) Titles Here", systemImage: genre.symbol)
        } description: {
            Text("Nothing in this list matches \(genre.rawValue).")
        } actions: {
            Button("Show All Genres", action: clear)
        }
    }
}
