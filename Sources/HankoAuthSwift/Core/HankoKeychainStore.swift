//
//  HankoKeychainStore.swift
//  HankoAuthSwift
//
//  Secure JWT token storage via iOS Keychain
//

import Foundation
import Security

/// Keychain-based secure storage for the Hanko auth session token.
public enum HankoKeychainStore {
    private static var service: String { HankoAuth.keychainService }
    private static let account = "auth-token"

    // MARK: - Negative cases first

    /// Delete the stored token.
    public static func deleteToken() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }

    /// Retrieve the stored token, or `nil` if none exists.
    public static func getToken() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Positive case

    /// Save a token securely. Overwrites any existing token.
    public static func save(token: String) {
        deleteToken()
        guard let data = token.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        SecItemAdd(query as CFDictionary, nil)
    }
}
