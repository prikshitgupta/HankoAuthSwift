import XCTest
@testable import HankoAuthSwift

final class HankoAuthSwiftTests: XCTestCase {

    func testBase64URLEncode() {
        let data = Data([0xFF, 0xFE, 0xFD])
        let encoded = Base64URL.encode(data)
        XCTAssertFalse(encoded.contains("+"))
        XCTAssertFalse(encoded.contains("/"))
        XCTAssertFalse(encoded.contains("="))
    }

    func testBase64URLDecode() {
        let original = Data([0xFF, 0xFE, 0xFD])
        let encoded = Base64URL.encode(original)
        let decoded = Base64URL.decode(encoded)
        XCTAssertEqual(decoded, original)
    }

    func testBase64URLDecodeNilForInvalid() {
        // Invalid base64 should return nil gracefully
        let result = Base64URL.decode("!!!invalid!!!")
        XCTAssertNil(result)
    }

    func testHankoErrorFriendlyMessage() {
        let error = HankoError(code: "passcode_invalid", message: "passcode_invalid")
        XCTAssertEqual(error.friendlyMessage, "Incorrect code. Please try again.")
    }

    func testHankoErrorUnknownCodeUsesMessage() {
        let error = HankoError(code: "custom_error", message: "A readable error occurred")
        XCTAssertEqual(error.friendlyMessage, "A readable error occurred")
    }

    func testHankoErrorUnknownCodeWithUnderscoresFallback() {
        let error = HankoError(code: "some_unknown", message: "some_thing")
        XCTAssertEqual(error.friendlyMessage, "Something went wrong. Please try again.")
    }

    func testHankoServiceErrorDescriptions() {
        XCTAssertNotNil(HankoServiceError.invalidResponse.errorDescription)
        XCTAssertNotNil(HankoServiceError.missingCSRFToken.errorDescription)
        XCTAssertNotNil(HankoServiceError.actionNotFound("test").errorDescription)
    }

    func testHankoPasskeyErrorDescriptions() {
        XCTAssertNotNil(HankoPasskeyError.invalidCredential.errorDescription)
        XCTAssertNotNil(HankoPasskeyError.cancelled.errorDescription)
        XCTAssertNotNil(HankoPasskeyError.notSupported.errorDescription)
        XCTAssertNotNil(HankoPasskeyError.noCreationOptions.errorDescription)
    }

    func testHankoFlowStateDecodable() throws {
        let json = """
        {
            "name": "login_init",
            "status": 200,
            "csrf_token": "test-token",
            "actions": {
                "continue_with_login_identifier": {
                    "action": "continue_with_login_identifier",
                    "href": "/login",
                    "inputs": {
                        "identifier": {
                            "name": "identifier",
                            "type": "string"
                        }
                    }
                }
            }
        }
        """.data(using: .utf8)!

        let state = try JSONDecoder().decode(HankoFlowState.self, from: json)
        XCTAssertEqual(state.name, "login_init")
        XCTAssertEqual(state.csrfToken, "test-token")
        XCTAssertNotNil(state.actions?["continue_with_login_identifier"])
        XCTAssertNil(state.friendlyError)
    }
}
