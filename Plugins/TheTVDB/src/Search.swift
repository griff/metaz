//
//  Search.swift
//  TheTVDB
//
//  Created by Brian Olsen on 17/02/2020.
//
//  Search provider using the TheTVDB v4 API
//  (https://thetvdb.github.io/v4-api/).
//

import Foundation
import MetaZKit


@objc public class Search: MetaZKit.Search {
    public static let basePath = "https://api4.thetvdb.com/v4"

    /// Artwork type ids, see `/artwork/types`
    static let seriesPosterType = 2
    static let seasonPosterType = 7

    let tvShow : String
    let season : Int?
    let episode : Int?

    private var token : Token? {
        get {
            return Token.shared.token
        }
    }

    // MARK: -

    public init(show: String,
                delegate: SearchProviderDelegate,
                season: Int? = nil,
                episode: Int? = nil)
    {
        self.tvShow = show
        self.season = season
        self.episode = episode
        super.init(delegate: delegate)
    }

    // MARK: -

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

    // MARK: -

    func fetch(series: String) throws -> [Int64] {
        // `.urlQueryAllowed` keeps characters like & that end the query
        guard let name = series.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
            else { throw SearchError.PercentEncoding(series) }
        let url_s = "\(Search.basePath)/search?query=\(name)&type=series"
        guard let url = URL(string: url_s) else { throw SearchError.URL(url_s) }
        guard let response = try request(url, type: DataJSON<[SearchResultJSON]>.self)
            else { throw SearchError.URLSession(url) }
        return response.data.compactMap {
            guard let id = $0.tvdb_id else { return nil }
            return Int64(id)
        }
    }

    func fetch(seriesInfo id: Int64) throws -> SeriesJSON {
        let url_s = "\(Search.basePath)/series/\(id)/extended?short=false"
        guard let url = URL(string: url_s) else { throw SearchError.URL(url_s) }
        guard let response = try request(url, type: DataJSON<SeriesJSON>.self)
            else { throw SearchError.URLSession(url) }
        return response.data
    }

    /// Fetches all episodes of a series in the given order
    /// (`official` is aired order, `dvd` is DVD order).
    func fetch(episodes id: Int64, order: String) throws -> [EpisodeJSON] {
        var result = [EpisodeJSON]()
        var page = 0
        while true {
            var url_s = "\(Search.basePath)/series/\(id)/episodes/\(order)?page=\(page)"
            if order == "official", let season = self.season {
                url_s += "&season=\(season)"
                if let episode = self.episode {
                    url_s += "&episodeNumber=\(episode)"
                }
            }
            guard let url = URL(string: url_s) else { throw SearchError.URL(url_s) }
            guard let response = try request(url, type: PagedDataJSON<EpisodesJSON>.self)
                else { break }
            result.append(contentsOf: response.data.episodes)
            // The next link doesn't keep the season and episode filters, so only
            // use it to see if there are more pages.
            guard let next = response.links?.next, !next.isEmpty, !response.data.episodes.isEmpty
                else { break }
            page += 1
        }
        return result
    }

    func fetch(episodeInfo id: Int64) throws -> EpisodeExtendedJSON? {
        let url_s = "\(Search.basePath)/episodes/\(id)/extended"
        guard let url = URL(string: url_s) else { throw SearchError.URL(url_s) }
        return try request(url, type: DataJSON<EpisodeExtendedJSON>.self)?.data
    }

    func posters(from info: SeriesJSON) throws -> [RemoteData] {
        return try (info.artworks ?? [])
            .filter { $0.type == Search.seriesPosterType }
            .map {(image) throws -> RemoteData in
                guard let url = URL(string: image.image)
                    else { throw SearchError.URL(image.image) }
                let data = RemoteData(url: url)
                data.userInfo = String(format: "B-%d", Int(image.score ?? 0))
                data.loadData()
                return data
            }
    }

    func seasonBanners(from info: SeriesJSON) throws -> [Int: [RemoteData]] {
        var numbers = [Int64: Int]()
        for s in info.seasons ?? [] {
            if s.type?.type == "official", let number = s.number {
                numbers[s.id] = number
            }
        }
        var result = [Int: [RemoteData]]()
        for image in info.artworks ?? [] {
            guard image.type == Search.seasonPosterType,
                  let seasonId = image.seasonId,
                  let number = numbers[seasonId]
                else { continue }
            if let wanted = self.season, wanted != number { continue }
            guard let url = URL(string: image.image)
                else { throw SearchError.URL(image.image) }
            let data = RemoteData(url: url)
            data.userInfo = String(format: "A-%d-%d", number, Int(image.score ?? 0))
            data.loadData()
            result[number, default: []].append(data)
        }
        return result
    }

    // MARK: -

    static func imdbId(_ ids: [RemoteIdJSON]?) -> String? {
        return ids?.first(where: { $0.sourceName == "IMDB" })?.id
    }

    static func people(_ characters: [CharacterJSON]?, type: String) -> [String] {
        return (characters ?? [])
            .filter { $0.peopleType == type }
            .sorted { ($0.sort ?? 0) < ($1.sort ?? 0) }
            .compactMap { $0.personName ?? $0.name }
    }

    static func contentRating(_ ratings: [ContentRatingJSON]?) -> String? {
        let usa = ratings?.first(where: { $0.country == "usa" })
        return (usa ?? ratings?.first)?.name
    }

