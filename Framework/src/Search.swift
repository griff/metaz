//
//  Search.swift
//  MetaZKit
//
//  Created by Brian Olsen on 25/02/2020.
//

import Foundation

public enum SearchError: LocalizedError {
    case URL(String)
    case PercentEncoding(String)
    case URLSession(URL)
    case UTF8Decoding(URL)
    case JSONDecoding(URL, String)
    case JSONEncoding(URL)
    case Canceled

    /// Only names the host of a URL, since the rest can contain an API key
    public var errorDescription: String? {
        switch self {
        case .URL:
            return "Invalid URL"
        case .PercentEncoding(let text):
            return "Unable to use '\(text)' in a URL"
        case .URLSession(let url):
            return "No data from \(url.host ?? "the server")"
        case .UTF8Decoding(let url):
            return "The response from \(url.host ?? "the server") is not UTF-8"
        case .JSONDecoding(let url, let response):
            return "Unexpected response from \(url.host ?? "the server"): \(response)"
        case .JSONEncoding(let url):
            return "Unable to encode the request to \(url.host ?? "the server")"
        case .Canceled:
            return "Canceled"
        }
    }
}

@objc open class Search : NSObject {
    public let delegate : SearchProviderDelegate
    
    private let queue : DispatchQueue
    private let cancelQueue : DispatchQueue
    
    private var _finished = false
    @objc public var isFinished : Bool {
        get {
            return self.cancelQueue.sync {
                return self._finished
            }
        }
        set {
            DispatchQueue.main.sync {
                self.willChangeValue(for: \.isFinished)
                self.cancelQueue.sync {
                    self._finished = newValue
                }
                self.didChangeValue(for: \.isFinished)
            }
        }
    }
    private var _canceled = false
    @objc public var isCanceled : Bool {
        get {
            return self.cancelQueue.sync {
                return self._canceled
            }
        }
        set {
            self.cancelQueue.sync {
                self._canceled = newValue
            }
        }
    }

    public init(delegate: SearchProviderDelegate)
    {
        self.delegate = delegate
        let t = type(of: self)
        let b = Bundle(for: t).bundleIdentifier ?? "io.metaz.MetaZKit"
        queue = DispatchQueue(label: "\(b)-\(t.className())-Queue")
        cancelQueue = DispatchQueue(label: "\(b)-\(t.className())-CancelQueue")
    }
    
    @objc public func cancel() {
        self.isCanceled = true
    }

    open func request<T>(_ url: URL, type: T.Type) throws -> T? where T: Decodable {
        if self.isCanceled {
            throw SearchError.Canceled
        }
        guard let data = try URLSession.dataSync(url: url)
            else { return nil }
        guard let data_s = String(bytes: data, encoding: .utf8)
            else { throw SearchError.UTF8Decoding(url) }
        guard let response = try? JSONDecoder().decode(type, from: data)
            else { throw SearchError.JSONDecoding(url, data_s) }
        return response
    }

    @objc public func search() {
        queue.async {
            self.sync_search()
        }
    }

    open func do_search() throws {
    }

    func sync_search() {
        do {
            try self.do_search()
        } catch SearchError.Canceled {
            NSLog("Canceled")
        } catch {
            self.delegate.reportSearch(error: error)
        }
        self.delegate.searchFinished()
        self.isFinished = true
    }
}

// MARK: - Content ratings

extension Search {
    /// The ratings MetaZ has for a country. The same name, like PG, is used by several countries.
    private static let countryRatings : [(codes: [String], suffix: String, ratings: ClosedRange<UInt32>)] = [
        (["US", "USA"], "US", MZ_G_Rating.rawValue...MZ_TVMA_Rating.rawValue),
        (["GB", "GBR"], "UK", MZ_U_Rating.rawValue...MZ_Unrated_UK_Rating.rawValue),
        (["DE", "DEU"], "DE", MZ_FSK0_Rating.rawValue...MZ_FSK18_Rating.rawValue),
        (["IE", "IRL"], "IE", MZ_G_IE_Rating.rawValue...MZ_Unrated_IETV_Rating.rawValue),
        (["CA", "CAN"], "CA", MZ_G_CA_Rating.rawValue...MZ_Unrated_CATV_Rating.rawValue),
        (["AU", "AUS"], "AU", MZ_E_AU_Rating.rawValue...MZ_Unrated_AUTV_Rating.rawValue),
        (["NZ", "NZL"], "NZ", MZ_E_NZ_Rating.rawValue...MZ_Unrated_NZTV_Rating.rawValue)
    ]

    /// Finds the rating for a TV show from the ratings it has been given in different countries.
    /// Prefers the US rating, then the first one that MetaZ knows.
    public static func tvRating(from ratings: [(country: String?, name: String?)]) -> NSNumber? {
        let isUS = { (country: String?) in ["US", "USA"].contains(country?.uppercased() ?? "") }
        let ordered = ratings.filter { isUS($0.country) } + ratings.filter { !isUS($0.country) }
        for rating in ordered {
            if let country = rating.country, let name = rating.name,
                let found = tvRating(country: country, name: name)
            {
                return found
            }
        }
        return nil
    }

    private static func tvRating(country: String, name: String) -> NSNumber? {
        guard let known = countryRatings.first(where: { $0.codes.contains(country.uppercased()) }),
            let tag = MZTag.lookup(withIdentifier: MZRatingTagIdent) as? MZEnumTag,
            let names = tag.valueNames() as? [String]
            else { return nil }
        // Providers write "MA15+" where MetaZ has "MA 15+"
        let compact = { (s: String) in s.uppercased().replacingOccurrences(of: " ", with: "") }

        var candidates = ["\(name) (\(known.suffix)-TV)", "\(name) (\(known.suffix))", name]
        if known.suffix == "DE" {
            // Written as "12" or "12+"
            candidates.append("FSK-\(name.replacingOccurrences(of: "+", with: ""))")
        }
        for candidate in candidates.map(compact) {
            if let value = known.ratings.first(where: { compact(names[Int($0)]) == candidate }) {
                return NSNumber(value: value)
            }
        }
        return nil
    }
}
