import Foundation
import MetaZKit

@objc public class Search: MetaZKit.Search {
    public static let basePath = "https://api4.thetvdb.com/v4"
    let tvShow: String
    let season: Int?
    let episode: Int?
    let year: Int?

    private var token : Token? {
        get {
            return Token.shared.token
        }
    }


    public init(show: String, delegate: SearchProviderDelegate, season: Int? = nil, episode: Int? = nil, year: Int? = nil) {
        tvShow = show; self.season = season; self.episode = episode; self.year = year
        super.init(delegate: delegate)
    }

    static func url(_ path: String, query: [URLQueryItem] = []) -> URL {
        var parts = URLComponents(string: basePath + path)!
        if !query.isEmpty { parts.queryItems = query }
        return parts.url!
    }

    override public func request<T>(_ url: URL, type: T.Type) throws -> T? where T: Decodable {
        if self.isCanceled {
            throw SearchError.Canceled
        }
        if Token.API_KEY.isEmpty {
            throw TheTVDBError.MissingAPIKey
        }
        guard let token = self.token else { throw TheTVDBError.MissingToken }
        let headers = ["Accept": "application/json",
                       "Authorization": "Bearer \(token.value)"]
        guard let data = try URLSession.dataSync(url: url,
                                                 headers: headers)
            else { return nil }
        guard let data_s = String(bytes: data, encoding: .utf8)
            else { throw SearchError.UTF8Decoding(url) }
        guard let response = try? JSONDecoder().decode(type, from: data)
            else { throw SearchError.JSONDecoding(url, data_s) }
        return response
    }

    private func image(_ path: String?) -> RemoteData? {
        guard let path = path, let url = URL(string: path), url.scheme == "https" else { return nil }
        let data = RemoteData(imageUrl: url); data.loadData(); return data
    }
    private func imdb(_ ids: [RemoteIDJSON]?) -> String? {
        return ids?.first { $0.sourceName?.lowercased() == "imdb" }?.id
    }
    private func people(_ characters: [CharacterJSON]?, type: String) -> String {
        return (characters ?? []).filter { $0.peopleType?.lowercased() == type }
            .compactMap { $0.personName }.joined(separator: ", ")
    }

