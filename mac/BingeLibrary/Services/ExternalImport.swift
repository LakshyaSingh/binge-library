import Foundation
import SwiftData

/// Imports a watch history or watchlist exported from Letterboxd, IMDb or Trakt.
///
/// - Letterboxd (Settings ▸ Import & Export ▸ Export your data): watched.csv, watchlist.csv,
///   ratings.csv, diary.csv. Columns: Name, Year, Rating (0.5–5).
/// - IMDb (Your ratings / Your watchlist ▸ Export): Const (tt…), Title, Year, Title Type, Your Rating (1–10).
/// - Trakt (Settings ▸ Data ▸ Export): JSON files whose items carry `movie` or `show` with TMDB ids.
/// - Any other CSV with a Title or Name column (and optionally Year) works too.
///
/// Files named like a watchlist become Up Next; everything else is marked Watched. Ratings become stars.
@MainActor
enum ExternalImport {
    struct Entry: Sendable {
        var title: String
        var year: Int?
        var type: String?          // "movie" / "tv" when the export says
        var imdbID: String?
        var tmdbID: Int?
        var watched: Bool
        var stars: Int             // 0 = no rating
    }

    struct Summary {
        var added = 0
        var updated = 0
        var notFound: [String] = []
        var text: String {
            var parts: [String] = []
            parts.append(added == 1 ? "Added 1 title" : "Added \(added) titles")
            if updated > 0 { parts.append("updated \(updated)") }
            if !notFound.isEmpty { parts.append("couldn’t find \(notFound.count)") }
            return parts.joined(separator: ", ") + "."
        }
    }

    // MARK: Reading files

