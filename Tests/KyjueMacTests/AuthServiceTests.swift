import XCTest
import SwiftData
@testable import Kyjue

@MainActor
final class AuthServiceTests: XCTestCase {
    private let strongPassword = "correct horse battery"

    func testFirstAccountMustBeAnAdministrator() throws {
        let context = try TestSupport.makeContainer().mainContext
        XCTAssertThrowsError(try AuthService.createAccount(username: "first", displayName: "", role: .user, secret: strongPassword, confirmation: strongPassword, by: nil, context: context)) { error in
            XCTAssertEqual(error as? AuthService.AuthError, .notAllowed)
        }
    }

    func testFirstAccountCanBeCreatedWithoutSignedInActor() throws {
        let context = try TestSupport.makeContainer().mainContext
        XCTAssertFalse(AuthService.hasAccounts(in: context))
        let admin = try AuthService.createAccount(username: "Owner", displayName: "", role: .administrator, secret: strongPassword, confirmation: strongPassword, by: nil, context: context)
        XCTAssertEqual(admin.username, "owner", "Usernames are stored lowercase.")
        XCTAssertEqual(admin.displayName, "owner", "An empty display name falls back to the username.")
        XCTAssertTrue(AuthService.hasAccounts(in: context))
    }

    func testOnlyAnAdministratorCanCreateLaterAccounts() throws {
        let context = try TestSupport.makeContainer().mainContext
        let admin = try AuthService.createAccount(username: "owner", displayName: "Owner", role: .administrator, secret: strongPassword, confirmation: strongPassword, by: nil, context: context)
        let user = try AuthService.createAccount(username: "pat", displayName: "Pat", role: .user, secret: strongPassword, confirmation: strongPassword, by: admin, context: context)
        XCTAssertThrowsError(try AuthService.createAccount(username: "sam", displayName: "", role: .user, secret: strongPassword, confirmation: strongPassword, by: user, context: context)) { error in
            XCTAssertEqual(error as? AuthService.AuthError, .notAllowed)
        }
    }

    func testUsernamesMustBeThreeToThirtyTwoSafeCharacters() {
        let valid = ["abc", "a.b-c_d", "user123", String(repeating: "a", count: 32)]
        let invalid = ["ab", "has space", "bad$char", String(repeating: "a", count: 33), ""]
        valid.forEach { XCTAssertTrue(AuthService.isValidUsername($0), "\($0) should be valid") }
        invalid.forEach { XCTAssertFalse(AuthService.isValidUsername($0), "\($0) should be invalid") }
    }

    func testMismatchedConfirmationIsRefused() throws {
        let context = try TestSupport.makeContainer().mainContext
        XCTAssertThrowsError(try AuthService.createAccount(username: "owner", displayName: "", role: .administrator, secret: strongPassword, confirmation: "different", by: nil, context: context)) { error in
            XCTAssertEqual(error as? AuthService.AuthError, .secretsDoNotMatch)
        }
    }

    func testPasswordsShorterThanEightCharactersAreRefusedAndAgentTokensNeedSixteen() throws {
        let context = try TestSupport.makeContainer().mainContext
        XCTAssertThrowsError(try AuthService.createAccount(username: "owner", displayName: "", role: .administrator, secret: "1234567", confirmation: "1234567", by: nil, context: context)) { error in
            XCTAssertEqual(error as? AuthService.AuthError, .secretTooShort(8))
        }
        let admin = try AuthService.createAccount(username: "owner", displayName: "", role: .administrator, secret: "12345678", confirmation: "12345678", by: nil, context: context)
        XCTAssertThrowsError(try AuthService.createAccount(username: "bot", displayName: "", role: .agent, secret: "short-token", confirmation: "short-token", by: admin, context: context)) { error in
            XCTAssertEqual(error as? AuthService.AuthError, .secretTooShort(16))
        }
    }

