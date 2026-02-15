//
//  HankoClient.swift
//  HankoAuthSwift
//
//  Hanko Flow API client — handles flow init, action execution, and token extraction
//

import Foundation

/// Thread-safe Hanko Flow API client.
///
/// ```swift
/// let client = HankoClient.shared
/// let state = try await client.initLogin()
/// let next = try await client.executeAction(named: "continue_with_login_identifier", on: state, inputs: ["identifier": email])
/// ```
public actor HankoClient {
    public static let shared = HankoClient()

    private var baseURL: URL { HankoAuth.url }
    private let session: URLSession
    private var csrfToken: String?

    private init() {
        let config = URLSessionConfiguration.default
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        self.session = URLSession(configuration: config)
    }

    // MARK: - Flow Initialization

    /// Initialize login flow — handles preflight automatically.
    public func initLogin() async throws -> HankoFlowState {
        let state = try await initFlow(endpoint: "/login")
        return try await handlePreflight(state)
    }

    /// Initialize registration flow — handles preflight automatically.
    public func initRegistration() async throws -> HankoFlowState {
        let state = try await initFlow(endpoint: "/registration")
        return try await handlePreflight(state)
    }

    /// Initialize profile flow (requires authentication).
    public func initProfile() async throws -> HankoFlowState {
        let state = try await initFlow(endpoint: "/profile")
        return try await handlePreflight(state)
    }

    // MARK: - Preflight

    private func handlePreflight(_ state: HankoFlowState) async throws -> HankoFlowState {
        guard state.name == "preflight",
              state.actions?["register_client_capabilities"] != nil else {
            return state
        }

        return try await executeAction(
            named: "register_client_capabilities",
            on: state,
            inputs: [
                "webauthn_available": true,
                "webauthn_conditional_mediation_available": false,
                "webauthn_platform_authenticator_available": true
            ]
        )
    }

    // MARK: - Flow Init (Internal)

    private func initFlow(endpoint: String) async throws -> HankoFlowState {
        let url = baseURL.appendingPathComponent(endpoint)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // Attach auth token for authenticated flows (e.g. /profile)
        if let token = HankoSessionManager.shared.token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw HankoServiceError.invalidResponse
        }

        HankoAuth.log("Init flow \(endpoint): HTTP \(httpResponse.statusCode)")
        extractAndStoreToken(from: httpResponse)

        let state = try decodeState(from: data)
        csrfToken = state.csrfToken

        HankoAuth.log("State: \(state.name), Actions: \(state.actions?.keys.joined(separator: ", ") ?? "none")")

        return state
    }

    // MARK: - Action Execution

    /// Execute an action on the current flow state by providing the `HankoAction` directly.
    public func executeAction(
        _ action: HankoAction,
        inputs: [String: Any]
    ) async throws -> HankoFlowState {
        guard let token = csrfToken else {
            throw HankoServiceError.missingCSRFToken
        }

        guard let url = URL(string: action.href, relativeTo: baseURL) else {
            throw HankoServiceError.invalidActionURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // Attach stored session token for authenticated requests
        if let storedToken = HankoSessionManager.shared.token {
            request.setValue("Bearer \(storedToken)", forHTTPHeaderField: "Authorization")
        }

        // Build request body
        var inputData: [String: AnyCodable] = [:]
        for (key, value) in inputs {
            inputData[key] = AnyCodable(value as any Sendable)
        }

        let body = HankoActionRequest(inputData: inputData, csrfToken: token)
        request.httpBody = try JSONEncoder().encode(body)

        // Debug log for webauthn actions
        if action.action.contains("webauthn") {
            if let jsonString = String(data: request.httpBody!, encoding: .utf8) {
                HankoAuth.log("Request body: \(jsonString.prefix(500))...")
            }
        }

        HankoAuth.log("Executing action: \(action.action) with inputs: \(inputs.keys.joined(separator: ", "))")

        let (data, response) = try await session.data(for: request)

        if let httpResponse = response as? HTTPURLResponse {
            HankoAuth.log("Response: HTTP \(httpResponse.statusCode)")
            extractAndStoreToken(from: httpResponse)
            if let jsonString = String(data: data, encoding: .utf8) {
                HankoAuth.log("RAW: \(jsonString.prefix(800))")
            }
        }

        let state = try decodeState(from: data)
        csrfToken = state.csrfToken

        HankoAuth.log("New state: \(state.name)")

        if let error = state.error {
            HankoAuth.log("ERROR code='\(error.code)' message='\(error.message)' friendly='\(error.friendlyMessage)'")
        }
        if let friendlyErr = state.friendlyError {
            HankoAuth.log("FRIENDLY ERROR: '\(friendlyErr)'")
        }

        return state
    }

    /// Execute an action by name on the current flow state.
    public func executeAction(
        named actionName: String,
        on state: HankoFlowState,
        inputs: [String: Any]
    ) async throws -> HankoFlowState {
        guard let action = state.actions?[actionName] else {
            HankoAuth.log("Action '\(actionName)' not found. Available: \(state.actions?.keys.joined(separator: ", ") ?? "none")")
            throw HankoServiceError.actionNotFound(actionName)
        }
        return try await executeAction(action, inputs: inputs)
    }

    // MARK: - Helpers

    private func decodeState(from data: Data) throws -> HankoFlowState {
        do {
            return try JSONDecoder().decode(HankoFlowState.self, from: data)
        } catch {
            if let json = String(data: data, encoding: .utf8) {
                HankoAuth.log("Failed to decode: \(json.prefix(500))")
            }
            throw error
        }
    }

    /// Clear internal session state (CSRF token).
    public func clearSession() {
        csrfToken = nil
    }

    // MARK: - Token Persistence

    private func extractAndStoreToken(from response: HTTPURLResponse) {
        guard let token = response.value(forHTTPHeaderField: "X-Auth-Token"),
              !token.isEmpty else { return }
        Task { @MainActor in
            HankoSessionManager.shared.login(token: token)
        }
    }
}
