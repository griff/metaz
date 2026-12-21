//
//  Search.swift
//  TheMovieDb
//
//  Created by Brian Olsen on 22/02/2020.
//

import Foundation
import MetaZKit

@objc public class TVSearch : Search {
    let tvShow : String
    let season : Int?
    let episode : Int?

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

    static func contentRating(_ ratings: [RatingJSON]) -> NSNumber? {
        // TMDB certificates are country-specific. A Brazilian "14" must not
        // select MetaZ's Canadian "14", or be relabelled as a US TV-14.
        let ordered = ratings.enumerated().sorted {
            let a = $0.element.iso_3166_1.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "US"
            let b = $1.element.iso_3166_1.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "US"
            return a == b ? $0.offset < $1.offset : a
        }
        guard let tag = MZTag.lookup(withIdentifier: MZRatingTagIdent) else { return nil }
        for entry in ordered {
            let country = entry.element.iso_3166_1.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let value = entry.element.rating.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let canonical: String?
            switch country {
            case "US":
                let compact = value.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "-", with: "")
                canonical = ["Y": "TV-Y", "TVY": "TV-Y", "Y7": "TV-Y7", "TVY7": "TV-Y7",
                    "G": "TV-G", "TVG": "TV-G", "PG": "TV-PG", "TVPG": "TV-PG",
                    "14": "TV-14", "TV14": "TV-14", "MA": "TV-MA", "TVMA": "TV-MA", "UNRATED": "Unrated"][compact]
            case "CA":
                canonical = ["C": "C (CA-TV)", "C8": "C8", "C8+": "C8", "G": "G (CA-TV)",
                    "PG": "PG (CA-TV)", "14+": "14+", "18+": "18+", "E": "E (CA)", "UNRATED": "UNRATED (CA-TV)"][value]
            case "GB":
                canonical = ["U": "U", "UC": "Uc", "PG": "PG (UK)", "12": "12 (UK)",
                    "12A": "12A", "15": "15 (UK)", "18": "18 (UK)", "E": "E (UK)", "UNRATED": "UNRATED (UK)"][value]
            case "DE":
                let age = value.replacingOccurrences(of: "FSK", with: "").replacingOccurrences(of: "-", with: "").trimmingCharacters(in: .whitespaces)
                canonical = ["0", "6", "12", "16", "18"].contains(age) ? "FSK-\(age)" : nil
            case "IE":
                canonical = ["G": "G (IE)", "PG": "PG (IE)", "12": "12 (IE)", "15": "15 (IE)",
                    "16": "16", "18": "18 (IE)", "GA": "GA", "CH": "Ch", "YA": "YA", "PS": "PS", "MA": "MA (IE-TV)", "UNRATED": "UNRATED (IE-TV)"][value]
            case "AU":
                canonical = ["P": "P", "C": "C (AU-TV)", "G": "G (AU-TV)", "PG": "PG (AU-TV)",
                    "M": "M (AU-TV)", "MA15+": "MA 15+ (AU-TV)", "MA 15+": "MA 15+ (AU-TV)",
                    "AV15+": "AV 15+", "AV 15+": "AV 15+", "E": "E (AU)", "UNRATED": "UNRATED (AU-TV)"][value]
            case "NZ":
                canonical = ["G": "G (NZ-TV)", "PGR": "PGR", "AD": "AD", "PG": "PG (NZ)", "M": "M (NZ)",
                    "R13": "R13", "R15": "R15", "R16": "R16", "R18": "R18", "E": "E (NZ)", "UNRATED": "UNRATED (NZ-TV)"][value]
            default:
                canonical = nil
            }
            if let canonical = canonical, let rating = tag.object(from: canonical) as? NSNumber,
               rating.intValue != MZNoRating.rawValue { return rating }
        }
        return nil
    }

    func fetch(series: String) throws -> [Int64] {
        guard let name = series.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
            else { throw SearchError.PercentEncoding(series) }
        let url_s = "\(Plugin.BasePath)/search/tv?api_key=\(Plugin.API_KEY)&query=\(name)"
        guard let url = URL(string: url_s) else { throw SearchError.URL(url_s) }
        guard let response = try request(url, type: PagedResultsJSON<IdNameJSON>.self)
            else { throw SearchError.URLSession(url) }
        return response.results.map { $0.id }
    }

    func fetch(seriesInfo id: Int64) throws -> TVShowDetailsJSON {
        let url_s = "\(Plugin.BasePath)/tv/\(id)?api_key=\(Plugin.API_KEY)&append_to_response=content_ratings,credits,images"
        guard let url = URL(string: url_s) else { throw SearchError.URL(url_s) }
        guard let response = try request(url, type: TVShowDetailsJSON.self)
            else { throw SearchError.URLSession(url) }
        return response
    }

    func fetch(series id: Int64, season: Int) throws -> SeasonDetailsJSON {
        let url_s = "\(Plugin.BasePath)/tv/\(id)/season/\(season)?api_key=\(Plugin.API_KEY)&append_to_response=credits,images"
        guard let url = URL(string: url_s) else { throw SearchError.URL(url_s) }
        guard let response = try request(url, type: SeasonDetailsJSON.self)
            else { throw SearchError.URLSession(url) }
        return response
    }

    func fetch(series id: Int64, season: Int, episode: Int) throws -> EpisodeJSON {
        let url_s = "\(Plugin.BasePath)/tv/\(id)/season/\(season)/episode/\(episode)?api_key=\(Plugin.API_KEY)&append_to_response=credits,images"
        guard let url = URL(string: url_s) else { throw SearchError.URL(url_s) }
        guard let response = try request(url, type: EpisodeJSON.self)
            else { throw SearchError.URLSession(url) }
        return response
    }

    // MARK: -

    func merge(episodes: [EpisodeJSON],
               with values: [String: Any],
               posters: [RemoteData],
               seasonBanners: [RemoteData]) -> [[String: Any]]
    {
        return episodes.map {(episode) in
            var result = values
            result[MZTVEpisodeTagIdent] = episode.episode_number
            result.setNormalized(value: episode.name, forKey: MZTitleTagIdent)
            //result[MZIMDBTagIdent] = episode.imdbId
            result.setNormalized(value: episode.overview, forKey: MZShortDescriptionTagIdent)
            result.setNormalized(value: episode.overview, forKey: MZLongDescriptionTagIdent)

            let director = episode.crew.filter { $0.department == "Directing" }.map{ $0.name }.join()
            result.setNormalized(value: director, forKey: MZDirectorTagIdent)

            let screenwriter = episode.crew.filter { $0.department == "Writing" }.map{ $0.name }.join()
            result.setNormalized(value: screenwriter, forKey: MZScreenwriterTagIdent)
            let producers = episode.crew.filter { $0.department == "Production" }.map{ $0.name }.join()
            result.setNormalized(value: producers, forKey: MZProducerTagIdent)
            result.setNormalized(value: episode.production_code, forKey: MZTVEpisodeIDTagIdent)

            if let actual = episode.air_date {
                var firstAired : Date?
                let f = DateFormatter()
                f.dateFormat = "yyyy-MM-dd"
                firstAired = f.date(from: actual)
                if let date = firstAired {
                    result[MZDateTagIdent] = date
                } else {
                    NSLog("Unable to parse release date '%@'", actual);
                }
            }
            var images : [RemoteData] = seasonBanners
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
                if info.name.normalize().isEmpty {
                    print("TheMovieDB TV Show has \(id) no name")
                    continue
                }
                values[MZVideoTypeTagIdent] = NSNumber(value: MZTVShowVideoType.rawValue) 
                values[Plugin.TMDbTVIdTagIdent] = info.id
                values[MZTVShowTagIdent] = info.name
                values[MZArtistTagIdent] = info.name
                //values[MZIMDBTagIdent] = info.imdbId
                let networks = info.networks.map { $0.name }.join()
                values.setNormalized(value: networks, forKey: MZTVNetworkTagIdent)
                values.setNormalized(value: info.overview, forKey: MZShortDescriptionTagIdent)
                values.setNormalized(value: info.overview, forKey: MZLongDescriptionTagIdent)
                let genres = info.genres.map { $0.name }.join()
                values.setNormalized(value: genres, forKey: MZGenreTagIdent)

                if let content_ratings = info.content_ratings,
                   let rating = TVSearch.contentRating(content_ratings.results) {
                    values[MZRatingTagIdent] = rating
                }

                if let credits = info.credits {
                    let actors = credits.cast.map { $0.name }.join()
                    values.setNormalized(value: actors, forKey: MZActorsTagIdent)
                }
                var posters : [RemoteData] = []
                if let images = info.images {
                    posters = try images.posters.map { try Plugin.remote(image: $0, sort: "B") }
                }

                var seasons : [Int] = []
                if let season = self.season {
                    seasons = [season]
                } else {
                    seasons = info.seasons.map { $0.season_number }
                }
                for season in seasons {
                    let seasonInfo = try fetch(series: id, season: season)
                    var seasonBanners : [RemoteData] = []
                    if let banners = seasonInfo.images {
                        seasonBanners = try banners.posters.map { try Plugin.remote(image: $0) }
                    }
                    values[MZTVSeasonTagIdent] = season
                    if let credits = seasonInfo.credits {
                        let directors = credits.crew.filter { $0.department == "Directing" }.map{ $0.name }.join()
                        values.setNormalized(value: directors, forKey: MZDirectorTagIdent)
                        let screenwriters = credits.crew.filter { $0.department == "Writing" }.map{ $0.name }.join()
                        values.setNormalized(value: screenwriters, forKey: MZScreenwriterTagIdent)
                        let producers = credits.crew.filter { $0.department == "Production" }.map{ $0.name }.join()
                        values.setNormalized(value: producers, forKey: MZProducerTagIdent)
                    }

                    var episodes = seasonInfo.episodes
                    if let episode = self.episode {
                        episodes = episodes.filter { $0.episode_number == episode }
                    }
                    let results = merge(episodes: episodes,
                                       with: values,
                                       posters: posters,
                                       seasonBanners: seasonBanners)
                    self.delegate.reportSearch(results: results)
                }
            } catch SearchError.Canceled {
                throw SearchError.Canceled
            } catch {
                self.delegate.reportSearch(error: error)
            }
        }
    }
}
