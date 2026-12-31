//
//  Search.swift
//  TheSportsDB
//
//  Search provider using the TheSportsDB v1 API
//  (https://www.thesportsdb.com/documentation).
//

import Foundation
import MetaZKit


@objc public class Search : MetaZKit.Search {
    public static let basePath = "https://www.thesportsdb.com/api/v1/json"

    /// TheSportsDB's public key for free users. It returns one event per search.
    static let freeAPIKey = "123"

    /// User default holding the key entered in the plugin's settings.
    static let apiKeyDefault = "TheSportsDBAPIKey"

    /// The key entered in the plugin's settings, else the one injected into the
    /// plugin's Info.plist at build time (see
    /// Plugins/TheSportsDB/TheSportsDB.xcconfig), else the free key.
    static var apiKey : String {
        let entered = UserDefaults.standard.string(forKey: apiKeyDefault)
        let builtIn = Bundle(for: Search.self).object(forInfoDictionaryKey: "TheSportsDBAPIKey") as? String
        return [entered, builtIn]
            .compactMap { $0?.normalize() }
            .first { !$0.isEmpty } ?? freeAPIKey
    }

    /// `.urlQueryAllowed` keeps the characters that separate query parameters,
    /// which breaks names like "Brighton & Hove Albion".
    static let queryValueAllowed : CharacterSet = {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+;")
        return allowed
    }()

    let title : String
    /// Day of the event as yyyy-MM-dd
    let date : String?

    // MARK: -

    /// A date in the title ("Arsenal vs Chelsea 2015-04-26") takes precedence
    /// over the date argument. The API doesn't match titles containing a date.
    public init(title: String,
                delegate: SearchProviderDelegate,
                date: Date? = nil)
    {
        let parsed = Search.split(title: title)
        self.title = parsed.title
        self.date = parsed.date ?? date.map { Search.dateFormatter().string(from: $0) }
        super.init(delegate: delegate)
    }

    // MARK: -

    static func dateFormatter() -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    static func split(title: String) -> (title: String, date: String?) {
        guard let range = title.range(of: "\\b[0-9]{4}-[0-9]{2}-[0-9]{2}\\b",
                                      options: .regularExpression)
            else { return (title.normalize(), nil) }
        let words = title.replacingCharacters(in: range, with: " ")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
        return (words.joined(separator: " "), String(title[range]))
    }

    /// Seasons are either a year ("2024") or a span ("2026-2027"). Uses the
    /// year the season started.
    static func season(from season: String?) -> Int? {
        guard let start = season?.split(separator: "-").first else { return nil }
        return Int(String(start).normalize())
    }

    // MARK: -

    func fetch(events title: String, date: String? = nil) throws -> [EventJSON] {
        guard let name = title.addingPercentEncoding(withAllowedCharacters: Search.queryValueAllowed)
            else { throw SearchError.PercentEncoding(title) }
        // The key can be anything the user typed
        guard let key = Search.apiKey.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
            else { throw SearchError.PercentEncoding(title) }
        var url_s = "\(Search.basePath)/\(key)/searchevents.php?e=\(name)"
        if let date = date {
            url_s += "&d=\(date)"
        }
        guard let url = URL(string: url_s) else { throw SearchError.URL(url_s) }
        guard let response = try request(url, type: EventsJSON.self)
            else { throw SearchError.URLSession(url) }
        return response.event ?? []
    }

    /// Artwork with the images best suited as cover art first.
    func images(from event: EventJSON) -> [RemoteData] {
        return [event.strPoster, event.strSquare, event.strThumb, event.strFanart, event.strBanner]
            .enumerated()
            .compactMap {(index, image) -> RemoteData? in
                guard let image = image?.normalize(), !image.isEmpty, let url = URL(string: image)
                    else { return nil }
                let data = RemoteData(imageUrl: url)
                data.userInfo = String(format: "A-%d", index)
                data.loadData()
                return data
            }
    }

    // MARK: -

    func values(from event: EventJSON) -> [String: Any]? {
        guard let id = Int64(event.idEvent) else { return nil }
        guard let name = event.strEvent?.normalize(), !name.isEmpty else { return nil }

        var values = [String: Any]()
        values[MZVideoTypeTagIdent] = NSNumber(value: MZTVShowVideoType.rawValue)
        values[Plugin.EventIdTagIdent] = id
        values[MZTitleTagIdent] = name
        values.setNormalized(value: event.strLeague, forKey: MZTVShowTagIdent)
        values.setNormalized(value: event.strLeague, forKey: MZArtistTagIdent)
        values.setNormalized(value: event.strSport, forKey: MZGenreTagIdent)
        values.setNormalized(value: event.strDescriptionEN, forKey: MZShortDescriptionTagIdent)
        values.setNormalized(value: event.strDescriptionEN, forKey: MZLongDescriptionTagIdent)
        if let season = Search.season(from: event.strSeason) {
            values[MZTVSeasonTagIdent] = season
        }

        // dateEvent is in UTC, which can be the day after the event took place
        let days = [event.dateEventLocal, event.dateEvent].compactMap { $0?.normalize() }
        if let day = days.first(where: { !$0.isEmpty }) {
            if let date = Search.dateFormatter().date(from: day) {
                values[MZDateTagIdent] = date
            } else {
                NSLog("Unable to parse event date '%@'", day)
            }
        }

        let pictures = images(from: event)
        if !pictures.isEmpty {
            values[MZPictureTagIdent] = pictures
        }
        return values
    }

    // MARK: -

    override public func do_search() throws {
        if title.isEmpty {
            return
        }
        var events = [EventJSON]()
        if let date = self.date {
            events = try fetch(events: title, date: date)
        }
        // The date can be wrong or off by a day because of time zones
        if events.isEmpty {
            events = try fetch(events: title)
        }
        self.delegate.reportSearch(results: events.compactMap { values(from: $0) })
    }
}
