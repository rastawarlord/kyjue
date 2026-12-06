import Foundation
import SwiftData

/// Who an account is for. Administrators manage accounts; agents sign in with a token.
enum AccountRole: String, Codable, CaseIterable, Sendable, CustomStringConvertible {
    case administrator, user, agent

    var description: String {
        switch self {
        case .administrator: "Administrator"
        case .user: "User"
        case .agent: "AI Agent"
        }
    }

    var canManageAccounts: Bool { self == .administrator }

    /// Minimum secret length. Agents get longer tokens because they are not typed by people.
    var minimumSecretLength: Int { self == .agent ? 16 : 8 }
}

@Model
final class AppUser {
    @Attribute(.unique) var username: String
    var displayName: String
    var role: AccountRole
    var passwordHash: Data
    var salt: Data
    var iterations: Int
    var isActive: Bool
    var createdAt: Date
    /// Per-account preferences. They are stored with the account, so they follow the user across sign-ins and launches.
    var logoAnimationEnabled: Bool = true
    /// Project IDs this account opened most recently, newest first (see ProjectRecents).
    var recentProjectIDs: [String] = []
    /// Size in points for every card title on Home. 20 by default, so it is larger than body text.
    var cardTitleSize: Double = 20
    /// Text size per role (see FontRole), as JSON. Empty means every role uses its default size.
    var textSizesJSON: String = ""
    /// Home card order, size, and width for this account, as JSON (see HomeCardLayout). Empty means the default layout.
    var cardLayoutJSON: String = ""
    /// Rotation lock on iPad: "automatic", "portrait", or "landscape" (see OrientationLock). Empty or unknown means automatic.
    var orientationLock: String = "automatic"
    /// Whether the Timeline shows OBE and Canceled items for the current sprint. nil means the question has not been answered yet (see TimelineView).
    var showOBEAndCanceledOnTimeline: Bool? = nil

    init(username: String, displayName: String, role: AccountRole, passwordHash: Data, salt: Data, iterations: Int) {
        self.username = username
        self.displayName = displayName
        self.role = role
        self.passwordHash = passwordHash
        self.salt = salt
        self.iterations = iterations
        self.isActive = true
        self.createdAt = .now
    }
}