    static func matchName(_ value: String) -> String {
        let base = value.replacingOccurrences(of: #"\s*\([12][0-9]{3}\)\s*$"#, with: "", options: .regularExpression)
        return base.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func orderedMatches(_ matches: [SearchResultJSON], show: String, year: Int? = nil) -> [SearchResultJSON] {
        let query = matchName(show)
        func rank(_ match: SearchResultJSON) -> Int {
            guard !query.isEmpty else { return 0 }
            let names = ([match.name].compactMap { $0 } + (match.aliases ?? []) + Array((match.translations ?? [:]).values)).map(matchName)
            var rank = names.contains(query) ? 10000 : (names.contains(where: { $0.contains(query) }) ? 5000 : 0)
            if let year = year, let aired = match.year.flatMap(Int.init), aired <= year {
                // Episode dates can be later than a show's first season.
                rank += max(0, 1000 - (year - aired))
            }
            return rank
        }
        return matches.enumerated().sorted {
            let a = rank($0.element), b = rank($1.element)
            return a == b ? $0.offset < $1.offset : a > b
        }.map { $0.element }
    }

    static func contentRating(_ ratings: [ContentRatingJSON]?) -> NSNumber? {
        // MetaZ's rating menu uses country-qualified names for non-US systems.
        // Prefer US television certificates, then another supported certificate.
        let ordered = (ratings ?? []).enumerated().sorted {
            func priority(_ value: ContentRatingJSON) -> Int {
                let us = ["usa", "us"].contains(value.country?.lowercased() ?? "")
                return (us ? 2 : 0) + (value.name?.hasPrefix("TV-") == true ? 1 : 0)
            }
            let a = priority($0.element), b = priority($1.element)
            return a == b ? $0.offset < $1.offset : a > b
        }
        guard let tag = MZTag.lookup(withIdentifier: MZRatingTagIdent) else { return nil }
        for item in ordered {
            guard let name = item.element.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { continue }
            let country = item.element.country?.lowercased() ?? ""
            let suffix = ["gbr": "UK", "gb": "UK", "deu": "DE", "de": "DE", "irl": "IE", "ie": "IE", "can": "CA", "ca": "CA", "aus": "AU", "au": "AU", "nzl": "NZ", "nz": "NZ"][country]
            var candidates = [String]()
            if let suffix = suffix {
                if item.element.contentType?.lowercased() != "movie" { candidates.append("\(name) (\(suffix)-TV)") }
                candidates.append("\(name) (\(suffix))")
                if suffix == "DE" {
                    let age = name.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
                    if ["0", "6", "12", "16", "18"].contains(age) { candidates.append("FSK-\(age)") }
                }
                let unique = ["UK": ["U", "Uc", "12A"], "IE": ["16", "GA", "Ch", "YA", "PS"],
                    "CA": ["14", "C8", "14+", "18+"], "AU": ["P", "MA 15+", "R 18+", "AV 15+"],
                    "NZ": ["R13", "R15", "R16", "R18", "PGR", "AD"]]
                if unique[suffix]?.contains(name) == true { candidates.append(name) }
            }
            // Avoid interpreting a Canadian/Australian PG as a US certificate.
            if country.isEmpty || ["usa", "us"].contains(country) || name.hasPrefix("TV-") || name.hasPrefix("FSK") {
                candidates.append(name)
            }
            for candidate in candidates {
                if let number = tag.object(from: candidate) as? NSNumber, number.intValue != MZNoRating.rawValue { return number }
            }
        }
        return nil
    }

    private func dvdNumbers(_ id: Int64) throws -> [Int64: (Int, Int)] {
        var numbers = [Int64: (Int, Int)]()
        var next: URL? = Search.url("/series/\(id)/episodes/dvd", query: [URLQueryItem(name: "page", value: "0")])
        var visited = Set<URL>()
        while let page = next {
            guard visited.insert(page).inserted else { throw SearchError.URL(page.absoluteString) }
            guard let response = try request(page, type: DataJSON<EpisodesJSON>.self) else { break }
            for item in response.data.episodes {
                if let season = item.seasonNumber, let episode = item.number { numbers[item.id] = (season, episode) }
            }
            next = response.links?.next.flatMap { $0.isEmpty ? nil : URL(string: $0, relativeTo: page)?.absoluteURL }
        }
        return numbers
    }

    override public func do_search() throws {
        let url = Search.url("/search", query: [URLQueryItem(name: "query", value: tvShow),
            URLQueryItem(name: "type", value: "series"), URLQueryItem(name: "limit", value: "20")])
        guard let matches = try request(url, type: DataJSON<[SearchResultJSON]>.self) else { return }
        for match in Search.orderedMatches(matches.data, show: tvShow, year: year) {
            guard !isCanceled else { throw SearchError.Canceled }
            guard let id = Int64(match.tvdb_id) else { continue }
            do {
                guard let info = try request(Search.url("/series/\(id)/extended"), type: DataJSON<SeriesJSON>.self)?.data,
                      let name = info.name, !name.normalize().isEmpty else { continue }
                var values: [String: Any] = [MZVideoTypeTagIdent: NSNumber(value: MZTVShowVideoType.rawValue),
                    Plugin.TVDBSeriesIdTagIdent: id, MZTVShowTagIdent: name, MZArtistTagIdent: name]
                values.setNormalized(value: info.slug, forKey: Plugin.TVDBSeriesSlugTagIdent)
                values.setNormalized(value: imdb(info.remoteIds), forKey: MZIMDBTagIdent)
                values.setNormalized(value: info.originalNetwork?.name, forKey: MZTVNetworkTagIdent)
                values.setNormalized(value: info.genres?.compactMap { $0.name }.joined(separator: ", "), forKey: MZGenreTagIdent)
                values.setNormalized(value: people(info.characters, type: "actor"), forKey: MZActorsTagIdent)
                if let rating = Search.contentRating(info.contentRatings) { values[MZRatingTagIdent] = rating }
                let posters = (info.artworks ?? []).filter { $0.type == 2 }
                    .sorted { ($0.score ?? 0) > ($1.score ?? 0) }.compactMap { image($0.image) }
                let fallback = posters.isEmpty ? [image(info.image)].compactMap { $0 } : posters
                var dvd = [Int64: (Int, Int)]()
                do { dvd = try dvdNumbers(id) }
                catch SearchError.Canceled { throw SearchError.Canceled }
                catch { delegate.reportSearch(error: error) } // A missing alternate order does not discard aired metadata.
                var query = [URLQueryItem(name: "page", value: "0")]
                if let season = season { query.append(URLQueryItem(name: "season", value: String(season))) }
                if let episode = episode { query.append(URLQueryItem(name: "episodeNumber", value: String(episode))) }
                var next: URL? = Search.url("/series/\(id)/episodes/official/eng", query: query)
                var visited = Set<URL>()
                while let page = next {
                    guard visited.insert(page).inserted else { throw SearchError.URL(page.absoluteString) }
                    guard let response = try request(page, type: DataJSON<EpisodesJSON>.self) else { break }
                    var results = [[String: Any]]()
                    for summary in response.data.episodes {
                        if let season = season, summary.seasonNumber != season { continue }
                        if let episode = episode, summary.number != episode { continue }
                        guard let detail = try request(Search.url("/episodes/\(summary.id)/extended"),
                                type: DataJSON<EpisodeJSON>.self)?.data,
                              let title = summary.name ?? detail.name, !title.normalize().isEmpty else { continue }
                        var result = values
                        if let rating = Search.contentRating(detail.contentRatings) { result[MZRatingTagIdent] = rating }
                        result[Plugin.TVDBEpisodeIdTagIdent] = detail.id
                        result[MZTitleTagIdent] = title
                        result[MZTVSeasonTagIdent] = summary.seasonNumber
                        result[MZTVEpisodeTagIdent] = summary.number
                        if let (season, episode) = dvd[detail.id] {
                            result[MZDVDSeasonTagIdent] = season
                            result[MZDVDEpisodeTagIdent] = episode
                        }
                        result.setNormalized(value: imdb(detail.remoteIds), forKey: MZIMDBTagIdent)
                        let overview = summary.overview ?? detail.overview ?? info.overview
                        result.setNormalized(value: overview, forKey: MZShortDescriptionTagIdent)
                        result.setNormalized(value: overview, forKey: MZLongDescriptionTagIdent)
                        result.setNormalized(value: detail.productionCode, forKey: MZTVEpisodeIDTagIdent)
                        result.setNormalized(value: people(detail.characters, type: "director"), forKey: MZDirectorTagIdent)
                        result.setNormalized(value: people(detail.characters, type: "writer"), forKey: MZScreenwriterTagIdent)
                        let date = DateFormatter(); date.locale = Locale(identifier: "en_US_POSIX")
                        date.timeZone = TimeZone(secondsFromGMT: 0); date.dateFormat = "yyyy-MM-dd"
                        if let aired = detail.aired ?? summary.aired { result[MZDateTagIdent] = date.date(from: aired) }
                        let seasonID = info.seasons?.first { $0.number == summary.seasonNumber && $0.type?.type == "official" }?.id
                        var pictures = (info.artworks ?? []).filter { $0.type == 7 && $0.seasonId == seasonID && seasonID != nil }
                            .compactMap { image($0.image) }
                        pictures.append(contentsOf: fallback)
                        if !pictures.isEmpty { result[MZPictureTagIdent] = pictures }
                        results.append(result)
                    }
                    delegate.reportSearch(results: results)
                    next = response.links?.next.flatMap { $0.isEmpty ? nil : URL(string: $0, relativeTo: page)?.absoluteURL }
                }
            } catch SearchError.Canceled { throw SearchError.Canceled }
              catch { delegate.reportSearch(error: error) }
        }
    }
}
