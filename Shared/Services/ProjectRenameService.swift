import Foundation

/// Renames a project for any signed-in account. Deletes and the other administrator actions stay in AdminService.
/// This service only checks the sign-in and the name. The caller (RenameProjectSheet) saves the context and records the undoable Change History entry.
@MainActor
enum ProjectRenameService {
    enum RenameError: LocalizedError, Equatable {
        case notSignedIn
        case emptyName

        var errorDescription: String? {
            switch self {
            case .notSignedIn: "Sign in to rename the project."
            case .emptyName: "Enter a name. A name made only of spaces is not allowed."
            }
        }
    }

    /// Any signed-in user may rename the project. A blank or spaces-only name is refused, and the name is trimmed.
    static func rename(_ project: Project, to name: String) throws {
        guard AuthSession.shared.current != nil else { throw RenameError.notSignedIn }
        let value = name.trimmed
        guard !value.isEmpty else { throw RenameError.emptyName }
        project.name = value
    }
}
