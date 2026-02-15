//
//  HankoSessionManager.swift
//  HankoAuthSwift
//
//  Observable session state manager with Keychain persistence
//

import SwiftUI

/// Manages the Hanko auth session — token, email, and authentication state.
///
/// Uses `@Observable` for SwiftUI reactivity. Persists via Keychain + UserDefaults.
///
/// ```swift
/// // Check auth state:
/// if HankoSessionManager.shared.isAuthenticated { ... }
///
/// // Observe in SwiftUI:
/// @State private var session = HankoSessionManager.shared
/// ```
@Observable
public final class HankoSessionManager: @unchecked Sendable {
    public static let shared = HankoSessionManager()

    // MARK: - State

    public private(set) var isAuthenticated = false
    public private(set) var token: String?
    public private(set) var email: String?

    private init() {
        // Restore session from Keychain + UserDefaults
        if let stored = HankoKeychainStore.getToken() {
            token = stored
            email = UserDefaults.standard.string(forKey: "hankoauth.email")
            isAuthenticated = true
            HankoAuth.log("Restored session from Keychain")
        }
    }

    // MARK: - Actions

    /// Save token and optionally email after successful login.
    public func login(token: String, email: String? = nil) {
        HankoKeychainStore.save(token: token)
        self.token = token
        if let email {
            self.email = email
            UserDefaults.standard.set(email, forKey: "hankoauth.email")
        }
        isAuthenticated = true
        HankoAuth.log("Session saved")
    }

    /// Clear session and remove stored credentials.
    public func logout() {
        HankoKeychainStore.deleteToken()
        UserDefaults.standard.removeObject(forKey: "hankoauth.email")
        token = nil
        email = nil
        isAuthenticated = false
        HankoAuth.log("Session cleared")
    }
}
