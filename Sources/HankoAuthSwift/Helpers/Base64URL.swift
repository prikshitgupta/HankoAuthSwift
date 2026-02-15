//
//  Base64URL.swift
//  HankoAuthSwift
//
//  URL-safe Base64 encoding/decoding for WebAuthn
//

import Foundation

/// Helpers for URL-safe Base64 encoding used by WebAuthn / Hanko passkey flows.
public enum Base64URL {

    /// Decode a URL-safe Base64 string to `Data`.
    public static func decode(_ string: String) -> Data? {
        var base64 = string
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        // Add padding
        base64 = base64.padding(
            toLength: ((base64.count + 3) / 4) * 4,
            withPad: "=",
            startingAt: 0
        )
        return Data(base64Encoded: base64)
    }

    /// Encode `Data` to a URL-safe Base64 string (no padding).
    public static func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
