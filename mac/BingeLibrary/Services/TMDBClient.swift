import Foundation

struct TMDBResult: Identifiable, Hashable, Codable {
    var tmdbID: Int
    var mediaType: String
    var title: String
    var originalTitle: String
    var year: Int?
    var posterURL: String?
    var overview: String
    var rating: Double?
    var popularity: Double
    /// TMDB genre IDs (search and recommendation results include them; nil in older caches).
    var genreIDs: [Int]? = nil
    var id: String { "\(mediaType):\(tmdbID)" }
    var isTV: Bool { mediaType == "tv" }
}

struct TMDBDetails {
    var tmdbID: Int
    var mediaType: String
    var title: String
    var year: Int?
    var posterURL: String?
    var backdropURL: String?
    var overview: String
    var tagline: String
    var genres: [String]
    var rating: Double?
    var runtime: Int?
    var seasons: Int?
    var providers: WatchProviders
    var region: String
    var trailerKey: String?
    /// Series only: episode count, typical episode length, the next episode to air, and TMDB's status.
    var episodeCount: Int? = nil
    var episodeRuntime: Int? = nil
    var nextEpisode: NextEpisode? = nil
    var showStatus: String? = nil

    struct NextEpisode {
        var airDate: Date
        var season: Int
        var episode: Int
    }
}

/// The extra detail-page material that isn't stored in the library: cast, trailers and clips,
/// certificate, money, origin, credits scenes, season lengths and the IMDb id (for critic scores).
struct TMDBExtras {
    struct Person: Identifiable, Hashable {
        var id: Int
        var name: String
        var character: String
        var photoURL: String?
    }
    struct Video: Identifiable, Hashable {
        var key: String
        var name: String
        var kind: String          // "Trailer", "Teaser", "Clip", "Featurette"…
        var date: Date?
        var id: String { key }
        var thumbnailURL: String { "https://i.ytimg.com/vi/\(key)/hqdefault.jpg" }
    }
    var cast: [Person] = []
    var videos: [Video] = []
    var certificate: String?
    var budget: Int?
    var revenue: Int?
    var origin: String?
    /// "During", "After", "During & After", or nil when TMDB doesn't tag one.
    var creditsScene: String?
    var imdbID: String?
    /// Series: episodes in each season, by season number.
    var seasonLengths: [Int: Int] = [:]
    /// "More Like This": TMDB's recommendations for the title.
    var similar: [TMDBResult] = []
}

/// One episode of a season, for the Episodes row.
struct TMDBEpisode: Identifiable, Hashable {
    var season: Int
    var number: Int
    var name: String
    var overview: String
    var stillURL: String?
    var airDate: Date?
    var runtime: Int?
    var id: String { "\(season)x\(number)" }
    var hasAired: Bool { airDate.map { $0 <= Date() } ?? false }
}

enum TMDBError: LocalizedError {
    case badKey, http(Int, String)
    var errorDescription: String? {
        switch self {
        case .badKey: "TMDB rejected the API key. Check it in Settings."
        case .http(let code, let body): "TMDB error \(code): \(body.prefix(120))"
        }
    }
}

struct TMDBClient {
    let key: String
    var region = "US"

    private static let base = URL(string: "https://api.themoviedb.org/3")!
    private static let img = "https://image.tmdb.org/t/p"

    // MARK: Raw JSON

    private struct Raw: Decodable {
        var id: Int
        var mediaType: String?
        var title: String?
        var name: String?
        var originalTitle: String?
        var originalName: String?
        var releaseDate: String?
        var firstAirDate: String?
        var posterPath: String?
        var backdropPath: String?
        var overview: String?
        var voteAverage: Double?
        var popularity: Double?
        var genres: [Genre]?
        var genreIds: [Int]?
        var runtime: Int?
        var numberOfSeasons: Int?
        var numberOfEpisodes: Int?
        var episodeRunTime: [Int]?
        var nextEpisodeToAir: Episode?
        var lastEpisodeToAir: Episode?
        var status: String?
        var tagline: String?
        var watchProviders: WP?
        var videos: Videos?

