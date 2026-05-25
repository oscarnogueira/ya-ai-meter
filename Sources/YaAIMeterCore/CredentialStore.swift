import Foundation
import Security

public struct ClaudeCredentials: Equatable, Sendable {
    public let accessToken: String
    public let expiresAt: Date?
}

public protocol CredentialStore: Sendable {
    func read() throws -> ClaudeCredentials
}

/// Parses the JSON stored under the `Claude Code-credentials` Keychain item.
/// `expiresAt` is epoch milliseconds when present.
public func parseClaudeCredentials(_ data: Data) throws -> ClaudeCredentials {
    guard
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let oauth = root["claudeAiOauth"] as? [String: Any],
        let token = oauth["accessToken"] as? String, !token.isEmpty
    else { throw UsageError.notLoggedIn }

    var expiry: Date?
    if let ms = oauth["expiresAt"] as? Double {
        expiry = Date(timeIntervalSince1970: ms / 1000)
    } else if let ms = oauth["expiresAt"] as? Int {
        expiry = Date(timeIntervalSince1970: Double(ms) / 1000)
    }
    return ClaudeCredentials(accessToken: token, expiresAt: expiry)
}

/// Reads service "Claude Code-credentials" from the login keychain.
public struct KeychainCredentialStore: CredentialStore {
    public init() {}
    public func read() throws -> ClaudeCredentials {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Claude Code-credentials",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            throw UsageError.notLoggedIn
        }
        return try parseClaudeCredentials(data)
    }
}
