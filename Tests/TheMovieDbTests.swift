//
//  TheMovieDbTests.swift
//  TheMovieDbTests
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

private class FixtureSearch: TVSearch {
    var urls = [URL]()

    override func request<T>(_ url: URL, type: T.Type) throws -> T? where T: Decodable {
        urls.append(url)
        let response: String
        switch url.path {
        case "/3/search/tv":
            response = #"{"page":1,"total_pages":1,"total_results":1,"results":[{"id":10,"name":"A & B"}]}"#
        case "/3/tv/10":
            response = #"""
                {"id":10,"name":"A & B","overview":"Overview","first_air_date":"2016-10-03","genres":[],"networks":[],
                "seasons":[{"id":20,"episode_count":2,"name":"Season 1","season_number":1}],
                "content_ratings":{"results":[{"iso_3166_1":"BR","rating":"14"},{"iso_3166_1":"CA","rating":"PG"},{"iso_3166_1":"US","rating":"TV-14"}]}}
                """#
        case "/3/tv/10/season/1":
            response = #"""
                {"id":20,"name":"Season 1","season_number":1,"overview":"Season","episodes":[
                {"id":30,"air_date":"2016-10-31","name":"One","episode_number":1,"overview":"\"\"Trash Day\"\" at last","production_code":"P1","crew":[]},
                {"id":31,"air_date":"2016-11-07","name":"Two","episode_number":2,"overview":"Second","production_code":null,"crew":[]}]}
                """#
        default:
            XCTFail("Unexpected request: \(url.path)")
            return nil
        }
        return try JSONDecoder().decode(type, from: Data(response.utf8))
    }
}

/// Answers every request with no results
private class RequestRecorder: URLProtocol {
    static var requests = [URLRequest]()
    override class func canInit(with request: URLRequest) -> Bool { return true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { return request }
    override func startLoading() {
        RequestRecorder.requests.append(request)
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"page":1,"total_pages":1,"total_results":0,"results":[]}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

class TheMovieDbTests: XCTestCase {
    private let recorder = Recorder()

    private func search() throws -> FixtureSearch {
        let search = FixtureSearch(show: "A & B", delegate: recorder, season: 1)
        try search.do_search()
        XCTAssertTrue(recorder.errors.isEmpty, "\(recorder.errors)")
        return search
    }

    func testSpecialCharactersInTheName() throws {
        let url = try XCTUnwrap(try search().urls.first)
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "query" }
        XCTAssertEqual(query?.value, "A & B")
    }

    func testEnteredTokenIsUsed() throws {
        URLProtocol.registerClass(RequestRecorder.self)
        defer {
            URLProtocol.unregisterClass(RequestRecorder.self)
            UserDefaults.standard.removeObject(forKey: Plugin.accessTokenDefault)
        }
        let requests = { () throws -> [URLRequest] in
            RequestRecorder.requests = []
            try TVSearch(show: "Show", delegate: self.recorder).do_search()
            try MovieSearch(title: "Movie", delegate: self.recorder).do_search()
            _ = Configuration().value
            XCTAssertEqual(RequestRecorder.requests.count, 3)
            return RequestRecorder.requests
        }
        for request in try requests() {
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            XCTAssertTrue(request.url!.query!.contains("api_key="))
        }
        UserDefaults.standard.set(" own-token ", forKey: Plugin.accessTokenDefault)
        for request in try requests() {
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer own-token")
            XCTAssertFalse(request.url!.absoluteString.contains("api_key"))
            XCTAssertFalse(request.url!.absoluteString.contains("own-token"))
        }
    }

    func testEpisodes() throws {
        _ = try search()
        XCTAssertEqual(recorder.results.map { $0[MZTitleTagIdent] as? String }, ["One", "Two"])
        XCTAssertEqual(recorder.results.map { $0[MZTVEpisodeTagIdent] as? Int }, [1, 2])
        XCTAssertEqual(recorder.results.map { $0[MZTVShowTagIdent] as? String }, ["A & B", "A & B"])
    }

    func testMissingProductionCode() throws {
        _ = try search()
        XCTAssertEqual(recorder.results.map { $0[MZTVEpisodeIDTagIdent] as? String }, ["P1", nil])
    }

    func testDoubledQuotationMarks() throws {
        _ = try search()
        XCTAssertEqual(recorder.results.first?[MZShortDescriptionTagIdent] as? String, "\"Trash Day\" at last")
    }

    func testUSRatingIsPreferred() throws {
        _ = try search()
        let expected = Search.tvRating(from: [("US", "TV-14")])
        XCTAssertNotNil(expected)
        XCTAssertEqual(recorder.results.map { $0[MZRatingTagIdent] as? NSNumber }, [expected, expected])
    }
}
