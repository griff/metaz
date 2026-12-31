//
//  TheTVDBTests.swift
//  TheTVDBTests
//

import XCTest
import MetaZKit

private class Recorder: SearchProviderDelegate {
    var results = [[String: Any]]()
    var errors = [Error]()
    func reportSearch(results: [[String: Any]]) { self.results += results }
    func reportSearch(error: Error) { errors.append(error) }
    func searchFinished() {}
}

/// Answers requests from `responses`, by path or by path and page number.
private class FixtureSearch: Search {
    var urls = [URL]()
    var responses = [
        "/v4/search": #"{"data":[{"tvdb_id":"123"},{"tvdb_id":"invalid"}]}"#,
        "/v4/series/123/extended": #"""
            {"data":{"id":123,"name":"A & B + C?","slug":"show","overview":"Series overview",
            "contentRatings":[{"name":"12+","country":"deu"},{"name":"TV-PG","country":"usa"}],
            "originalNetwork":{"name":"Network"},"genres":[{"name":"Drama"},{"name":"Comedy"}],
            "characters":[{"peopleType":"Actor","personName":"Second","sort":2},{"peopleType":"Actor","personName":"First","sort":1}],
            "seasonTypes":[{"type":"official"},{"type":"dvd"}],
            "remoteIds":[{"sourceName":"IMDB","id":"tt123"}]}}
            """#,
        "/v4/series/123/episodes/dvd": #"{"data":{"episodes":[{"id":456,"seasonNumber":2,"number":3}]},"links":{"next":null}}"#,
        "/v4/series/123/episodes/official 0": #"""
            {"data":{"episodes":[{"id":456,"name":"Episode One","seasonNumber":1,"number":1,"overview":"Overview","aired":"2024-01-02"}]},
            "links":{"next":"https://api4.thetvdb.com/v4/series/123/episodes/official?page=1"}}
            """#,
        "/v4/series/123/episodes/official 1": #"""
            {"data":{"episodes":[{"id":457,"name":"Episode Two","seasonNumber":1,"number":2},{"id":458,"name":null,"seasonNumber":1,"number":3}]},
            "links":{"next":null}}
            """#,
        "/v4/episodes/456/extended": #"""
            {"data":{"id":456,"productionCode":"P1","remoteIds":[{"sourceName":"IMDB","id":"tt456"}],
            "characters":[{"peopleType":"Director","personName":"Director One"},{"peopleType":"Writer","personName":"Writer One"}]}}
            """#,
        "/v4/episodes/457/extended": #"{"data":{"id":457}}"#
    ]

    override func request<T>(_ url: URL, type: T.Type) throws -> T? where T: Decodable {
        if isCanceled { throw SearchError.Canceled }
        urls.append(url)
        let page = query(url, "page") ?? ""
        guard let response = responses["\(url.path) \(page)"] ?? responses[url.path] else {
            XCTFail("Unexpected request: \(url)")
            return nil
        }
        return try JSONDecoder().decode(type, from: Data(response.utf8))
    }

    func query(_ url: URL, _ name: String) -> String? {
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }
}

/// Answers logins with a token that is named after the number of logins
private class LoginProtocol: URLProtocol {
    static var logins = [[String: String]]()
    override class func canInit(with request: URLRequest) -> Bool { return true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { return request }
    override func startLoading() {
        var body = Data(), buffer = [UInt8](repeating: 0, count: 1000)
        let stream = request.httpBodyStream!
        stream.open()
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { body.append(contentsOf: buffer[..<count]) }
        LoginProtocol.logins.append((try? JSONDecoder().decode([String: String].self, from: body)) ?? [:])
        let expires = Data(#"{"exp":\#(Date().timeIntervalSince1970 + 1000)}"#.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"status":"success","data":{"token":"\#(LoginProtocol.logins.count).\#(expires).x"}}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

class TheTVDBTests: XCTestCase {
    private let recorder = Recorder()

    private func search(season: Int? = nil, episode: Int? = nil) throws -> FixtureSearch {
        let search = FixtureSearch(show: "A & B + C?", delegate: recorder, season: season, episode: episode)
        try search.do_search()
        XCTAssertTrue(recorder.errors.isEmpty, "\(recorder.errors)")
        return search
    }

    func testSpecialCharactersInTheName() throws {
        let search = try self.search()
        XCTAssertEqual(search.query(search.urls[0], "query"), "A & B + C?")
    }

    func testAllPagesAreRead() throws {
        _ = try search()
        // The third episode has no title
        XCTAssertEqual(recorder.results.map { $0[MZTitleTagIdent] as? String }, ["Episode One", "Episode Two"])
    }

    func testSeasonAndEpisode() throws {
        let search = try self.search(season: 1, episode: 2)
        XCTAssertEqual(recorder.results.map { $0[MZTitleTagIdent] as? String }, ["Episode Two"])
        for url in search.urls where url.path.hasSuffix("/official") {
            XCTAssertEqual(search.query(url, "season"), "1")
            XCTAssertEqual(search.query(url, "episodeNumber"), "2")
        }
    }

    func testShowDetails() throws {
        _ = try search()
        let result = try XCTUnwrap(recorder.results.first)
        XCTAssertEqual(result[MZTVShowTagIdent] as? String, "A & B + C?")
        XCTAssertEqual(result[MZTVNetworkTagIdent] as? String, "Network")
        XCTAssertEqual(result[MZGenreTagIdent] as? String, "Drama, Comedy")
        XCTAssertEqual(result[MZActorsTagIdent] as? String, "First, Second")
        XCTAssertEqual(result[MZRatingTagIdent] as? NSNumber, Search.tvRating(from: [("usa", "TV-PG")]))
        XCTAssertNotNil(result[MZRatingTagIdent])
    }

    func testEpisodeDetails() throws {
        _ = try search(season: 1)
        let result = try XCTUnwrap(recorder.results.first)
        XCTAssertEqual(result[MZTVSeasonTagIdent] as? Int, 1)
        XCTAssertEqual(result[MZTVEpisodeTagIdent] as? Int, 1)
        XCTAssertEqual(result[MZDVDSeasonTagIdent] as? Int, 2)
        XCTAssertEqual(result[MZDVDEpisodeTagIdent] as? Int, 3)
        XCTAssertEqual(result[MZShortDescriptionTagIdent] as? String, "Overview")
        XCTAssertEqual(result[MZIMDBTagIdent] as? String, "tt456")
        XCTAssertEqual(result[MZDirectorTagIdent] as? String, "Director One")
        XCTAssertEqual(result[MZScreenwriterTagIdent] as? String, "Writer One")
        XCTAssertEqual(result[MZTVEpisodeIDTagIdent] as? String, "P1")
        // Shown in the default time zone, so it must be the right day there
        let date = try XCTUnwrap(result[MZDateTagIdent] as? Date)
        XCTAssertEqual(Calendar.current.dateComponents([.year, .month, .day], from: date), DateComponents(year: 2024, month: 1, day: 2))
    }

    func testMissingEpisodeDetailsUseTheShow() throws {
        _ = try search(season: 1, episode: 2)
        let result = try XCTUnwrap(recorder.results.first)
        XCTAssertEqual(result[MZShortDescriptionTagIdent] as? String, "Series overview")
        XCTAssertEqual(result[MZIMDBTagIdent] as? String, "tt123")
        XCTAssertNil(result[MZDateTagIdent])
    }

    func testCanceling() {
        let search = FixtureSearch(show: "Show", delegate: recorder)
        search.cancel()
        XCTAssertThrowsError(try search.do_search()) {
            guard case SearchError.Canceled = $0 else { return XCTFail("\($0)") }
        }
        XCTAssertTrue(recorder.results.isEmpty)
    }

    func testEnteredAPIKeyIsUsed() {
        let defaults = UserDefaults.standard
        URLProtocol.registerClass(LoginProtocol.self)
        defer {
            URLProtocol.unregisterClass(LoginProtocol.self)
            defaults.removeObject(forKey: Token.apiKeyDefault)
            defaults.removeObject(forKey: Token.pinDefault)
        }
        let provider = Token.TokenProvider()
        // The PIN belongs to the entered key
        defaults.set("1234", forKey: Token.pinDefault)
        let first = provider.token?.value
        XCTAssertNotNil(first)
        XCTAssertEqual(provider.token?.value, first)
        // A token is only for the key it was made with
        defaults.set(" own-key ", forKey: Token.apiKeyDefault)
        XCTAssertNotEqual(provider.token?.value, first)
        defaults.removeObject(forKey: Token.pinDefault)
        XCTAssertNotNil(provider.token)
        XCTAssertEqual(LoginProtocol.logins, [["apikey": ""], ["apikey": "own-key", "pin": "1234"], ["apikey": "own-key"]])
    }

    func testLoginResponse() throws {
        let login = try JSONDecoder().decode(LoginResponseJSON.self, from: Data(#"{"status":"success","data":{"token":"test-token"}}"#.utf8))
        XCTAssertEqual(login.data.token, "test-token")
    }
}