        struct Genre: Decodable { var id: Int?; var name: String }
        struct Episode: Decodable { var airDate: String?; var seasonNumber: Int?; var episodeNumber: Int?; var runtime: Int? }
        struct WP: Decodable { var results: [String: Region] }
        struct Region: Decodable {
            var link: String?
            var flatrate: [P]?
            var free: [P]?
            var ads: [P]?
            var rent: [P]?
            var buy: [P]?
        }
        struct P: Decodable { var providerName: String; var logoPath: String? }
        struct Videos: Decodable { var results: [Video] }
        struct Video: Decodable {
            var key: String
            var site: String
            var type: String
            var official: Bool?
            var iso6391: String?
            var size: Int?
        }

        enum CodingKeys: String, CodingKey {
            case id, mediaType, title, name, originalTitle, originalName, releaseDate, firstAirDate
            case posterPath, backdropPath, overview, voteAverage, popularity, genres, genreIds, runtime
            case numberOfSeasons, numberOfEpisodes, episodeRunTime, nextEpisodeToAir, lastEpisodeToAir, status, tagline, videos
            case watchProviders = "watch/providers"
        }
    }

    private struct SearchResponse: Decodable { var results: [Raw] }

    // MARK: Requests

    private func get<T: Decodable>(_ path: String, _ params: [String: String] = [:]) async throws -> T {
        var comps = URLComponents(url: Self.base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        var items = params.filter { !$0.value.isEmpty }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request: URLRequest
        // v4 read-access tokens are long JWTs; v3 keys are 32 hex characters.
        if key.count > 40 {
            comps.queryItems = items
            request = URLRequest(url: comps.url!)
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        } else {
            items.append(URLQueryItem(name: "api_key", value: key))
            comps.queryItems = items
            request = URLRequest(url: comps.url!)
        }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        var (data, response) = try await URLSession.shared.data(for: request)
        // Too many requests at once: wait as long as TMDB asks (at least a second), then try again.
        for attempt in 1...4 {
            guard let http = response as? HTTPURLResponse, http.statusCode == 429 else { break }
            let asked = http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 0
            try await Task.sleep(for: .seconds(min(max(asked, Double(attempt)), 10) + .random(in: 0...0.5)))
            (data, response) = try await URLSession.shared.data(for: request)
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw TMDBError.badKey }
        guard (200..<300).contains(code) else { throw TMDBError.http(code, String(decoding: data, as: UTF8.self)) }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }

    /// "2026-03-14" as a date at noon UTC (so it's the same calendar day in every US time zone).
    static func day(_ s: String) -> Date? {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd HH"
        return f.date(from: s + " 12")
    }

    private static func year(_ date: String?) -> Int? {
        guard let d = date, d.count >= 4 else { return nil }
        return Int(d.prefix(4))
    }

    private func result(_ r: Raw, type hint: String? = nil) -> TMDBResult {
        let type = r.mediaType ?? hint ?? "movie"
        let tv = type == "tv"
        return TMDBResult(
            tmdbID: r.id, mediaType: type,
            title: (tv ? r.name : r.title) ?? r.title ?? r.name ?? "Untitled",
            originalTitle: (tv ? r.originalName : r.originalTitle) ?? "",
            year: Self.year(tv ? r.firstAirDate : r.releaseDate),
            posterURL: r.posterPath.map { "\(Self.img)/w342\($0)" },
            overview: r.overview ?? "",
            rating: r.voteAverage.flatMap { $0 > 0 ? (($0 * 10).rounded() / 10) : nil },
            popularity: r.popularity ?? 0,
            genreIDs: r.genreIds ?? r.genres?.compactMap(\.id))
    }

    func search(_ query: String, type: String? = nil, year: Int? = nil) async throws -> [TMDBResult] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        if let type, type == "movie" || type == "tv" {
            var params = ["query": q, "include_adult": "false"]
            if let year { params[type == "tv" ? "first_air_date_year" : "year"] = String(year) }
            var res: SearchResponse = try await get("search/\(type)", params)
            if res.results.isEmpty, year != nil {
                res = try await get("search/\(type)", ["query": q, "include_adult": "false"])
            }
            return res.results.map { result($0, type: type) }
        }
        let res: SearchResponse = try await get("search/multi", ["query": q, "include_adult": "false"])
        return res.results.filter { $0.mediaType == "movie" || $0.mediaType == "tv" }.map { result($0) }
    }

