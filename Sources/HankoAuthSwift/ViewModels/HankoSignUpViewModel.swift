//
//  HankoSignUpViewModel.swift
//  HankoAuthSwift
//
//  ViewModel for Hanko sign-up flow — email, password, passkey required
//

import SwiftUI
import AuthenticationServices

/// Observable ViewModel for the Hanko registration flow.
///
/// Handles email registration, passcode verification, password creation, and passkey setup.
@Observable
public final class HankoSignUpViewModel {
    // MARK: - State (Negative first)
    public var isLoading = false
    public var errorMessage: String?
    public var isSuccess = false

    // Flow state
    public private(set) var flowState: HankoFlowState?

    // Form state
    public var name = ""
    public var email = ""
    public var password = ""
    public var confirmPassword = ""
    public var passcode = ""

    // Navigation state
    public var showPasscodeInput = false
    public var showPasskeySetup = false

    /// Optional delegate for auth events.
    public weak var delegate: HankoAuthDelegate?

    public init() {}

    // MARK: - Validation (Negative cases)

    public var emailError: String? {
        guard !email.isEmpty else { return nil }
        guard email.contains("@"), email.contains(".") else { return "Invalid email format" }
        return nil
    }

    public var passwordError: String? {
        guard !password.isEmpty else { return nil }
        guard password.count >= 8 else { return "Min 8 characters required" }
        return nil
    }

    public var confirmPasswordError: String? {
        guard !confirmPassword.isEmpty else { return nil }
        guard confirmPassword == password else { return "Passwords don't match" }
        return nil
    }

    public var isFormValid: Bool {
        !name.isEmpty && !email.isEmpty && !password.isEmpty && !confirmPassword.isEmpty
        && emailError == nil && passwordError == nil && confirmPasswordError == nil
    }

    // MARK: - Actions

    public func signUp() async {
        guard isFormValid else { return }

        isLoading = true
        errorMessage = nil

        do {
            let state = try await HankoClient.shared.initRegistration()
            let nextState = try await HankoClient.shared.executeAction(
                named: "register_login_identifier",
                on: state,
                inputs: ["email": email]
            )
            await handleFlowState(nextState)
        } catch {
            errorMessage = error.hankoUserMessage
        }

        isLoading = false
    }

    public func submitPasscode() async {
        guard !passcode.isEmpty, let state = flowState else { return }

        isLoading = true
        errorMessage = nil

        do {
            let nextState = try await HankoClient.shared.executeAction(
                named: "verify_passcode", on: state, inputs: ["code": passcode]
            )
            await handleFlowState(nextState)
        } catch {
            errorMessage = error.hankoUserMessage
        }

        isLoading = false
    }

    // MARK: - State Handler

    @MainActor
    private func handleFlowState(_ state: HankoFlowState) {
        flowState = state

        if let error = state.friendlyError {
            errorMessage = error
            return
        }

        let actionNames = state.actions.map { Array($0.keys) } ?? []
        HankoAuth.log("SignUp State: \(state.name), Actions: \(actionNames.joined(separator: ", "))")

        switch state.name {
        case "passcode_confirmation":
            showPasscodeInput = true
            showPasskeySetup = false
        case "password_creation":
            Task { await skipOrCreatePassword(state) }
        case "onboarding_create_passkey", "credential_onboarding_chooser":
            showPasskeySetup = true
            showPasscodeInput = false
        case "success":
            let session = HankoSessionManager.shared
            if !email.isEmpty {
                session.login(token: session.token ?? "session-active", email: email)
            }
            isSuccess = true
            showPasscodeInput = false
            showPasskeySetup = false
            delegate?.hankoAuthDidSucceed(token: session.token, email: email)
        default:
            HankoAuth.log("Unhandled sign-up state: \(state.name)")
            if state.actions?["skip"] != nil {
                Task { await skipStep(state) }
            }
        }
    }

    // MARK: - Passkey Registration

