import Cocoa
import MetaZKit

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { fatalError(message) }
}
final class Recorder: SearchProviderDelegate {
    var results = [[String: Any]]()
    var errors = [Error]()
    func reportSearch(results: [[String: Any]]) { self.results += results }
    func reportSearch(error: Error) { errors.append(error) }
    func searchFinished() {}
}
final class FixtureSearch: Search {
    var urls = [URL]()
    override func request<T>(_ url: URL, type: T.Type) throws -> T? where T: Decodable {
        urls.append(url)
        let response: String
        switch url.path {
        case "/v4/search":
            check(URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first!.value == "A & B + C?", "query encoding")
            response = #"{"status":"success","data":[{"tvdb_id":"123"},{"tvdb_id":"invalid"}]}"#
        case "/v4/series/123/extended":
            response = #"{"status":"success","data":{"id":123,"name":"A & B + C?","slug":"show","contentRatings":[{"name":"12+","country":"deu"},{"name":"TV-PG","country":"usa"}],"overview":"Series overview","originalNetwork":{"name":"Network"},"genres":[{"name":"Drama"}],"characters":[{"peopleType":"Actor","personName":"Actor One"}],"remoteIds":[{"sourceName":"IMDB","id":"tt123"}]}}"#
        case "/v4/series/123/episodes/dvd":
            response = #"{"status":"success","data":{"episodes":[{"id":456,"seasonNumber":2,"number":3}]},"links":{"next":null}}"#
        case "/v4/series/123/episodes/official/eng":
            let page = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "page" }!.value!
            response = page == "0" ? #"{"status":"success","data":{"episodes":[{"id":456,"name":"Episode One","seasonNumber":1,"number":1,"overview":"English overview"}]},"links":{"next":"https://api4.thetvdb.com/v4/series/123/episodes/official/eng?page=1"}}"# : #"{"status":"success","data":{"episodes":[{"id":457,"name":"Episode Two","seasonNumber":1,"number":2}]},"links":{"next":null}}"#
        case "/v4/episodes/456/extended":
            response = #"{"status":"success","data":{"id":456,"name":null,"seasonNumber":1,"number":1,"aired":"2024-01-02","productionCode":"P1","contentRatings":[{"name":"TV-14","country":"usa"}],"characters":[{"peopleType":"Director","personName":"Director One"},{"peopleType":"Writer","personName":"Writer One"}],"remoteIds":[{"sourceName":"IMDB","id":"tt456"}]}}"#
        case "/v4/episodes/457/extended":
            response = #"{"status":"success","data":{"id":457,"name":"Episode Two","seasonNumber":1,"number":2}}"#
        default: fatalError("Unexpected v4 endpoint: \(url)")
        }
        return try JSONDecoder().decode(type, from: Data(response.utf8))
    }
}
@main struct TVDBTests {
    static func main() throws {
        let recorder = Recorder()
        let search = FixtureSearch(show: "A & B + C?", delegate: recorder)
        try search.do_search()
        check(recorder.errors.isEmpty, "v4 fixture decoding")
        check(recorder.results.count == 2, "string search IDs and pagination")
        let first = recorder.results[0]
        check(first[MZTitleTagIdent] as? String == "Episode One", "null detail title falls back to translated summary")
        check(first[MZShortDescriptionTagIdent] as? String == "English overview", "overview fallback")
        check(first[MZIMDBTagIdent] as? String == "tt456", "episode external ID")
        check(first[MZDVDSeasonTagIdent] as? Int == 2 && first[MZDVDEpisodeTagIdent] as? Int == 3, "DVD numbering preserved")
        check(first[MZDirectorTagIdent] as? String == "Director One", "director mapping")
        check(first[MZScreenwriterTagIdent] as? String == "Writer One", "writer mapping")
        check(first[MZDateTagIdent] is Date, "release date")
        let ratingTag = MZTag.lookup(withIdentifier: MZRatingTagIdent)!
        check(first[MZRatingTagIdent] as? NSNumber == ratingTag.object(from: "TV-14") as? NSNumber, "episode certificate overrides series")
        check(recorder.results[1][MZRatingTagIdent] as? NSNumber == ratingTag.object(from: "TV-PG") as? NSNumber, "supported US certificate selected after unsupported German certificate")
        let matches = try JSONDecoder().decode([SearchResultJSON].self, from: Data(#"[{"tvdb_id":"75657","name":"Timeless","year":"2005"},{"tvdb_id":"311713","name":"Timeless (2016)","year":"2016"},{"tvdb_id":"1","name":"A Timeless Story","year":"2016"}]"#.utf8))
        check(Search.orderedMatches(matches, show: "Timeless", year: 2016).map { $0.tvdb_id } == ["311713", "75657", "1"], "year disambiguates exact series names without discarding alternatives")
        check(Search.orderedMatches(matches, show: "Timeless", year: 2017).first?.tvdb_id == "311713", "later episode date still prioritizes the newer same-name series")
        let canceled = FixtureSearch(show: "A & B + C?", delegate: Recorder()); canceled.cancel()
        do { try canceled.do_search(); fatalError("expected cancellation") } catch SearchError.Canceled {}
        let login = try JSONDecoder().decode(DataJSON<LoginJSON>.self, from: Data(#"{"status":"success","data":{"token":"test-token"}}"#.utf8))
        check(login.data.token == "test-token", "nested login envelope")
        print("TheTVDB v4 fixtures passed (pagination, metadata, DVD order, nulls, cancellation, URL restrictions).")
    }
}
