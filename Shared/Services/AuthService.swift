import Foundation
import SwiftData
import CommonCrypto

/// Local accounts for administrators, users, and AI agents. Secrets are stored only as PBKDF2-SHA256 hashes.
@MainActor
enum AuthService {
    static let iterations = 210_000

    enum AuthError: LocalizedError, Equatable {
        case invalidUsername
        case usernameTaken
        case secretTooShort(Int)
        case secretsDoNotMatch
        case wrongCredentials
        case accountInactive
        case notAllowed

        var errorDescription: String? {
            switch self {
            case .invalidUsername: "Use 3–32 letters, numbers, dots, dashes, or underscores for the username."
            case .usernameTaken: "That username is already taken."
            case .secretTooShort(let count): "Use at least \(count) characters."
            case .secretsDoNotMatch: "The two entries do not match."
            case .wrongCredentials: "Username or password is incorrect."
            case .accountInactive: "This account is disabled. Ask an administrator."
            case .notAllowed: "Only an administrator can manage accounts."
            }
        }
    }

    static func hasAccounts(in context: ModelContext) -> Bool {
        var descriptor = FetchDescriptor<AppUser>()
        descriptor.fetchLimit = 1
        return ((try? context.fetchCount(descriptor)) ?? 0) > 0
    }

    /// Creates an account. The first account must be an administrator and needs no signed-in actor.
    @discardableResult
    static func createAccount(
        username rawName: String,
        displayName rawDisplay: String,
        role: AccountRole,
        secret: String,
        confirmation: String,
        by actor: AppUser?,
        context: ModelContext
    ) throws -> AppUser {
        let isBootstrap = !hasAccounts(in: context)
        if !isBootstrap, actor?.role.canManageAccounts != true { throw AuthError.notAllowed }
        if isBootstrap, role != .administrator { throw AuthError.notAllowed }

        let username = rawName.trimmed.lowercased()
        guard isValidUsername(username) else { throw AuthError.invalidUsername }
        guard secret == confirmation else { throw AuthError.secretsDoNotMatch }
        guard secret.count >= role.minimumSecretLength else { throw AuthError.secretTooShort(role.minimumSecretLength) }

        let existing = try context.fetch(FetchDescriptor<AppUser>(predicate: #Predicate { $0.username == username }))
        guard existing.isEmpty else { throw AuthError.usernameTaken }

        let salt = randomSalt()
        let user = AppUser(
            username: username,
            displayName: rawDisplay.trimmed.isEmpty ? username : rawDisplay.trimmed,
            role: role,
            passwordHash: derive(secret, salt: salt, iterations: iterations),
            salt: salt,
            iterations: iterations
        )
        context.insert(user)
        return user
    }

    static func signIn(username rawName: String, secret: String, context: ModelContext) throws -> AppUser {
        let username = rawName.trimmed.lowercased()
        let matches = try context.fetch(FetchDescriptor<AppUser>(predicate: #Predicate { $0.username == username }))
        guard let user = matches.first else {
            // Spend the same time as a real check so usernames cannot be probed by timing.
            _ = derive(secret, salt: randomSalt(), iterations: iterations)
            throw AuthError.wrongCredentials
        }
        let candidate = derive(secret, salt: user.salt, iterations: user.iterations)
        guard constantTimeEqual(candidate, user.passwordHash) else { throw AuthError.wrongCredentials }
        guard user.isActive else { throw AuthError.accountInactive }
        return user
    }

    static func setActive(_ target: AppUser, _ active: Bool, by actor: AppUser) throws {
        guard actor.role.canManageAccounts else { throw AuthError.notAllowed }
        target.isActive = active
    }

    static func isValidUsername(_ name: String) -> Bool {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789._-")
        return (3...32).contains(name.count) && name.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    // MARK: - Hashing

    static func derive(_ secret: String, salt: Data, iterations: Int) -> Data {
        var key = Data(count: 32)
        let password = Array(secret.utf8CString.dropLast())
        _ = key.withUnsafeMutableBytes { keyBytes in
            salt.withUnsafeBytes { saltBytes in
                password.withUnsafeBufferPointer { pw in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        pw.baseAddress, pw.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        UInt32(iterations),
                        keyBytes.bindMemory(to: UInt8.self).baseAddress, 32
                    )
                }
            }
        }
        return key
    }

    private static func randomSalt() -> Data {
        Data((0..<16).map { _ in UInt8.random(in: 0...255) })
    }

    /// Compares without returning early, so the time does not reveal how many bytes matched.
    private static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for (x, y) in zip(a, b) { diff |= x ^ y }
        return diff == 0
    }
}
