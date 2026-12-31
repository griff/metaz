//
//  Token.swift
//  TheTVDB
//
//  Created by Brian Olsen on 21/02/2020.
//

import Foundation
import MetaZKit

class Token {
    /// User defaults holding the key and PIN entered in the plugin's settings
    static let apiKeyDefault = "TheTVDBAPIKey"
    static let pinDefault = "TheTVDBPIN"

    /// What to log in with. `pin` is only for keys that need a subscriber's PIN.
    struct Credentials : Codable, Equatable {
        let apikey: String
        let pin: String?
    }

    /// The key entered in the plugin's settings, else the one MetaZ was built with
    static var credentials : Credentials {
        let entered = { (key: String) -> String? in
            guard let value = UserDefaults.standard.string(forKey: key)?.normalize(), !value.isEmpty
                else { return nil }
            return value
        }
        guard let key = entered(apiKeyDefault)
            else { return Credentials(apikey: builtInAPIKey, pin: nil) }
        return Credentials(apikey: key, pin: entered(pinDefault))
    }

    /// TheTVDB v4 project API key, injected into the plugin's Info.plist at
    /// build time from the gitignored Plugins/TheTVDB/Secrets.xcconfig (see
    /// Secrets.xcconfig.example). Keys issued for the retired v2/v3 API are not
    /// accepted by v4.
    private static var builtInAPIKey: String {
        let key = Bundle(for: Token.self).object(forInfoDictionaryKey: "TheTVDBAPIKey") as? String
        return key?.trimmingCharacters(in: .whitespaces) ?? ""
    }
    
    let value: String
    let exp : Date
    
    class TokenData : Codable {
        public let exp: TimeInterval
    }
    
    public class TokenProvider {
        private let tokenQueue : DispatchQueue
        private var currentToken : Token?
        private var currentCredentials : Credentials?
        
        init() {
            tokenQueue = DispatchQueue(label: "io.metaz.TheTVDBTokenQueue")
            // Earlier versions saved the token, but not which key it was for
            UserDefaults.standard.removeObject(forKey: "TheTVDB4")
        }
        
        public var token: Token? {
            get {
                return tokenQueue.sync {
                    let credentials = Token.credentials
                    if let result = currentToken, result.valid(), credentials == currentCredentials {
                        return result
                    } else if let result = login(credentials) {
                        currentToken = result
                        currentCredentials = credentials
                        return result
                    } else {
                        return nil
                    }
                }
            }
        }
        
        private func login(_ credentials: Credentials) -> Token? {
            guard let key = try? JSONEncoder().encode(credentials)
                else { return nil }
            guard let url = URL(string: "\(Search.basePath)/login") else { return nil }
            let headers = ["Content-Type": "application/json",
                           "Accept": "application/json"]
            guard let data = try? URLSession.dataSync(url: url,
                                                      method: "POST",
                                                      body: key,
                                                      headers: headers)
                else { return nil }
            guard let response = try? JSONDecoder().decode(LoginResponseJSON.self, from: data)
                else { return nil }
            return Token(response.data.token)
        }
        
    }
    
    public static let shared = TokenProvider()
    
    init(_ key: String) {
        value = key
        if let parsed = Token.parse(token: key) {
            exp = parsed
        } else {
            exp = Date.distantPast
        }
    }
    
    static func parse(token: String) -> Date? {
        guard let data = token.split(separator: ".").safeGet(index: 1) else { return nil }
        guard let jwt = Data(base64URLEncoded: String(data)) else { return nil }
        guard let td = try? JSONDecoder().decode(TokenData.self, from: jwt) else { return nil }
        return Date(timeIntervalSince1970: td.exp)
    }
    
    func valid() -> Bool {
        return Date() < self.exp
    }
}
