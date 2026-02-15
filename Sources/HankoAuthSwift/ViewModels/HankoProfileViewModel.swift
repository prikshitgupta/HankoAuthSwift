//
//  HankoProfileViewModel.swift
//  HankoAuthSwift
//
//  ViewModel for Hanko profile management (user data, passkeys, account settings)
//

import SwiftUI
import AuthenticationServices

/// Observable ViewModel for the Hanko profile flow.
///
/// Handles loading user data, managing passkeys, saving display name, and account deletion.
@Observable
public final class HankoProfileViewModel {
    // User data
    public var email = "—"
    public var userId = "—"
    public var joinedDate = "—"
    public var displayName = ""
    public var passkeys: [HankoWebAuthnCredential] = []

    // State
    public var isLoading = false
    public var isSaving = false
    public var statusMessage: String?
    public var isError = false
    public var showDeleteConfirm = false

    // Hanko flow state
    private var profileState: HankoFlowState?

    /// Optional delegate for auth events.
    public weak var delegate: HankoAuthDelegate?

    public init() {}

    public var initials: String {
        guard !displayName.isEmpty else {
            return String(email.prefix(1)).uppercased()
        }
        let parts = displayName.split(separator: " ")
        let letters = parts.prefix(2).compactMap(\.first)
        return letters.map(String.init).joined().uppercased()
    }

    // MARK: - Load Profile

    public func loadProfile() async {
        isLoading = true
        defer { isLoading = false }

        // Load saved display name immediately
        if let saved = UserDefaults.standard.string(forKey: "hankoauth.displayName") {
            displayName = saved
        }

        do {
            let state = try await HankoClient.shared.initProfile()
            profileState = state

            guard state.name == "profile_init",
                  let user = state.payload?.user else {
                HankoAuth.log("Unexpected profile state: \(state.name)")
                if let stored = HankoSessionManager.shared.email { email = stored }
                return
            }

            // Email
            if let primary = user.primaryEmail {
                email = primary
                await MainActor.run {
                    HankoSessionManager.shared.login(
                        token: HankoSessionManager.shared.token ?? "", email: primary
                    )
                }
            }

            // User ID
            if let id = user.id {
                userId = String(id.prefix(12)) + "..."
            }

            // Joined date
            if let created = user.createdAt {
                let iso = ISO8601DateFormatter()
                iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                if let date = iso.date(from: created) ?? ISO8601DateFormatter().date(from: created) {
                    let fmt = DateFormatter()
                    fmt.dateStyle = .medium
                    joinedDate = fmt.string(from: date)
                }
            }

            // Passkeys
            passkeys = user.passkeys ?? []

            // Username → display name fallback
            if displayName.isEmpty, let username = user.username {
                displayName = username
            }

            HankoAuth.log("Profile loaded: email=\(email), passkeys=\(passkeys.count)")

        } catch {
            HankoAuth.log("Profile load failed: \(error)")
            isError = true
            statusMessage = "Failed to load profile"
            if let stored = HankoSessionManager.shared.email { email = stored }
        }
    }

    // MARK: - Save Display Name

    public func saveName() {
        guard !displayName.isEmpty else { return }
        isSaving = true

        UserDefaults.standard.set(displayName, forKey: "hankoauth.displayName")

        Task {
            if let state = profileState, state.actions?["username_set"] != nil {
                do {
                    let next = try await HankoClient.shared.executeAction(
                        named: "username_set", on: state, inputs: ["username": displayName]
                    )
                    profileState = next
                    HankoAuth.log("Username saved to Hanko")
                } catch {
                    HankoAuth.log("Username save failed: \(error)")
                }
            }

            await MainActor.run {
                statusMessage = "Name saved"
                isError = false
                isSaving = false
            }

            try? await Task.sleep(for: .seconds(2))
            await MainActor.run { statusMessage = nil }
        }
    }

    // MARK: - Delete Account

    public func deleteAccount() async {
        guard let state = profileState, state.actions?["account_delete"] != nil else {
            await MainActor.run {
                HankoSessionManager.shared.logout()
                delegate?.hankoAuthDidLogout()
            }
            return
        }

        do {
            let next = try await HankoClient.shared.executeAction(
                named: "account_delete", on: state, inputs: [:]
            )
            if next.name == "account_deleted" {
                await MainActor.run {
                    HankoSessionManager.shared.logout()
                    delegate?.hankoAuthDidLogout()
                }
            }
        } catch {
            HankoAuth.log("Account deletion failed: \(error)")
            await MainActor.run {
                statusMessage = "Deletion failed: \(error.localizedDescription)"
                isError = true
            }
        }
    }

    // MARK: - Passkey Management

    public func createPasskey() async {
        guard let state = profileState, state.actions?["webauthn_credential_create"] != nil else {
            statusMessage = "Passkey creation not available"
            isError = true
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            // Step 1: Get creation options
            let optionsState = try await HankoClient.shared.executeAction(
                named: "webauthn_credential_create", on: state, inputs: [:]
            )

            guard optionsState.name == "webauthn_credential_verification",
                  let publicKey = optionsState.payload?.creationOptions?.publicKey,
                  let passkeyUser = publicKey.user else {
                throw HankoPasskeyError.noCreationOptions
            }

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
                displayName: displayName.isEmpty ? email : displayName,
                relyingPartyId: publicKey.rp?.id
            )

            // Step 4: Send attestation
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

            profileState = nextState
            statusMessage = "Passkey registered!"
            isError = false

            await loadProfile()

        } catch {
            if (error as NSError).code != 1001 {
                statusMessage = "Passkey creation failed"
                isError = true
            }
        }
    }

    public func deletePasskey(_ passkey: HankoWebAuthnCredential) async {
        guard let state = profileState, state.actions?["webauthn_credential_delete"] != nil else { return }

        do {
            let next = try await HankoClient.shared.executeAction(
                named: "webauthn_credential_delete", on: state, inputs: ["passkey_id": passkey.id]
            )
            profileState = next
            passkeys.removeAll { $0.id == passkey.id }
            statusMessage = "Passkey removed"
            isError = false
        } catch {
            statusMessage = "Failed to remove passkey"
            isError = true
        }
    }
}
