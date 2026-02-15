//
//  HankoFlowState.swift
//  HankoAuthSwift
//
//  Core Hanko Flow API response model
//

import Foundation

/// Represents the current state of a Hanko authentication flow.
public struct HankoFlowState: Codable, Sendable {
    public let name: String
    public let status: Int
    public let csrfToken: String
    public let payload: HankoPayload?
    public let actions: [String: HankoAction]?
    public let error: HankoError?

    enum CodingKeys: String, CodingKey {
        case name, status, payload, actions, error
        case csrfToken = "csrf_token"
    }

    /// User-friendly error from state-level or input-level errors, context-aware by action name.
    public var friendlyError: String? {
        // 1. State-level error
        if let error { return error.friendlyMessage }

        // 2. Input-level errors — context-aware by action name
        guard let actions else { return nil }
        for (actionName, action) in actions {
            guard let inputs = action.inputs else { continue }
            for (inputName, input) in inputs {
                guard let inputError = input.error else { continue }

                switch actionName {
                case "continue_with_login_identifier":
                    return "No account found with this email. Please check or create a new account."
                case "password_login", "password_verify":
                    return "Incorrect password. Please try again."
                case "verify_passcode":
                    return "Incorrect code. Please check and try again."
                case "register_login_identifier", "register_client_capabilities":
                    if inputName == "email" {
                        return "An account with this email already exists. Try signing in instead."
                    }
                    return "Please check your input and try again."
                case "password_creation", "password_set":
                    return "Password doesn't meet requirements. Please try a stronger password."
                case "webauthn_verify_attestation_response", "webauthn_verify_assertion_response":
                    return "Passkey verification failed. Please try again."
                case "username_set":
                    return "Invalid username. Please try a different one."
                default:
                    return inputError.friendlyMessage
                }
            }
        }
        return nil
    }
}
