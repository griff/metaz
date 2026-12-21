import Foundation
import Security
import MetaZKit

enum TVDBCredentialError: LocalizedError {
    case missingCredentials, invalidResponse, keychain(OSStatus)
    var errorDescription: String? {
        switch self {
        case .missingCredentials: return "This build has no TheTVDB project API key. The app publisher must configure it; individual users do not need their own API key."
        case .invalidResponse: return "TheTVDB could not authenticate this project. Its access may be pending approval, or its access model may require a subscriber PIN."
        case .keychain(let status): return "Unable to access TheTVDB credentials in Keychain (\(status))."
        }
    }
}

private struct CredentialLoginResponse: Decodable {
    struct Payload: Decodable { let token: String }
    let status: String
    let data: Payload
}

class Token {
    static let shared = Token()
    private let queue = DispatchQueue(label: "io.metaz.TheTVDB4Token")
    private var current: String?
    private var expires = Date.distantPast
    private static let service = "io.metaz.TheTVDB4"

    // A project key is supplied by the publisher, not collected from individual users.
    // The explicit inputs also let tests verify precedence without accessing Keychain.
    static func projectAPIKey(environment: [String: String] = ProcessInfo.processInfo.environment,
                              bundleInfo: [String: Any] = Bundle(for: Plugin.self).infoDictionary ?? [:]) -> String? {
        for candidate in [environment["TVDB_API_KEY"], bundleInfo["MZTVDBProjectAPIKey"] as? String, bundleInfo["TheTVDBAPIKey"] as? String] {
            if let value = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty, !value.hasPrefix("$(") {
                return value
            }
        }
        return nil
    }

    static func subscriberPIN() -> String? {
        var result: CFTypeRef?
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service, kSecAttrAccount as String: "pin",
            kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func savePIN(_ value: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service, kSecAttrAccount as String: "pin"]
        let status: OSStatus
        if value.isEmpty {
            status = SecItemDelete(query as CFDictionary)
        } else {
            let update = [kSecValueData as String: Data(value.utf8)]
            let updated = SecItemUpdate(query as CFDictionary, update as CFDictionary)
            if updated == errSecItemNotFound {
                var item = query.merging(update) { _, new in new }
                item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
                status = SecItemAdd(item as CFDictionary, nil)
            } else { status = updated }
        }
        guard status == errSecSuccess || (value.isEmpty && status == errSecItemNotFound)
            else { throw TVDBCredentialError.keychain(status) }
        shared.invalidate()
    }

    func invalidate() { queue.sync { current = nil; expires = .distantPast } }

    func token() throws -> String {
        return try queue.sync {
            if let value = current, Date() < expires { return value }
            let env = ProcessInfo.processInfo.environment
            guard let key = Token.projectAPIKey()
                else { throw TVDBCredentialError.missingCredentials }
            var login = ["apikey": key]
            if let pin = env["TVDB_PIN"] ?? Token.subscriberPIN(), !pin.isEmpty { login["pin"] = pin }
            let body = try JSONEncoder().encode(login)
            let url = URL(string: "\(Search.basePath)/login")!
            guard let data = try URLSession.dataSync(url: url, method: "POST", body: body,
                    headers: ["Content-Type": "application/json", "Accept": "application/json"],
                    cachePolicy: .reloadIgnoringLocalCacheData),
                  let response = try? JSONDecoder().decode(CredentialLoginResponse.self, from: data),
                  response.status == "success", !response.data.token.isEmpty
                else { throw TVDBCredentialError.invalidResponse }
            current = response.data.token
            // Tokens last one month; refresh early, without persisting the bearer token.
            expires = Date().addingTimeInterval(24 * 60 * 60)
            return response.data.token
        }
    }
}