    func details(type: String, id: Int) async throws -> TMDBDetails {
        let r: Raw = try await get("\(type)/\(id)", ["append_to_response": "watch/providers,videos"])
        let base = result(r, type: type)
        return TMDBDetails(
            tmdbID: id, mediaType: type, title: base.title, year: base.year,
            posterURL: base.posterURL,
            backdropURL: r.backdropPath.map { "\(Self.img)/w1280\($0)" },
            overview: base.overview, tagline: r.tagline ?? "",
            genres: (r.genres ?? []).map(\.name), rating: base.rating,
            runtime: type == "movie" ? r.runtime.flatMap { $0 > 0 ? $0 : nil } : nil,
            seasons: type == "tv" ? r.numberOfSeasons : nil,
            providers: providers(r.watchProviders), region: region,
            trailerKey: Self.bestTrailer(r.videos?.results ?? []),
            episodeCount: type == "tv" ? r.numberOfEpisodes : nil,
            episodeRuntime: type == "tv" ? (r.episodeRunTime?.first ?? r.lastEpisodeToAir?.runtime ?? r.nextEpisodeToAir?.runtime) : nil,
            nextEpisode: type == "tv" ? r.nextEpisodeToAir.flatMap { e in
                guard let d = e.airDate.flatMap(Self.day), let s = e.seasonNumber, let n = e.episodeNumber else { return nil }
                return TMDBDetails.NextEpisode(airDate: d, season: s, episode: n)
            } : nil,
            showStatus: type == "tv" ? r.status : nil)
    }

    private struct ExtrasRaw: Decodable {
        var budget: Int?
        var revenue: Int?
        var imdbId: String?
        var originCountry: [String]?
        var productionCountries: [Country]?
        var credits: Credits?
        var videos: Videos?
        var keywords: Keywords?
        var releaseDates: Results<ReleaseCountry>?
        var contentRatings: Results<Rating>?
        var externalIds: ExternalIds?
        var seasons: [Season]?
        var recommendations: Results<Raw>?

        struct Country: Decodable { var iso31661: String? }
        struct Credits: Decodable { var cast: [Cast]? }
        struct Cast: Decodable { var id: Int; var name: String; var character: String?; var profilePath: String?; var order: Int? }
        struct Videos: Decodable { var results: [Video] }
        struct Video: Decodable { var key: String; var site: String; var type: String; var name: String?; var publishedAt: String?; var official: Bool? }
        struct Keywords: Decodable { var keywords: [Keyword]?; var results: [Keyword]? }
        struct Keyword: Decodable { var name: String }
        struct Results<T: Decodable>: Decodable { var results: [T] }
        struct ReleaseCountry: Decodable { var iso31661: String; var releaseDates: [Release] }
        struct Release: Decodable { var certification: String?; var type: Int? }
        struct Rating: Decodable { var iso31661: String; var rating: String? }
        struct ExternalIds: Decodable { var imdbId: String? }
        struct Season: Decodable { var seasonNumber: Int; var episodeCount: Int? }
    }