    static func entries(from urls: [URL]) -> [Entry] {
        var out: [Entry] = []
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { continue }
            let name = url.lastPathComponent.lowercased()
            let watchlist = name.contains("watchlist")
            if url.pathExtension.lowercased() == "json" {
                out += trakt(data, watchlist: watchlist, ratings: name.contains("rating"))
            } else {
                out += csv(String(decoding: data, as: UTF8.self), watchlist: watchlist)
            }
        }
        // One entry per title; a watched entry or a rating wins over a watchlist one.
        var merged: [String: Entry] = [:]
        for e in out {
            let key = e.tmdbID.map { "tmdb\($0)" } ?? e.imdbID ?? "\(e.title.lowercased())|\(e.year ?? 0)"
            if var existing = merged[key] {
                existing.watched = existing.watched || e.watched
                existing.stars = max(existing.stars, e.stars)
                merged[key] = existing
            } else {
                merged[key] = e
            }
        }
        return Array(merged.values)
    }

    private static func csv(_ text: String, watchlist: Bool) -> [Entry] {
        let rows = parseCSV(text)
        guard let header = rows.first?.map({ $0.trimmingCharacters(in: .whitespaces).lowercased() }) else { return [] }
        func col(_ names: String...) -> Int? { names.lazy.compactMap { header.firstIndex(of: $0) }.first }
        guard let titleCol = col("name", "title", "original title") else { return [] }
        let yearCol = col("year")
        let imdbCol = col("const", "imdb id", "imdb_id", "imdbid")
        let typeCol = col("title type", "type")
        let letterboxdRating = header.contains("letterboxd uri") ? col("rating") : nil
        let imdbRating = col("your rating")
        // An IMDb watchlist export has no "Your Rating"; a ratings export does.
        let isIMDbWatchlist = imdbCol != nil && imdbRating == nil && header.contains("const")
        return rows.dropFirst().compactMap { row in
            func value(_ i: Int?) -> String? {
                guard let i, i < row.count else { return nil }
                let v = row[i].trimmingCharacters(in: .whitespacesAndNewlines)
                return v.isEmpty ? nil : v
            }
            guard let title = value(titleCol) else { return nil }
            var stars = 0
            if let r = value(letterboxdRating).flatMap(Double.init) { stars = Int((r).rounded()) }
            if let r = value(imdbRating).flatMap(Double.init) { stars = Int((r / 2).rounded()) }
            let rawType = value(typeCol)?.lowercased() ?? ""
            let type: String? = rawType.contains("tv") || rawType.contains("series") || rawType == "show" ? "tv"
                : rawType.contains("movie") || rawType == "film" ? "movie" : nil
            return Entry(title: title, year: value(yearCol).flatMap { Int($0.prefix(4)) }, type: type,
                         imdbID: value(imdbCol).flatMap { $0.hasPrefix("tt") ? $0 : nil }, tmdbID: nil,
                         watched: !(watchlist || isIMDbWatchlist), stars: min(max(stars, 0), 5))
        }
    }

    private static func trakt(_ data: Data, watchlist: Bool, ratings: Bool) -> [Entry] {
        guard let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return items.compactMap { item in
            let isShow = item["show"] != nil
            guard let media = (item["movie"] ?? item["show"]) as? [String: Any],
                  let title = media["title"] as? String else { return nil }
            let ids = media["ids"] as? [String: Any]
            let rating = (item["rating"] as? Int) ?? 0
            return Entry(title: title, year: media["year"] as? Int, type: isShow ? "tv" : "movie",
                         imdbID: ids?["imdb"] as? String, tmdbID: ids?["tmdb"] as? Int,
                         watched: !watchlist, stars: ratings ? min(max(Int((Double(rating) / 2).rounded()), 0), 5) : 0)
        }
    }

    /// RFC 4180-ish CSV: quoted fields, doubled quotes, commas and newlines inside quotes.
    static func parseCSV(_ text: String) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
        var chars = Array(text.replacingOccurrences(of: "\r\n", with: "\n")).makeIterator()
        var pending: Character? = nil
        while let c = pending ?? chars.next() {
            pending = nil
            if quoted {
                if c == "\"" {
                    if let next = chars.next() {
                        if next == "\"" { field.append("\"") } else { quoted = false; pending = next }
                    } else { quoted = false }
                } else { field.append(c) }
            } else {
                switch c {
                case "\"": quoted = true
                case ",": row.append(field); field = ""
                case "\n": row.append(field); rows.append(row); row = []; field = ""
                default: field.append(c)
                }
            }
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows.filter { !($0.count == 1 && $0[0].isEmpty) }
    }

    // MARK: Adding

    /// How many titles are looked up at once. Nearly all of an import is waiting on the network.
    private static let lookups = 16

    private enum Lookup: Sendable {
        case found(type: String, id: Int, details: TMDBDetails?)   // no details: it was already in the library
        case notFound
    }

    /// Finds each entry on TMDB and adds it (or updates it if it's already in the library).
    ///
    /// Lookups run side by side, but titles are added strictly in the order given, so Recently Added
    /// and entries that turn out to be the same title come out as if they were done one by one.
    static func run(_ entries: [Entry], model: AppModel, context: ModelContext,
                    progress: @escaping (Int, Int) -> Void) async -> Summary {
        var summary = Summary()
        let tmdb = model.tmdb
        let library = Set(((try? context.fetch(FetchDescriptor<Title>())) ?? []).map { "\($0.mediaType):\($0.tmdbID)" })
        var waiting: [Int: Lookup] = [:]
        var applied = 0, done = 0, next = 0
        progress(0, entries.count)

        await withTaskGroup(of: (Int, Lookup).self) { group in
            func launch() {
                guard next < entries.count else { return }
                let i = next, e = entries[i]
                next += 1
                group.addTask { (i, await lookup(e, library: library, tmdb: tmdb)) }
            }
            for _ in 0..<min(lookups, entries.count) { launch() }
            while let (i, result) = await group.next() {
                waiting[i] = result
                done += 1
                progress(done, entries.count)
                launch()
                while let ready = waiting.removeValue(forKey: applied) {
                    let e = entries[applied]
                    applied += 1
                    guard case .found(let type, let id, let details) = ready,
                          let outcome = try? await model.add(type: type, id: id, details: details, source: "import", context: context) else {
                        summary.notFound.append(e.title)
                        continue
                    }
                    let t: Title
                    switch outcome {
                    case .added(let added): t = added; summary.added += 1
                    case .alreadyInLibrary(let existing): t = existing; summary.updated += 1
                    }
                    if e.watched && t.status != .watched { t.status = .watched }
                    if e.stars > 0 && t.stars == 0 { t.stars = e.stars }
                    if applied % 25 == 0 { try? context.save() }
                }
            }
        }
        try? context.save()
        return summary
    }

    /// The network half of adding one entry: which title it is and, if it's new, its details.
    nonisolated private static func lookup(_ e: Entry, library: Set<String>, tmdb: TMDBClient) async -> Lookup {
        // Trakt exports carry TMDB ids, so the details are the only request needed.
        if let id = e.tmdbID, let type = e.type {
            if library.contains("\(type):\(id)") { return .found(type: type, id: id, details: nil) }
            if let d = try? await tmdb.details(type: type, id: id) { return .found(type: type, id: id, details: d) }
        }
        guard let match = await resolve(e, tmdb: tmdb) else { return .notFound }
        let type = match.mediaType, id = match.tmdbID
        if library.contains(match.id) { return .found(type: type, id: id, details: nil) }
        guard let d = try? await tmdb.details(type: type, id: id) else { return .notFound }
        return .found(type: type, id: id, details: d)
    }

    nonisolated private static func resolve(_ e: Entry, tmdb: TMDBClient) async -> TMDBResult? {
        if let imdb = e.imdbID, let r = try? await tmdb.find(imdbID: imdb) { return r }
        let results = (try? await tmdb.search(e.title, type: e.type ?? "movie", year: e.year)) ?? []
        if let best = results.first(where: { $0.year == e.year }) ?? results.first { return best }
        // Letterboxd is films only, but other CSVs may be shows: try TV when the movie search comes up empty.
        if e.type == nil { return (try? await tmdb.search(e.title, type: "tv", year: e.year))?.first }
        return nil
    }
}
