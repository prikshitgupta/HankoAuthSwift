//
//  HankoLoginViewModel.swift
//  HankoAuthSwift
//
//  ViewModel for Hanko login flow (email, password, passkey)
//

import SwiftUI
import AuthenticationServices

/// Observable ViewModel for the Hanko login flow.
///
/// Handles email submission, password login, passcode verification, and passkey sign-in.
///
/// ```swift
/// @State private var vm = HankoLoginViewModel()
///
/// var body: some View {
///     TextField("Email", text: $vm.email)
///     Button("Continue") { Task { await vm.submitEmail() } }
/// }
/// ```
@Observable
public final class HankoLoginViewModel {
    // MARK: - State (Negative cases first)
    public var isLoading = false
    public var errorMessage: String?

    // Flow state
    public private(set) var flowState: HankoFlowState?
    public private(set) var currentStateName: String = ""

    // Form state
    public var email = ""
    public var password = ""
    public var passcode = ""

    // Navigation state
    public var isAuthenticated: Bool { HankoSessionManager.shared.isAuthenticated }
    public var showPasscodeInput = false
    public var showPasswordInput = false

    // Available actions
    public private(set) var availableActions: [String] = []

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
        guard password.count >= 6 else { return "Min 6 characters required" }
        return nil
    }

    public var isFormValid: Bool {
        !email.isEmpty && emailError == nil
    }

    public var isPasswordFormValid: Bool {
        !email.isEmpty && !password.isEmpty && emailError == nil && passwordError == nil
    }

    // MARK: - Hanko Flow Actions

    public func initializeFlow() async {
        isLoading = true
        errorMessage = nil

        do {
            let state = try await HankoClient.shared.initLogin()
            await handleFlowState(state)
        } catch {
            errorMessage = error.hankoUserMessage
        }

        isLoading = false
    }

    public func submitEmail() async {
        guard isFormValid, let state = flowState else { return }

        isLoading = true
        errorMessage = nil

        do {
            let nextState = try await HankoClient.shared.executeAction(
                named: "continue_with_login_identifier",
                on: state,
                inputs: ["email": email]
            )
            await handleFlowState(nextState)
        } catch {
            errorMessage = error.hankoUserMessage
        }

        isLoading = false
    }

    public func submitPassword() async {
        HankoAuth.log("submitPassword called, password length: \(password.count), state: \(flowState?.name ?? "nil")")
        guard !password.isEmpty, let state = flowState else { return }

        guard state.name == "login_method_chooser" || state.name == "login_password" else { return }

        isLoading = true
        errorMessage = nil

        do {
            if state.name == "login_method_chooser" {
                let passwordState = try await HankoClient.shared.executeAction(
                    named: "continue_to_password_login", on: state, inputs: [:]
                )
                let nextState = try await HankoClient.shared.executeAction(
                    named: "password_login", on: passwordState, inputs: ["password": password]
                )
                await handleFlowState(nextState)
            } else {
                let nextState = try await HankoClient.shared.executeAction(
                    named: "password_login", on: state, inputs: ["password": password]
                )
                await handleFlowState(nextState)
            }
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

    public func resendPasscode() async {
        guard let state = flowState else { return }

        do {
            let nextState = try await HankoClient.shared.executeAction(
                named: "resend_passcode", on: state, inputs: [:]
            )
            await handleFlowState(nextState)
        } catch {
            errorMessage = error.hankoUserMessage
        }
    }

    // MARK: - Passkey Login

    public func loginWithPasskey() async {
        guard let state = flowState else { return }

        isLoading = true
        errorMessage = nil

        do {
            // Step 1: Request passkey challenge
            let optionsState = try await HankoClient.shared.executeAction(
                named: "webauthn_generate_request_options", on: state, inputs: [:]
            )

            guard let publicKey = optionsState.payload?.requestOptions?.publicKey else {
                throw HankoPasskeyError.invalidCredential
            }

            guard let challengeData = Base64URL.decode(publicKey.challenge) else {
                throw HankoPasskeyError.invalidCredential
            }

            HankoAuth.log("Passkey Login: Challenge decoded: \(challengeData.count) bytes")

            // Step 2: Native passkey assertion
            let assertion = try await HankoPasskeyManager.shared.signInWithPasskey(
                challenge: challengeData,
                relyingPartyId: publicKey.rpId
            )

            // Step 3: Send assertion to Hanko
            let publicKeyResponse: [String: Any] = [
                "id": Base64URL.encode(assertion.credentialID),
                "rawId": Base64URL.encode(assertion.credentialID),
                "type": "public-key",
                "response": [
                    "authenticatorData": Base64URL.encode(assertion.rawAuthenticatorData),
                    "clientDataJSON": Base64URL.encode(assertion.rawClientDataJSON),
                    "signature": Base64URL.encode(assertion.signature),
                    "userHandle": Base64URL.encode(assertion.userID)
                ],
                "authenticatorAttachment": "platform",
                "clientExtensionResults": [String: Any]()
            ]

            let nextState = try await HankoClient.shared.executeAction(
                named: "webauthn_verify_assertion_response",
                on: optionsState,
                inputs: ["assertion_response": publicKeyResponse]
            )
            await handleFlowState(nextState)
        } catch {
            if (error as NSError).code != ASAuthorizationError.canceled.rawValue {
                HankoAuth.log("Passkey Login Error: \(error)")
                errorMessage = error.hankoUserMessage
            }
        }

        isLoading = false
    }

    // MARK: - State Handler

    @MainActor
    private func handleFlowState(_ state: HankoFlowState) {
        flowState = state
        currentStateName = state.name
        availableActions = state.actions.map { Array($0.keys) } ?? []

        HankoAuth.log("Login State: \(state.name), Actions: \(availableActions.joined(separator: ", "))")

        if let error = state.friendlyError {
            errorMessage = error
            return
        }

        switch state.name {
        case "login_init", "onboarding_email":
            showPasscodeInput = false
            showPasswordInput = false

        case "login_method_chooser":
            showPasswordInput = true
            showPasscodeInput = false

        case "login_password":
            showPasswordInput = true
            showPasscodeInput = false

        case "passcode_confirmation":
            showPasscodeInput = true
            showPasswordInput = false

        case "login_passkey":
            showPasscodeInput = false
            showPasswordInput = false

        case "success":
            let session = HankoSessionManager.shared
            let storedEmail = email.isEmpty ? nil : email
            if let storedEmail {
                session.login(token: session.token ?? "session-active", email: storedEmail)
            } else if !session.isAuthenticated {
                session.login(token: "session-active")
            }
            delegate?.hankoAuthDidSucceed(token: session.token, email: storedEmail)

        case "error":
            errorMessage = state.error?.friendlyMessage ?? "Authentication failed. Please try again."

        default:
            HankoAuth.log("Unhandled login state: \(state.name)")
        }
    }

    // MARK: - Apple Sign In

    @MainActor
    public func handleAppleSignIn(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
                HankoAuth.log("Apple Sign In - User: \(credential.user)")
                HankoSessionManager.shared.login(token: "apple-sign-in", email: credential.email)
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