    /// Cast, videos, certificate, money, origin, credits scenes, season lengths and IMDb id, in one request.
    func extras(type: String, id: Int) async throws -> TMDBExtras {
        let tv = type == "tv"
        let append = tv ? "credits,videos,keywords,content_ratings,external_ids,recommendations"
                        : "credits,videos,keywords,release_dates,external_ids,recommendations"
        let r: ExtrasRaw = try await get("\(type)/\(id)", ["append_to_response": append])
        var out = TMDBExtras()
        out.cast = (r.credits?.cast ?? []).sorted { ($0.order ?? 999) < ($1.order ?? 999) }.prefix(20).map {
            TMDBExtras.Person(id: $0.id, name: $0.name, character: $0.character ?? "",
                              photoURL: $0.profilePath.map { "\(Self.img)/w185\($0)" })
        }
        let iso = ISO8601DateFormatter()
        let rank = ["Trailer": 0, "Teaser": 1, "Clip": 2, "Featurette": 3, "Behind the Scenes": 4]
        out.videos = (r.videos?.results ?? [])
            .filter { $0.site == "YouTube" && rank[$0.type] != nil }
            .sorted { (rank[$0.type]!, $0.official == true ? 0 : 1) < (rank[$1.type]!, $1.official == true ? 0 : 1) }
            .prefix(10)
            .map { TMDBExtras.Video(key: $0.key, name: $0.name ?? $0.type, kind: $0.type, date: $0.publishedAt.flatMap(iso.date(from:))) }
        if tv {
            out.certificate = r.contentRatings?.results.first { $0.iso31661 == region }?.rating.flatMap { $0.isEmpty ? nil : $0 }
        } else {
            // The theatrical certificate (type 3) if there is one, else any non-empty one for the region.
            let releases = r.releaseDates?.results.first { $0.iso31661 == region }?.releaseDates ?? []
            out.certificate = (releases.first { $0.type == 3 && !($0.certification ?? "").isEmpty }
                ?? releases.first { !($0.certification ?? "").isEmpty })?.certification
        }
        out.budget = r.budget.flatMap { $0 > 0 ? $0 : nil }
        out.revenue = r.revenue.flatMap { $0 > 0 ? $0 : nil }
        let code = r.originCountry?.first ?? r.productionCountries?.first?.iso31661
        out.origin = code.flatMap { Locale.current.localizedString(forRegionCode: $0) }
        let names = Set((r.keywords?.keywords ?? r.keywords?.results ?? []).map { $0.name.lowercased() })
        switch (names.contains("duringcreditsstinger"), names.contains("aftercreditsstinger")) {
        case (true, true): out.creditsScene = "During & After"
        case (true, false): out.creditsScene = "During"
        case (false, true): out.creditsScene = "After"
        default: out.creditsScene = nil
        }
        out.imdbID = r.imdbId ?? r.externalIds?.imdbId
        for s in r.seasons ?? [] where s.seasonNumber > 0 { out.seasonLengths[s.seasonNumber] = s.episodeCount ?? 0 }
        out.similar = (r.recommendations?.results ?? []).prefix(20).map { result($0, type: type) }
            .filter { $0.posterURL != nil }
        return out
    }

    private struct SeasonRaw: Decodable {
        var episodes: [Episode]?
        struct Episode: Decodable {
            var episodeNumber: Int; var name: String?; var overview: String?
            var stillPath: String?; var airDate: String?; var runtime: Int?
        }
    }

    private struct ImagesRaw: Decodable {
        var backdrops: [Image]?
        struct Image: Decodable { var filePath: String }
    }

    /// The title's backdrop images (textless first), for episodes that have no still yet.
    func backdrops(type: String, id: Int) async throws -> [String] {
        let r: ImagesRaw = try await get("\(type)/\(id)/images", ["include_image_language": "null,en"])
        return (r.backdrops ?? []).prefix(12).map { "\(Self.img)/w780\($0.filePath)" }
    }

    /// Every episode of one season, with stills.
    func season(id: Int, number: Int) async throws -> [TMDBEpisode] {
        let r: SeasonRaw = try await get("tv/\(id)/season/\(number)")
        return (r.episodes ?? []).map {
            TMDBEpisode(season: number, number: $0.episodeNumber, name: $0.name ?? "Episode \($0.episodeNumber)",
                        overview: $0.overview ?? "", stillURL: $0.stillPath.map { "\(Self.img)/w400\($0)" },
                        airDate: $0.airDate.flatMap(Self.day), runtime: $0.runtime)
        }
    }

