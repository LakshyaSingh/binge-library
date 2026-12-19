import Foundation

/// Critic and audience scores (IMDb, Rotten Tomatoes, Metacritic) from the OMDb API.
/// Optional: it needs a free key from omdbapi.com, entered in Settings ▸ Services.
struct OMDbClient {
    let key: String

    struct Score: Hashable {
        var source: String   // "IMDb", "Rotten Tomatoes", "Metacritic"
        var value: String    // "8.1", "89%", "66"
        var scale: String?   // "/10", "/100", or nil for a percentage
    }

    private struct Response: Decodable {
        var Response: String?
        var Ratings: [Rating]?
        struct Rating: Decodable { var Source: String; var Value: String }
    }

    /// Scores for an IMDb id ("tt1234567"). Cached for the session; empty when OMDb has none.
    func scores(imdbID: String) async -> [Score] {
        if let cached = await ScoreCache.shared.get(imdbID) { return cached }
        var comps = URLComponents(string: "https://www.omdbapi.com/")!
        comps.queryItems = [URLQueryItem(name: "i", value: imdbID), URLQueryItem(name: "apikey", value: key)]
        guard let url = comps.url,
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let decoded = try? JSONDecoder().decode(Response.self, from: data),
              decoded.Response == "True" else { return [] }
        let out: [Score] = (decoded.Ratings ?? []).compactMap { r in
            switch r.Source {
            case "Internet Movie Database":
                return Score(source: "IMDb", value: String(r.Value.split(separator: "/").first ?? ""), scale: "/10")
            case "Rotten Tomatoes":
                return Score(source: "Rotten Tomatoes", value: r.Value, scale: nil)
            case "Metacritic":
                return Score(source: "Metacritic", value: String(r.Value.split(separator: "/").first ?? ""), scale: "/100")
            default:
                return nil
            }
        }
        await ScoreCache.shared.set(imdbID, out)
        return out
    }
}

private actor ScoreCache {
    static let shared = ScoreCache()
    private var store: [String: [OMDbClient.Score]] = [:]
    func get(_ id: String) -> [OMDbClient.Score]? { store[id] }
    func set(_ id: String, _ scores: [OMDbClient.Score]) { store[id] = scores }
}
