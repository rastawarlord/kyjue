import Foundation
import SwiftData
import os

/// Commands sent to the app as kyjue:// links. AI agents use `heartbeat` to check in.
/// `account` and `assign` exist only in Debug builds, so a release build cannot create accounts
/// or reassign work from a link.
@MainActor
enum KyjueURLHandler {
    private static let logger = Logger(subsystem: "org.kyjue", category: "url")

    enum Outcome: Equatable {
        case checkedIn(item: String)
        case replied(item: String)
        case assigned(item: String, to: String)
        case accountCreated(username: String)
        case rejected(reason: String)
        case ignored
    }

    @discardableResult
    static func handle(_ url: URL, context: ModelContext) -> Outcome {
        guard url.scheme == "kyjue", let host = url.host else { return .ignored }
        let query = parameters(of: url)
        let outcome: Outcome
        switch host {
        case "heartbeat":
            outcome = heartbeat(query, context: context)
        case "reply":
            outcome = reply(query, context: context)
        #if DEBUG
        case "account":
            outcome = createAgentAccount(query, context: context)
        case "assign":
            outcome = assign(query, context: context)
        case "change-request":
            outcome = makeChangeRequest(query, context: context)
        #endif
        default:
            outcome = .ignored
        }
        // Commands come from outside the app, so save now rather than wait for autosave.
        do { try context.save() } catch { logger.error("kyjue:// save failed: \(error.localizedDescription, privacy: .public)") }
        logger.info("kyjue:// \(host, privacy: .public) -> \(String(describing: outcome), privacy: .public)")
        return outcome
    }

    /// Reads the query string. Values are not trimmed here; each command decides what counts as blank.
    static func parameters(of url: URL) -> [String: String] {
        var result: [String: String] = [:]
        for item in URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [] {
            result[item.name] = item.value ?? ""
        }
        return result
    }

    /// Checks in for an agent. The agent must sign in with its token, and the item must exist.
    private static func heartbeat(_ query: [String: String], context: ModelContext) -> Outcome {
        guard let agent = query["agent"], let token = query["token"], let key = query["item"] else {
            return .rejected(reason: "heartbeat needs agent, token and item")
        }
        guard let user = try? AuthService.signIn(username: agent, secret: token, context: context),
              user.role == .agent else {
            return .rejected(reason: "agent sign-in failed")
        }
        guard let item = findItem(key, context: context) else {
            return .rejected(reason: "no item \(key)")
        }
        guard HeartbeatReporter.checkIn(agent: user.displayName, on: item, context: context) != nil else {
            return .rejected(reason: "heartbeat was not saved")
        }
        return .checkedIn(item: key)
    }

    /// Posts an agent's answer to an item. Same sign-in rule as heartbeat: the agent's own token.
    private static func reply(_ query: [String: String], context: ModelContext) -> Outcome {
        guard let agent = query["agent"], let token = query["token"], let key = query["item"], let text = query["text"] else {
            return .rejected(reason: "reply needs agent, token, item and text")
        }
        guard let user = try? AuthService.signIn(username: agent, secret: token, context: context),
              user.role == .agent else {
            return .rejected(reason: "agent sign-in failed")
        }
        guard let item = findItem(key, context: context) else {
            return .rejected(reason: "no item \(key)")
        }
        guard WorkItemService.postAgentReply(text, from: user.displayName, on: item, context: context) else {
            return .rejected(reason: "reply was empty")
        }
        return .replied(item: key)
    }

    #if DEBUG
    /// Debug only. Creates an AI agent account. The first run also creates the administrator,
    /// because accounts can only be added by an administrator.
    private static func createAgentAccount(_ query: [String: String], context: ModelContext) -> Outcome {
        guard let name = query["name"], let token = query["token"] else {
            return .rejected(reason: "account needs name and token")
        }
        do {
            let actor: AppUser
            if let admin = try administrator(in: context) {
                actor = admin
            } else {
                guard let adminToken = query["adminToken"] else {
                    return .rejected(reason: "first run needs adminToken")
                }
                actor = try AuthService.createAccount(
                    username: "kyjue-admin", displayName: "Administrator", role: .administrator,
                    secret: adminToken, confirmation: adminToken, by: nil, context: context)
            }
            let agent = try AuthService.createAccount(
                username: name, displayName: name, role: .agent,
                secret: token, confirmation: token, by: actor, context: context)
            try context.save()
            return .accountCreated(username: agent.username)
        } catch {
            return .rejected(reason: "account not created: \(error)")
        }
    }

    /// Debug only. Assigns an item to a named owner through the same change path the app uses.
    private static func assign(_ query: [String: String], context: ModelContext) -> Outcome {
        guard let key = query["item"], let owner = query["to"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !owner.isEmpty else {
            return .rejected(reason: "assign needs item and to")
        }
        guard let item = findItem(key, context: context) else {
            return .rejected(reason: "no item \(key)")
        }
        WorkItemService.change(item, \.assignee, to: owner, field: "assignee", context: context)
        return .assigned(item: key, to: owner)
    }

    /// Debug only. Makes an item a Change Request and names its approver, for the approval queue.
    private static func makeChangeRequest(_ query: [String: String], context: ModelContext) -> Outcome {
        guard let key = query["item"], let approver = query["approver"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !approver.isEmpty else {
            return .rejected(reason: "change-request needs item and approver")
        }
        guard let item = findItem(key, context: context) else {
            return .rejected(reason: "no item \(key)")
        }
        WorkItemService.change(item, \.type, to: .changeRequest, field: "Type", context: context)
        WorkItemService.setApprover(approver, of: item, context: context)
        return .assigned(item: key, to: approver)
    }

    private static func administrator(in context: ModelContext) throws -> AppUser? {
        let admins = try context.fetch(FetchDescriptor<AppUser>())
        return admins.first { $0.role == .administrator && $0.isActive }
    }
    #endif

    private static func findItem(_ key: String, context: ModelContext) -> WorkItem? {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        var descriptor = FetchDescriptor<WorkItem>(predicate: #Predicate { $0.itemKey == trimmed })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }
}
