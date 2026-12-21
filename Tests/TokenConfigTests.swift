import Cocoa
import MetaZKit

private final class Recorder: SearchProviderDelegate {
    func reportSearch(results: [[String: Any]]) {}
    func reportSearch(error: Error) {}
    func searchFinished() {}
}
@main struct TokenConfigTests {
    static func main() throws {
        precondition(Token.projectAPIKey(environment: [:], bundleInfo: [:]) == nil)
        precondition(Token.projectAPIKey(environment: [:], bundleInfo: ["MZTVDBProjectAPIKey": " fixture-project "]) == "fixture-project")
        precondition(Token.projectAPIKey(environment: ["TVDB_API_KEY": "development-key"], bundleInfo: ["MZTVDBProjectAPIKey": "publisher-key"]) == "development-key")
        precondition(Token.projectAPIKey(environment: ["TVDB_API_KEY": " "], bundleInfo: ["MZTVDBProjectAPIKey": "publisher-key"]) == "publisher-key")
        precondition(Token.projectAPIKey(environment: [:], bundleInfo: ["TheTVDBAPIKey": "legacy-publisher-key"]) == "legacy-publisher-key")
        precondition(Token.projectAPIKey(environment: [:], bundleInfo: ["TheTVDBAPIKey": "$(TVDB_API_KEY)"]) == nil)
        let search = Search(show: "example", delegate: Recorder())
        for value in ["https://evil.example/v4/search", "http://api4.thetvdb.com/v4/search", "https://api4.thetvdb.com:444/v4/search"] {
            do {
                let _: DataJSON<[SearchResultJSON]>? = try search.request(URL(string: value)!, type: DataJSON<[SearchResultJSON]>.self)
                fatalError("Unexpected token destination accepted")
            } catch SearchError.URL {}
        }
        print("TVDB credential configuration passed (publisher config, development override, legacy Xcode key, URL restrictions).")
    }
}