    func testDuplicateUsernameIsRefusedIgnoringCase() throws {
        let context = try TestSupport.makeContainer().mainContext
        let admin = try AuthService.createAccount(username: "owner", displayName: "", role: .administrator, secret: strongPassword, confirmation: strongPassword, by: nil, context: context)
        XCTAssertThrowsError(try AuthService.createAccount(username: "OWNER", displayName: "", role: .administrator, secret: strongPassword, confirmation: strongPassword, by: admin, context: context)) { error in
            XCTAssertEqual(error as? AuthService.AuthError, .usernameTaken)
        }
    }

    func testSignInAcceptsTheRightPasswordAndRejectsAWrongOne() throws {
        let context = try TestSupport.makeContainer().mainContext
        _ = try AuthService.createAccount(username: "owner", displayName: "", role: .administrator, secret: strongPassword, confirmation: strongPassword, by: nil, context: context)
        let signedIn = try AuthService.signIn(username: " OWNER ", secret: strongPassword, context: context)
        XCTAssertEqual(signedIn.username, "owner")
        XCTAssertThrowsError(try AuthService.signIn(username: "owner", secret: "wrong password", context: context)) { error in
            XCTAssertEqual(error as? AuthService.AuthError, .wrongCredentials)
        }
    }

    func testUnknownUsernameGivesTheSameErrorAsAWrongPassword() throws {
        let context = try TestSupport.makeContainer().mainContext
        XCTAssertThrowsError(try AuthService.signIn(username: "nobody", secret: strongPassword, context: context)) { error in
            XCTAssertEqual(error as? AuthService.AuthError, .wrongCredentials)
        }
    }

    func testDisabledAccountCannotSignInUntilReenabled() throws {
        let context = try TestSupport.makeContainer().mainContext
        let admin = try AuthService.createAccount(username: "owner", displayName: "", role: .administrator, secret: strongPassword, confirmation: strongPassword, by: nil, context: context)
        let user = try AuthService.createAccount(username: "pat", displayName: "", role: .user, secret: strongPassword, confirmation: strongPassword, by: admin, context: context)
        try AuthService.setActive(user, false, by: admin)
        XCTAssertThrowsError(try AuthService.signIn(username: "pat", secret: strongPassword, context: context)) { error in
            XCTAssertEqual(error as? AuthService.AuthError, .accountInactive)
        }
        try AuthService.setActive(user, true, by: admin)
        XCTAssertNoThrow(try AuthService.signIn(username: "pat", secret: strongPassword, context: context))
    }

    func testOnlyAnAdministratorCanDisableAnAccount() throws {
        let context = try TestSupport.makeContainer().mainContext
        let admin = try AuthService.createAccount(username: "owner", displayName: "", role: .administrator, secret: strongPassword, confirmation: strongPassword, by: nil, context: context)
        let user = try AuthService.createAccount(username: "pat", displayName: "", role: .user, secret: strongPassword, confirmation: strongPassword, by: admin, context: context)
        XCTAssertThrowsError(try AuthService.setActive(admin, false, by: user))
    }

    func testDerivedHashDependsOnSaltAndIsStable() {
        let salt = Data(repeating: 7, count: 16)
        let other = Data(repeating: 9, count: 16)
        let first = AuthService.derive("secret-value", salt: salt, iterations: 1_000)
        XCTAssertEqual(first, AuthService.derive("secret-value", salt: salt, iterations: 1_000))
        XCTAssertNotEqual(first, AuthService.derive("secret-value", salt: other, iterations: 1_000))
        XCTAssertNotEqual(first, AuthService.derive("another-value", salt: salt, iterations: 1_000))
        XCTAssertEqual(first.count, 32, "PBKDF2-SHA256 produces a 32-byte key.")
    }

    func testIterationCountIsTheAgreedTwoHundredTenThousand() {
        XCTAssertEqual(AuthService.iterations, 210_000)
    }
}