    public func registerPasskey() async {
        guard let state = flowState else { return }
        guard state.actions?["webauthn_generate_creation_options"] != nil else {
            errorMessage = "Passkey registration is required but unavailable."
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            // Step 1: Get creation options
            let optionsState = try await HankoClient.shared.executeAction(
                named: "webauthn_generate_creation_options", on: state, inputs: [:]
            )

            guard let publicKey = optionsState.payload?.creationOptions?.publicKey,
                  let passkeyUser = publicKey.user else {
                throw HankoPasskeyError.noCreationOptions
            }

            HankoAuth.log("Passkey options - challenge: \(publicKey.challenge.prefix(20))..., user: \(passkeyUser.name)")

            // Step 2: Decode challenge + userId
            guard let challengeData = Base64URL.decode(publicKey.challenge),
                  let userIdData = Base64URL.decode(passkeyUser.id) else {
                throw HankoPasskeyError.invalidCredential
            }

            // Step 3: Native passkey creation
            let registration = try await HankoPasskeyManager.shared.registerPasskey(
                challenge: challengeData,
                userID: userIdData,
                userName: email,
                displayName: name.isEmpty ? email : name,
                relyingPartyId: publicKey.rp?.id
            )

            // Step 4: Send attestation to Hanko
            let publicKeyResponse: [String: Any] = [
                "id": Base64URL.encode(registration.credentialID),
                "rawId": Base64URL.encode(registration.credentialID),
                "type": "public-key",
                "response": [
                    "attestationObject": Base64URL.encode(registration.rawAttestationObject ?? Data()),
                    "clientDataJSON": Base64URL.encode(registration.rawClientDataJSON),
                    "transports": ["internal"]
                ],
                "authenticatorAttachment": "platform",
                "clientExtensionResults": [String: Any]()
            ]

            let nextState = try await HankoClient.shared.executeAction(
                named: "webauthn_verify_attestation_response",
                on: optionsState,
                inputs: ["public_key": publicKeyResponse]
            )
            await handleFlowState(nextState)
        } catch {
            if (error as NSError).code != ASAuthorizationError.canceled.rawValue {
                HankoAuth.log("Passkey registration failed: \(error)")
                errorMessage = error.hankoUserMessage
            }
            showPasskeySetup = false
            if let currentState = flowState, currentState.actions?["back"] != nil {
                do {
                    let backState = try await HankoClient.shared.executeAction(
                        named: "back", on: currentState, inputs: [:]
                    )
                    await handleFlowState(backState)
                } catch {
                    HankoAuth.log("Back failed: \(error)")
                }
            }
        }

        isLoading = false
    }

    // MARK: - Private Helpers

    private func skipStep(_ state: HankoFlowState) async {
        do {
            let nextState = try await HankoClient.shared.executeAction(
                named: "skip", on: state, inputs: [:]
            )
            await handleFlowState(nextState)
        } catch {
            HankoAuth.log("Skip failed: \(error)")
        }
    }

    private func skipOrCreatePassword(_ state: HankoFlowState) async {
        do {
            if !password.isEmpty, state.actions?["register_password"] != nil {
                let nextState = try await HankoClient.shared.executeAction(
                    named: "register_password", on: state, inputs: ["new_password": password]
                )
                // Save password for AutoFill
                await savePasswordToSharedCredentials()
                await handleFlowState(nextState)
            } else if state.actions?["skip"] != nil {
                await skipStep(state)
            }
        } catch {
            HankoAuth.log("Password creation failed: \(error)")
        }
    }

    private func savePasswordToSharedCredentials() async {
        guard !email.isEmpty, !password.isEmpty else { return }

        let domain = HankoAuth.relyingPartyId as CFString
        let account = email as CFString
        let pwd = password as CFString

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            SecAddSharedWebCredential(domain, account, pwd) { error in
                if let error {
                    HankoAuth.log("Failed to save password to domain: \(error)")
                } else {
                    HankoAuth.log("Password saved to \(domain) for AutoFill")
                }
                continuation.resume()
            }
        }
    }

    // MARK: - Apple Sign In

    @MainActor
    public func handleAppleSignIn(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
                HankoAuth.log("Apple Sign Up - User: \(credential.user)")
                isSuccess = true
                delegate?.hankoAuthDidReceiveAppleCredential(credential)
            }
        case .failure(let error):
            errorMessage = error.hankoUserMessage
        }
    }

    public func clearError() {
        errorMessage = nil
    }
}