    private struct FindResponse: Decodable { var movieResults: [Raw]; var tvResults: [Raw] }

    /// The TMDB title for an IMDb id ("tt0111161"), for imports from IMDb and Letterboxd.
    func find(imdbID: String) async throws -> TMDBResult? {
        let r: FindResponse = try await get("find/\(imdbID)", ["external_source": "imdb_id"])
        if let m = r.movieResults.first { return result(m, type: "movie") }
        if let t = r.tvResults.first { return result(t, type: "tv") }
        return nil
    }

    /// A title by TMDB id, as a search result (for imports that already carry TMDB ids, like Trakt).
    func lookup(type: String, id: Int) async throws -> TMDBResult {
        let r: Raw = try await get("\(type)/\(id)")
        return result(r, type: type)
    }

    /// Official YouTube trailer if there is one, then any trailer, then a teaser.
    private static func bestTrailer(_ videos: [Raw.Video]) -> String? {
        let yt = videos.filter { $0.site == "YouTube" }
        func score(_ v: Raw.Video) -> Int {
            var s = 0
            if v.type == "Trailer" { s += 100 } else if v.type == "Teaser" { s += 50 } else { return -1 }
            if v.official == true { s += 20 }
            if v.iso6391 == "en" { s += 10 }
            s += (v.size ?? 0) / 360
            return s
        }
        return yt.filter { score($0) >= 0 }.max { score($0) < score($1) }?.key
    }

    func trailerKey(type: String, id: Int) async throws -> String? {
        let res: Raw.Videos = try await get("\(type)/\(id)/videos")
        return Self.bestTrailer(res.results)
    }

    /// TMDB's "people who liked this also liked" list for one title.
    func recommendations(type: String, id: Int) async throws -> [TMDBResult] {
        let res: SearchResponse = try await get("\(type)/\(id)/recommendations")
        return res.results.filter { ($0.mediaType ?? type) == "movie" || ($0.mediaType ?? type) == "tv" }
            .map { result($0, type: type) }
    }

    /// Where one title is available in the region (without fetching its full details).
    func watchProviders(type: String, id: Int) async throws -> WatchProviders {
        let wp: Raw.WP = try await get("\(type)/\(id)/watch/providers")
        return providers(wp)
    }

    // MARK: Providers

    static func normalizeProvider(_ raw: String) -> String {
        // "Apple TV Amazon Channel", "Max Roku Premium Channel" → the same service.
        let name = raw.replacingOccurrences(of: #"\s+(amazon|roku premium|apple tv) channel$"#, with: "",
                                            options: [.regularExpression, .caseInsensitive])
        let rules: [(String, String)] = [
            ("^netflix", "Netflix"), ("amazon prime video|^prime video", "Prime Video"),
            ("^amazon video$", "Amazon Video"), ("^apple tv", "Apple TV"), ("^hulu", "Hulu"),
            ("^(max|hbo max)", "HBO Max"), ("^disney", "Disney+"), ("^peacock", "Peacock"), ("^paramount", "Paramount+"),
        ]
        for (pattern, label) in rules where name.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil {
            return label
        }
        return name
    }

    private func providers(_ wp: Raw.WP?) -> WatchProviders {
        guard let r = wp?.results[region] else { return WatchProviders() }
        func map(_ list: [Raw.P]) -> [ProviderInfo] {
            var seen = Set<String>(), out: [ProviderInfo] = []
            for p in list {
                let name = Self.normalizeProvider(p.providerName)
                if seen.insert(name).inserted {
                    out.append(ProviderInfo(name: name, logoURL: p.logoPath.map { "\(Self.img)/w92\($0)" }))
                }
            }
            return out
        }
        return WatchProviders(
            stream: map((r.flatrate ?? []) + (r.free ?? []) + (r.ads ?? [])),
            rent: map(r.rent ?? []), buy: map(r.buy ?? []), link: r.link)
    }
}
