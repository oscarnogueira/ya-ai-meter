import XCTest
@testable import YaAIMeterCore

final class CredentialParsingTests: XCTestCase {
    func test_parsesTokenAndExpiry() throws {
        let json = #"{"claudeAiOauth":{"accessToken":"abc","expiresAt":1764000000000}}"#
        let creds = try parseClaudeCredentials(Data(json.utf8))
        XCTAssertEqual(creds.accessToken, "abc")
        XCTAssertEqual(creds.expiresAt, Date(timeIntervalSince1970: 1_764_000_000))
    }

    func test_parsesWithoutExpiry() throws {
        let json = #"{"claudeAiOauth":{"accessToken":"abc"}}"#
        let creds = try parseClaudeCredentials(Data(json.utf8))
        XCTAssertEqual(creds.accessToken, "abc")
        XCTAssertNil(creds.expiresAt)
    }

    func test_missingToken_throwsNotLoggedIn() {
        let json = #"{"claudeAiOauth":{}}"#
        XCTAssertThrowsError(try parseClaudeCredentials(Data(json.utf8))) {
            XCTAssertEqual($0 as? UsageError, .notLoggedIn)
        }
    }
}
