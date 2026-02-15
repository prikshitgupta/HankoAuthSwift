//
//  HankoPasskeyManager.swift
//  HankoAuthSwift
//
//  WebAuthn passkey operations for Hanko authentication
//

import AuthenticationServices

/// Manages native passkey operations (registration and sign-in) using `AuthenticationServices`.
@MainActor
public final class HankoPasskeyManager: NSObject {
    public static let shared = HankoPasskeyManager()

    private var authController: ASAuthorizationController?
    private var continuation: CheckedContinuation<ASAuthorizationCredential, Error>?

    private override init() { super.init() }

    // MARK: - Registration (Sign Up)

    /// Register a new passkey.
    ///
    /// - Parameters:
    ///   - challenge: WebAuthn challenge data from Hanko.
    ///   - userID: User identifier data.
    ///   - userName: User name (typically email).
    ///   - displayName: Display name for passkey.
    ///   - relyingPartyId: Override RP ID; defaults to `HankoAuth.relyingPartyId`.
    public func registerPasskey(
        challenge: Data,
        userID: Data,
        userName: String,
        displayName: String,
        relyingPartyId: String? = nil
    ) async throws -> ASAuthorizationPlatformPublicKeyCredentialRegistration {
        let rpId = relyingPartyId ?? HankoAuth.relyingPartyId
        HankoAuth.log("Creating passkey with RP ID: \(rpId)")

        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: rpId)
        let request = provider.createCredentialRegistrationRequest(
            challenge: challenge,
            name: userName,
            userID: userID
        )

        let credential = try await performRequest(request)

        guard let registration = credential as? ASAuthorizationPlatformPublicKeyCredentialRegistration else {
            throw HankoPasskeyError.invalidCredential
        }
        return registration
    }

    // MARK: - Assertion (Sign In)

    /// Sign in with an existing passkey.
    ///
    /// - Parameters:
    ///   - challenge: WebAuthn challenge data from Hanko.
    ///   - relyingPartyId: Override RP ID; defaults to `HankoAuth.relyingPartyId`.
    public func signInWithPasskey(
        challenge: Data,
        relyingPartyId: String? = nil
    ) async throws -> ASAuthorizationPlatformPublicKeyCredentialAssertion {
        let rpId = relyingPartyId ?? HankoAuth.relyingPartyId
        HankoAuth.log("Signing in with RP ID: \(rpId)")

        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: rpId)
        let request = provider.createCredentialAssertionRequest(challenge: challenge)

        let credential = try await performRequest(request)

        guard let assertion = credential as? ASAuthorizationPlatformPublicKeyCredentialAssertion else {
            throw HankoPasskeyError.invalidCredential
        }
        return assertion
    }

    // MARK: - Private

    private func performRequest(_ request: ASAuthorizationRequest) async throws -> ASAuthorizationCredential {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation

            authController = ASAuthorizationController(authorizationRequests: [request])
            authController?.delegate = self
            authController?.presentationContextProvider = self
            authController?.performRequests()
        }
    }
}

// MARK: - ASAuthorizationControllerDelegate

extension HankoPasskeyManager: ASAuthorizationControllerDelegate {
    public func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        continuation?.resume(returning: authorization.credential)
        continuation = nil
    }

    public func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        continuation?.resume(throwing: error)
        continuation = nil
    }
}

// MARK: - ASAuthorizationControllerPresentationContextProviding

extension HankoPasskeyManager: ASAuthorizationControllerPresentationContextProviding {
    public func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = scene.windows.first else {
            fatalError("No window available for passkey presentation")
        }
        return window
    }
}
