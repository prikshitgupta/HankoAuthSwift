//
//  HankoError.swift
//  HankoAuthSwift
//
//  Hanko API error model + user-friendly mappings
//

import Foundation

/// Error returned by the Hanko Flow API.
public struct HankoError: Codable, Error, Sendable {
    public let code: String
    public let message: String

    /// User-friendly message mapped from Hanko error codes.
    public var friendlyMessage: String {
        switch code {
        // Form / input errors
        case "form_data_invalid":
            return "Please check your input and try again."
        case "value_invalid":
            return "The value you entered is invalid."
        case "value_missing", "value_required":
            return "Please fill in all required fields."
        case "value_too_short":
            return "Input is too short."
        case "value_too_long":
            return "Input is too long."

        // Auth errors
        case "passcode_invalid":
            return "Incorrect code. Please try again."
        case "passcode_max_attempts_reached":
            return "Too many attempts. Please request a new code."
        case "password_invalid":
            return "Incorrect password. Please try again."
        case "password_too_short":
            return "Password is too short."
        case "password_too_long":
            return "Password is too long."

        // Account errors
        case "not_found", "user_not_found":
            return "Account not found. Please check your email."
        case "user_conflict", "email_already_exists":
            return "An account with this email already exists."
        case "rate_limit_exceeded":
            return "Too many requests. Please wait a moment."
        case "unauthorized":
            return "Session expired. Please sign in again."
        case "flow_expired":
            return "Session expired. Please start over."

        // Passkey errors
        case "webauthn_failed", "webauthn_error":
            return "Passkey verification failed. Please try again."

        default:
            if message.contains("_") || message.count < 3 {
                return "Something went wrong. Please try again."
            }
            return message
        }
    }
}

// MARK: - Service Errors

/// Errors thrown by `HankoClient`.
public enum HankoServiceError: LocalizedError, Sendable {
    case notConfigured
    case invalidResponse
    case missingCSRFToken
    case invalidActionURL
    case actionNotFound(String)
    case flowError(HankoError)

    public var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "HankoAuth is not configured. Call HankoAuth.configure() first."
        case .invalidResponse:
            return "Invalid server response"
        case .missingCSRFToken:
            return "Session expired. Please try again."
        case .invalidActionURL:
            return "Invalid action URL"
        case .actionNotFound(let name):
            return "Action '\(name)' not available"
        case .flowError(let error):
            return error.friendlyMessage
        }
    }
}

// MARK: - Passkey Errors

/// Errors from native passkey operations.
public enum HankoPasskeyError: LocalizedError, Sendable {
    case invalidCredential
    case cancelled
    case notSupported
    case noCreationOptions

    public var errorDescription: String? {
        switch self {
        case .invalidCredential: "Invalid passkey credential"
        case .cancelled: "Passkey authentication was cancelled"
        case .notSupported: "Passkeys are not supported on this device"
        case .noCreationOptions: "No passkey creation options received"
        }
    }
}

// MARK: - User-Friendly Error Extension

public extension Error {
    /// User-friendly message for display in alerts/UI.
    var hankoUserMessage: String {
        if let hanko = self as? HankoServiceError {
            return hanko.errorDescription ?? "Something went wrong."
        }
        if let passkey = self as? HankoPasskeyError {
            return passkey.errorDescription ?? "Passkey error."
        }

        // Network errors
        if let urlError = self as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost:
                return "No internet connection. Please check your network."
            case .timedOut:
                return "Request timed out. Please try again."
            case .cannotFindHost, .cannotConnectToHost:
                return "Unable to reach the server. Please try again later."
            case .secureConnectionFailed:
                return "Secure connection failed. Please try again."
            default:
                return "Network error. Please check your connection."
            }
        }

        // JSON decoding
        if self is DecodingError {
            return "Unexpected response from server. Please try again."
        }

        // ASAuthorization errors (passkey)
        let nsError = self as NSError
        if nsError.domain == "com.apple.AuthenticationServices.AuthorizationError" {
            switch nsError.code {
            case 1000: return "" // Cancelled
            case 1001: return "Passkeys are not available on this device."
            case 1004: return "Passkey authentication failed. Please try again."
            default: return "Authentication error. Please try again."
            }
        }

        return "Something went wrong. Please try again."
    }
}
