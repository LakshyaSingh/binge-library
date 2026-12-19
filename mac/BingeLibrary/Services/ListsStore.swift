import Foundation

/// Your own lists ("Date night", "Best of 2026"). The lists themselves live in a small JSON file
/// next to the library; which titles are in a list is stored on each title (`Title.listIDs`).
@MainActor
@Observable
final class ListsStore {
    static let shared = ListsStore()

    struct List: Codable, Identifiable, Hashable {
        var id: String = UUID().uuidString
        var name: String
        var symbol: String = "list.bullet"
    }

    private(set) var lists: [List] = []

    private static var url: URL {
        URL.applicationSupportDirectory.appending(path: "Binge Library", directoryHint: .isDirectory).appending(path: "lists.json")
    }

    private init() {
        if let data = try? Data(contentsOf: Self.url), let saved = try? JSONDecoder().decode([List].self, from: data) {
            lists = saved
        }
    }

    func list(_ id: String) -> List? { lists.first { $0.id == id } }

    @discardableResult
    func create(_ name: String) -> List {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let list = List(name: trimmed.isEmpty ? "New List" : trimmed)
        lists.append(list)
        save()
        return list
    }

    func rename(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = lists.firstIndex(where: { $0.id == id }) else { return }
        lists[i].name = trimmed
        save()
    }

    /// Deletes the list (titles stay in the library; they just leave the list).
    func delete(_ id: String, from titles: [Title]) {
        lists.removeAll { $0.id == id }
        for t in titles where t.listIDs.contains(id) { t.listIDs.removeAll { $0 == id } }
        save()
    }

    func move(from source: IndexSet, to destination: Int) {
        lists.move(fromOffsets: source, toOffset: destination)
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(lists) else { return }
        try? FileManager.default.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.url, options: .atomic)
    }
}

extension Title {
    func isInList(_ id: String) -> Bool { listIDs.contains(id) }

    func toggleList(_ id: String) {
        if listIDs.contains(id) { listIDs.removeAll { $0 == id } } else { listIDs.append(id) }
    }
}
