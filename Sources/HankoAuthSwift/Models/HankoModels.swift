//
//  HankoModels.swift
//  HankoAuthSwift
//
//  Hanko Flow API data models
//

import Foundation

// MARK: - Payload

/// Top-level payload returned in a Hanko flow state response.
public struct HankoPayload: Codable, Sendable {
    public let user: HankoUser?
    public let passkey: HankoPasskeyData?
    public let claims: HankoClaims?
    public let creationOptions: HankoCreationOptions?
    public let requestOptions: HankoRequestOptions?
    public let sessions: [HankoSession]?

    enum CodingKeys: String, CodingKey {
        case user, passkey, claims, sessions
        case creationOptions = "creation_options"
        case requestOptions = "request_options"
    }
}

// MARK: - Session

public struct HankoSession: Codable, Sendable {
    public let id: String
    public let current: Bool?
    public let createdAt: String?
    public let expiresAt: String?
    public let userAgent: String?

    enum CodingKeys: String, CodingKey {
        case id, current
        case createdAt = "created_at"
        case expiresAt = "expires_at"
        case userAgent = "user_agent"
    }
}

// MARK: - WebAuthn Options

public struct HankoCreationOptions: Codable, Sendable {
    public let publicKey: HankoPublicKeyOptions?
}

public struct HankoRequestOptions: Codable, Sendable {
    public let publicKey: HankoRequestPublicKeyOptions?
}

public struct HankoRequestPublicKeyOptions: Codable, Sendable {
    public let challenge: String
    public let rpId: String?
    public let timeout: Int?
}

public struct HankoPublicKeyOptions: Codable, Sendable {
    public let challenge: String
    public let rp: HankoRelyingParty?
    public let user: HankoWebAuthnUser?
    public let timeout: Int?
}

public struct HankoRelyingParty: Codable, Sendable {
    public let id: String?
    public let name: String?
}

public struct HankoWebAuthnUser: Codable, Sendable {
    public let id: String
    public let name: String
    public let displayName: String
}

// MARK: - Claims

public struct HankoClaims: Codable, Sendable {
    public let subject: String?
    public let sessionId: String?
    public let issuer: String?

    enum CodingKeys: String, CodingKey {
        case subject, issuer
        case sessionId = "session_id"
    }
}

// MARK: - User

public struct HankoUser: Codable, Sendable {
    public let id: String?
    public let email: String?
    public let createdAt: String?
    public let updatedAt: String?
    public let emails: [HankoEmail]?
    public let passkeys: [HankoWebAuthnCredential]?
    public let securityKeys: [HankoWebAuthnCredential]?
    public let username: String?

    enum CodingKeys: String, CodingKey {
        case id, email, emails, passkeys, username
        case createdAt = "created_at"
        case updatedAt = "updated_at"
        case securityKeys = "security_keys"
    }

    /// Primary email address.
    public var primaryEmail: String? {
        emails?.first(where: { $0.isPrimary })?.address ?? emails?.first?.address ?? email
    }
}

// MARK: - Email

public struct HankoEmail: Codable, Sendable {
    public let id: String
    public let address: String
    public let isPrimary: Bool
    public let isVerified: Bool?

    enum CodingKeys: String, CodingKey {
        case id, address
        case isPrimary = "is_primary"
        case isVerified = "is_verified"
    }
}

// MARK: - WebAuthn Credential

public struct HankoWebAuthnCredential: Codable, Identifiable, Sendable {
    public let id: String
    public let createdAt: String?
    public let lastUsedAt: String?
    public let backupEligible: Bool?
    public let backupState: Bool?
    public let transports: [String]?

    enum CodingKeys: String, CodingKey {
        case id, transports
        case createdAt = "created_at"
        case lastUsedAt = "last_used_at"
        case backupEligible = "backup_eligible"
        case backupState = "backup_state"
    }
}

// MARK: - Passkey Data

public struct HankoPasskeyData: Codable, Sendable {
    public let options: String?
}

// MARK: - Action

/// Represents an available action in the current flow state.
public struct HankoAction: Codable, Sendable {
    public let action: String
    public let description: String?
    public let href: String
    public let inputs: [String: HankoInput]?
}

// MARK: - Input

public struct HankoInput: Codable, Sendable {
    public let name: String
    public let type: String
    public let minLength: Int?
    public let maxLength: Int?
    public let required: Bool?
    public let hidden: Bool?
    public let value: AnyCodable?
    public let error: HankoError?
}

// MARK: - Action Request

public struct HankoActionRequest: Codable, Sendable {
    public let inputData: [String: AnyCodable]
    public let csrfToken: String

    enum CodingKeys: String, CodingKey {
        case inputData = "input_data"
        case csrfToken = "csrf_token"
    }
}

// MARK: - Flow State Names

/// Well-known Hanko flow state names for pattern matching.
public enum HankoState: String, Sendable {
    // Login
    case loginInit = "login_init"
    case loginMethodChooser = "login_method_chooser"
    case loginPasscode = "login_passcode"
    case loginPasskey = "login_passkey"
    case loginPassword = "login_password"

    // Registration
    case registrationInit = "registration_init"
    case registrationPasscode = "registration_passcode"
    case registrationPasskey = "registration_passkey"

    // Profile
    case profileInit = "profile_init"
    case accountDeleted = "account_deleted"
    case webauthnCredentialVerification = "webauthn_credential_verification"

    // Common
    case preflight = "preflight"
    case success = "success"
    case error = "error"
    case onboardingEmail = "onboarding_email"
    case thirdparty = "thirdparty"
}

// MARK: - Passkey Creation Options (Registration)

public struct PasskeyCreationOptions: Codable, Sendable {
    public let publicKey: PasskeyPublicKeyCreation
}

public struct PasskeyPublicKeyCreation: Codable, Sendable {
    public let challenge: String
    public let rp: PasskeyRelyingPartyInfo?
    public let user: PasskeyPublicKeyUser
}

public struct PasskeyRelyingPartyInfo: Codable, Sendable {
    public let id: String?
    public let name: String?
}

public struct PasskeyPublicKeyUser: Codable, Sendable {
    public let id: String
    public let name: String
    public let displayName: String
}
