//
//  JSON.swift
//  TheSportsDB
//
//  Models for the TheSportsDB v1 API (https://www.thesportsdb.com/documentation).
//  Every value, including ids and numbers, is sent as a string and most of
//  them can be null or empty.
//

import Foundation


class EventsJSON : Codable {
    // null when nothing matched the search
    let event : [EventJSON]?
}

class EventJSON : Codable {
    let idEvent : String
    let strEvent : String?
    let strSport : String?
    let strLeague : String?
    let strSeason : String?
    let strDescriptionEN : String?
    let dateEvent : String?
    let dateEventLocal : String?
    let strPoster : String?
    let strSquare : String?
    let strThumb : String?
    let strFanart : String?
    let strBanner : String?
}
