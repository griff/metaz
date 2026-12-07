//
//  Token.swift
//  TheTVDB
//
//  Created by Brian Olsen on 21/02/2020.
//

import Foundation
import MetaZKit

class Token {
    /// TheTVDB v4 project API key, injected into the plugin's Info.plist at
    /// build time from the gitignored Plugins/TheTVDB/Secrets.xcconfig (see
    /// Secrets.xcconfig.example). Keys issued for the retired v2/v3 API are not
    /// accepted by v4.
    public static var API_KEY: String {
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
        
        init() {
            tokenQueue = DispatchQueue(label: "io.metaz.TheTVDBTokenQueue")
            if let token = UserDefaults.standard.string(forKey: "TheTVDB4") {
                currentToken = Token(token)
            }
        }
        
        public var token: Token? {
            get {
                return tokenQueue.sync {
                    if let result = currentToken, result.valid() {
                        return result
                    } else if let result = login() {
                        UserDefaults.standard.set(result.value, forKey: "TheTVDB4")
                        currentToken = result
                        return result
                    } else {
                        return nil
                    }
                }
            }
        }
        
        private func login() -> Token? {
            struct Login : Codable {
                let apikey: String
            }
            guard let key = try? JSONEncoder().encode(Login(apikey: Token.API_KEY))
                else { return nil }
            guard let url = URL(string: "\(Search.basePath)/login") else { return nil }
            let headers = ["Content-Type": "application/json",
                           "Accept": "application/json"]
            guard let data_o = try? URLSession.dataSync(url: url,
                                                        method: "POST",
                                                        body: key,
                                                        headers: headers)
                else { return nil }
            guard let data = data_o else { return nil }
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
