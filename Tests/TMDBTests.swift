import Cocoa
import MetaZKit

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { fatalError(message) }
}
private func ratings(_ json: String) throws -> [RatingJSON] {
    return try JSONDecoder().decode([RatingJSON].self, from: Data(json.utf8))
}
private func expected(_ name: String) -> NSNumber? {
    return MZTag.lookup(withIdentifier: MZRatingTagIdent)?.object(from: name) as? NSNumber
}
private final class Recorder: SearchProviderDelegate {
    var results = [[String: Any]]()
    var errors = [Error]()
    func reportSearch(results: [[String: Any]]) { self.results += results }
    func reportSearch(error: Error) { errors.append(error) }
    func searchFinished() {}
}
private final class FixtureSearch: TVSearch {
    override func request<T>(_ url: URL, type: T.Type) throws -> T? where T: Decodable {
        let response: String
        switch url.path {
        case "/3/search/tv":
            response = #"{"page":1,"total_pages":1,"total_results":1,"results":[{"id":10,"name":"Timeless"}]}"#
        case "/3/tv/10":
            response = #"{"id":10,"name":"Timeless","overview":"Overview","first_air_date":"2016-10-03","genres":[],"networks":[],"seasons":[{"id":20,"episode_count":1,"name":"Season 1","season_number":1}],"content_ratings":{"results":[{"iso_3166_1":"BR","rating":"14"},{"iso_3166_1":"CA","rating":"PG"},{"iso_3166_1":"US","rating":"TV-14"}]}}"#
        case "/3/tv/10/season/1":
            response = #"{"id":20,"name":"Season 1","season_number":1,"overview":"Season","episodes":[{"id":30,"air_date":"2016-10-31","name":"The Alamo","episode_number":5,"overview":"Episode overview","production_code":"P5","crew":[]}]}"#
        default: fatalError("Unexpected TMDB fixture endpoint")
        }
        return try JSONDecoder().decode(type, from: Data(response.utf8))
    }
}
@main private struct TMDBTests {
    static func main() throws {
        let mixed = try ratings(#"[{"iso_3166_1":"BR","rating":"14"},{"iso_3166_1":"CA","rating":"PG"},{"iso_3166_1":"US","rating":"TV-14"}]"#)
        check(TVSearch.contentRating(mixed) == expected("TV-14"), "US TV-14 preferred over Brazil's 14 and Canadian PG")
        check(TVSearch.contentRating(Array(mixed.reversed())) == expected("TV-14"), "API country ordering does not select a different certificate")
        for spelling in ["14", "TV14", "TV-14", " tv 14 "] {
            let values = try ratings("[{\"iso_3166_1\":\"us\",\"rating\":\"\(spelling)\"}]")
            check(TVSearch.contentRating(values) == expected("TV-14"), "US-only TV prefix normalization")
        }
        let brazil = try ratings(#"[{"iso_3166_1":"BR","rating":"14"}]"#)
        check(TVSearch.contentRating(brazil) == nil, "Brazilian 14 is not reclassified as US or Canadian")
        for (country, value, label) in [("CA", "PG", "PG (CA-TV)"), ("CA", "14+", "14+"),
            ("GB", "12", "12 (UK)"), ("DE", "12", "FSK-12"), ("AU", "M", "M (AU-TV)"),
            ("IE", "MA", "MA (IE-TV)"), ("NZ", "G", "G (NZ-TV)")] {
            let values = try ratings("[{\"iso_3166_1\":\"\(country)\",\"rating\":\"\(value)\"}]")
            check(TVSearch.contentRating(values) == expected(label), "country-qualified fallback: \(country)")
        }
        let blankUS = try ratings(#"[{"iso_3166_1":"US","rating":""},{"iso_3166_1":"BR","rating":"14"},{"iso_3166_1":"CA","rating":"PG"}]"#)
        check(TVSearch.contentRating(blankUS) == expected("PG (CA-TV)"), "blank US certificate permits a correctly qualified fallback")
        check(TVSearch.contentRating([]) == nil, "missing certificates do not invent a rating")
        let recorder = Recorder()
        try FixtureSearch(show: "Timeless", delegate: recorder, season: 1, episode: 5).do_search()
        check(recorder.errors.isEmpty && recorder.results.count == 1, "TMDB TV search completes")
        let result = recorder.results[0]
        check(result[MZRatingTagIdent] as? NSNumber == expected("TV-14"), "selected certificate reaches episode metadata")
        check(result[MZTitleTagIdent] as? String == "The Alamo" && result[MZTVEpisodeTagIdent] as? Int == 5,
              "episode metadata is retained")
        print("TMDB fixtures passed (US selection, TV-14 aliases, country-qualified fallbacks, episode metadata).")
    }
}
