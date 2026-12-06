import Foundation

/// Ask an agent (N4). A question is a comment addressed to one agent; the agent's answer is a comment from it.
enum AgentQuestionRules {
    /// The stored comment for a question, or nil when the text or the agent name is blank.
    static func questionBody(_ text: String, agent: String) -> String? {
        let body = WorkItemRules.cleanLongText(text).trimmed
        let name = agent.trimmed
        guard !body.isEmpty, !name.isEmpty, WorkItemRules.fitsLongText(body) else { return nil }
        return "To @\(name): \(body)"
    }

    /// The stored comment for an agent's reply, or nil when the reply is blank.
    static func replyBody(_ text: String) -> String? {
        let body = WorkItemRules.cleanLongText(text).trimmed
        guard !body.isEmpty, WorkItemRules.fitsLongText(body) else { return nil }
        return body
    }

    static func isQuestion(_ comment: ItemComment) -> Bool {
        comment.body.hasPrefix("To @")
    }
}
