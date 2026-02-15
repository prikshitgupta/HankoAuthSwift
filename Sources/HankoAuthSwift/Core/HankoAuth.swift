//
//  HankoAuth.swift
//  HankoAuthSwift
//
//  Entry-point configuration for the Hanko Auth library
//

import Foundation

/// Configuration and entry point for HankoAuthSwift.
///
/// Call `HankoAuth.configure(...)` once at app launch before using any auth features.
///
/// ```swift
/// // In your App init or AppDelegate:
/// HankoAuth.configure(
///     url: URL(string: "https://your-hanko-instance.hanko.io")!,
///     relyingPartyId: "auth.yourapp.com"
/// )
/// ```
public enum HankoAuth {

    // MARK: - Stored Configuration

    nonisolated(unsafe) private static var _url: URL?
    nonisolated(unsafe) private static var _relyingPartyId: String?
    nonisolated(unsafe) private static var _keychainService: String = "com.hankoauthswift.session"
    nonisolated(unsafe) private static var _logEnabled: Bool = true

    // MARK: - Public Accessors

    /// The configured Hanko API base URL.
    public static var url: URL {
        guard let url = _url else {
            fatalError("[HankoAuth] Not configured. Call HankoAuth.configure(url:relyingPartyId:) before use.")
        }
        return url
    }

    /// The WebAuthn relying party identifier (must match Associated Domains).
    public static var relyingPartyId: String {
        guard let id = _relyingPartyId else {
            fatalError("[HankoAuth] Not configured. Call HankoAuth.configure(url:relyingPartyId:) before use.")
        }
        return id
    }

    /// The Keychain service identifier used for token storage.
    public static var keychainService: String { _keychainService }

    /// Whether debug logging is enabled.
    public static var logEnabled: Bool { _logEnabled }

    // MARK: - Setup

    /// Configure the Hanko Auth library. Call once at app startup.
    ///
    /// - Parameters:
    ///   - url: Your Hanko instance URL (e.g. `https://abc123.hanko.io`).
    ///   - relyingPartyId: WebAuthn relying party ID matching your Associated Domains.
    ///   - keychainService: Optional custom Keychain service ID. Defaults to `"com.hankoauthswift.session"`.
    ///   - enableLogging: Whether to print debug logs. Defaults to `true`.
    public static func configure(
        url: URL,
        relyingPartyId: String,
        keychainService: String = "com.hankoauthswift.session",
        enableLogging: Bool = true
    ) {
        _url = url
        _relyingPartyId = relyingPartyId
        _keychainService = keychainService
        _logEnabled = enableLogging
    }

    /// Internal logger — respects `logEnabled` flag.
    static func log(_ message: @autoclosure () -> String) {
        guard _logEnabled else { return }
        print("[HankoAuth] \(message())")
    }
}
