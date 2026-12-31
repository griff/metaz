//
//  JSON.swift
//  TheTVDB
//
//  Created by Brian Olsen on 21/02/2020.
//
//  Models for the TheTVDB v4 API (https://thetvdb.github.io/v4-api/).
//  The v4 API omits empty fields, so nearly everything is optional.
//

import Foundation


class DataJSON<T> : Codable where T: Codable {
    let data: T
}

/// Pagination links. `next` is the URL of the next page, and null on the last page.
class LinksJSON : Codable {
    let next : String?
}

class PagedDataJSON<T> : Codable where T: Codable {
    let data: T
    let links: LinksJSON?
}

class LoginResponseJSON : Codable {
    class TokenJSON : Codable {
        let token : String
    }
    let data : TokenJSON
}

class SearchResultJSON : Codable {
    // The search index returns ids as strings
    let tvdb_id : String?
}

class RemoteIdJSON : Codable {
    let id : String
    let sourceName : String?
}

class GenreJSON : Codable {
    let name : String
}

class CompanyJSON : Codable {
    let name : String?
}

class ContentRatingJSON : Codable {
    let name : String?
    let country : String?
}

class SeasonTypeJSON : Codable {
    let type : String?
}

class SeasonJSON : Codable {
    let id : Int64
    let number : Int?
    let type : SeasonTypeJSON?
}

class CharacterJSON : Codable {
    let name : String?
    let personName : String?
    let peopleType : String?
    let sort : Int?
}

class ArtworkJSON : Codable {
    let image : String
    let type : Int
    let seasonId : Int64?
    let score : Double?
    let language : String?
}

class SeriesJSON : Codable {
    let id: Int64
    let name : String?
    let slug : String?
    let overview : String?
    let originalNetwork : CompanyJSON?
    let genres : [GenreJSON]?
    let remoteIds : [RemoteIdJSON]?
    let contentRatings : [ContentRatingJSON]?
    let characters : [CharacterJSON]?
    let artworks : [ArtworkJSON]?
    let seasons : [SeasonJSON]?
    let seasonTypes : [SeasonTypeJSON]?
}

class EpisodeJSON : Codable {
    let id: Int64
    let name : String?
    let aired : String?
    let overview : String?
    let number : Int?
    let seasonNumber : Int?
}

class EpisodeExtendedJSON : Codable {
    let id: Int64
    let productionCode : String?
    let remoteIds : [RemoteIdJSON]?
    let characters : [CharacterJSON]?
    let contentRatings : [ContentRatingJSON]?
}

class EpisodesJSON : Codable {
    let episodes : [EpisodeJSON]
}

enum TheTVDBError: LocalizedError {
    case MissingAPIKey
    case MissingToken

    var errorDescription: String? {
        switch self {
        case .MissingAPIKey:
            return "No TheTVDB API key. Enter one in the plug-in's settings, or copy Plugins/TheTVDB/Secrets.xcconfig.example to Secrets.xcconfig, add a key and rebuild."
        case .MissingToken:
            return "Unable to log in to TheTVDB. Check the API key and PIN in the plug-in's settings, and the network connection."
        }
    }
}