    // MARK: -

    func merge(episodes: [EpisodeJSON],
               dvd: [Int64: EpisodeJSON],
               with values: [String: Any],
               posters: [RemoteData],
               seasonBanners: [Int: [RemoteData]]) throws -> [[String: Any]]
    {
        return try episodes.compactMap {(episode) throws -> [String: Any]? in
            guard let seasonNumber = episode.seasonNumber,
                  let episodeNumber = episode.number
                else { return nil }
            if let wanted = self.season, wanted != seasonNumber { return nil }
            if let wanted = self.episode, wanted != episodeNumber { return nil }
            guard let episodeName = episode.name
                else { return nil }
            if episodeName.normalize().isEmpty {
                return nil
            }
            var result = values
            result[Plugin.TVDBEpisodeIdTagIdent] = episode.id
            result[MZTVSeasonTagIdent] = seasonNumber
            result[MZTVEpisodeTagIdent] = episodeNumber
            if let d = dvd[episode.id] {
                result[MZDVDSeasonTagIdent] = d.seasonNumber
                result[MZDVDEpisodeTagIdent] = d.number
            }
            result[MZTitleTagIdent] = episodeName
            result.setNormalized(value: episode.overview, forKey: MZShortDescriptionTagIdent)
            result.setNormalized(value: episode.overview, forKey: MZLongDescriptionTagIdent)

            // The extended record carries the details missing from the list.
            // It is one request per episode, so only do it for a season search.
            if self.season != nil, let extended = try fetch(episodeInfo: episode.id) {
                result.setNormalized(value: Search.imdbId(extended.remoteIds), forKey: MZIMDBTagIdent)
                result.setNormalized(value: Search.people(extended.characters, type: "Director").join(),
                                     forKey: MZDirectorTagIdent)
                result.setNormalized(value: Search.people(extended.characters, type: "Writer").join(),
                                     forKey: MZScreenwriterTagIdent)
                result.setNormalized(value: extended.productionCode, forKey: MZTVEpisodeIDTagIdent)
            }

            if let aired = episode.aired, aired != "" {
                let f = DateFormatter()
                f.locale = Locale(identifier: "en_US_POSIX")
                f.dateFormat = "yyyy-MM-dd"
                if let date = f.date(from: aired) {
                    result[MZDateTagIdent] = date
                } else {
                    NSLog("Unable to parse release date '%@'", aired);
                }
            }
            var images : [RemoteData] = []
            if let banners = seasonBanners[seasonNumber] {
                images = banners
            }
            images.append(contentsOf: posters)
            if !images.isEmpty {
                result[MZPictureTagIdent] = images
            }

            return result
        }
    }

    // MARK: -

    override public func do_search() throws {
        let series = try fetch(series: tvShow)

        for id in series {
            do {
                var values = [String: Any]()

                let info = try fetch(seriesInfo: id)
                values[MZVideoTypeTagIdent] =  NSNumber(value: MZTVShowVideoType.rawValue)
                values[Plugin.TVDBSeriesIdTagIdent] = info.id
                values.setNormalized(value: info.slug, forKey: Plugin.TVDBSeriesSlugTagIdent)
                guard let seriesName = info.name else { continue }
                if seriesName.normalize().isEmpty {
                    continue
                }
                values[MZTVShowTagIdent] = seriesName
                values[MZArtistTagIdent] = seriesName
                values.setNormalized(value: Search.imdbId(info.remoteIds), forKey: MZIMDBTagIdent)
                values.setNormalized(value: info.originalNetwork?.name, forKey: MZTVNetworkTagIdent)
                values.setNormalized(value: info.overview, forKey: MZShortDescriptionTagIdent)
                values.setNormalized(value: info.overview, forKey: MZLongDescriptionTagIdent)
                values.setNormalized(value: (info.genres ?? []).map { $0.name }.join(),
                                     forKey: MZGenreTagIdent)

                let ratingTag = MZTag.lookup(withIdentifier: MZRatingTagIdent)!
                let rating = Search.contentRating(info.contentRatings)
                let ratingNr : NSNumber? = ratingTag.object(from: rating) as? NSNumber? ?? nil
                if let rating = ratingNr {
                    if rating.intValue != MZNoRating.rawValue {
                        values[MZRatingTagIdent] = ratingNr
                    }
                }

                values.setNormalized(value: Search.people(info.characters, type: "Actor").join(),
                                     forKey: MZActorsTagIdent)

                let episodes = try fetch(episodes: id, order: "official")
                var dvd = [Int64: EpisodeJSON]()
                if (info.seasonTypes ?? []).contains(where: { $0.type == "dvd" }) {
                    for e in try fetch(episodes: id, order: "dvd") {
                        dvd[e.id] = e
                    }
                }
                let seriesPosters = try posters(from: info)
                let banners = try seasonBanners(from: info)

                let result = try merge(episodes: episodes,
                                       dvd: dvd,
                                       with: values,
                                       posters: seriesPosters,
                                       seasonBanners: banners)
                self.delegate.reportSearch(results: result)
            } catch SearchError.Canceled {
                throw SearchError.Canceled
            } catch {
                self.delegate.reportSearch(error: error)
            }
        }
    }
}
