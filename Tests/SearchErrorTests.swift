//
//  SearchErrorTests.swift
//  MetaZTests
//

import XCTest
import MetaZKit

/// Answers every request with a server error
private class ServerErrorProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { return true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { return request }
    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 500, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("Error".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private class Owner: MZSearchProviderPlugin {}

private class Receiver: NSObject, MZSearchProviderDelegate {
    func searchProvider(_ provider: MZSearchProviderPlugin!, result: [Any]!) {}
}

class SearchErrorTests: XCTestCase {
    // TheSportsDB has the key in the path, TheMovieDb in the query
    let urls = ["https://example.com/api/v1/json/SECRET/searchevents.php?e=Name", "https://example.com/3/search/tv?api_key=SECRET&query=Name"]

    /// What reporting the error writes to MetaZ's log, which gets the standard output
    private func log(of error: Error) throws -> String {
        let delegate = DefaultSearchDelegate(owner: Owner(), delegate: Receiver())
        let pipe = Pipe()
        fflush(stdout)
        let original = dup(STDOUT_FILENO)
        dup2(pipe.fileHandleForWriting.fileDescriptor, STDOUT_FILENO)
        delegate.reportSearch(error: error)
        fflush(stdout)
        dup2(original, STDOUT_FILENO)
        close(original)
        pipe.fileHandleForWriting.closeFile()
        return try XCTUnwrap(String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8))
    }

    func testServerErrors() throws {
        URLProtocol.registerClass(ServerErrorProtocol.self)
        defer { URLProtocol.unregisterClass(ServerErrorProtocol.self) }
        for url in urls {
            XCTAssertThrowsError(try URLSession.dataSync(url: XCTUnwrap(URL(string: url)))) { error in
                let log = (try? self.log(of: error)) ?? ""
                XCTAssertFalse(log.contains("SECRET"), log)
                XCTAssertTrue(log.contains("example.com"), log)
                XCTAssertTrue(log.contains("500"), log)
            }
        }
    }

    func testSearchErrors() throws {
        for url_s in urls {
            let url = try XCTUnwrap(URL(string: url_s))
            for error in [SearchError.URLSession(url), .UTF8Decoding(url), .JSONDecoding(url, "Response"), .JSONEncoding(url)] {
                let log = try self.log(of: error)
                XCTAssertFalse(log.contains("SECRET"), log)
                XCTAssertTrue(log.contains("example.com"), log)
            }
            XCTAssertFalse(try log(of: SearchError.URL(url_s)).contains("SECRET"))
            XCTAssertTrue(try log(of: SearchError.JSONDecoding(url, "Response")).contains("Response"))
        }
    }
}
