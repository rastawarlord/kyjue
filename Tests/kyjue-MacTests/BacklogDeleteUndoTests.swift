import XCTest
import SwiftData
@testable import Kyjue

@MainActor
final class BacklogDeleteUndoTests: XCTestCase {

    func testUndoingABacklogDeleteRestoresTheDeletedItemWithItsChildAndComment() throws {
        let context = try TestSupport.makeContext()
        let project = TestSupport.makeProject(in: context)

        let parent = WorkItem(itemKey: "ALP-1", numericId: 1, summary: "Parent story", type: .story)
        parent.project = project
        context.insert(parent)

        let child = WorkItem(itemKey: "ALP-2", numericId: 2, summary: "Child task", type: .task)
        child.project = project
        child.parent = parent
        context.insert(child)

        let comment = ItemComment(body: "Keep this", author: "Ada")
        comment.item = parent
        context.insert(comment)
        try context.save()

        let parentID = parent.id
        let fileURL = try TestSupport.makeTemporaryFolder().appending(path: "change-history.json")
        let history = ChangeHistory(fileURL: fileURL)

        // The same order the Backlog uses: snapshot, record the undoable entry, then delete.
        let snapshot = WorkItemSnapshot.capture([parent])
        history.record("Deleted ALP-1 Parent story", actor: "Ada", steps: [.workItemSnapshot(snapshot)])
        context.delete(parent)
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkItem>()), 0, "The delete removes the parent and its child.")

        let entry = try XCTUnwrap(history.entries.first)
        try history.undo(entry, projectContext: context)

        let restored = try XCTUnwrap(
            context.fetch(FetchDescriptor<WorkItem>(predicate: #Predicate { $0.id == parentID })).first,
            "Undo puts the deleted parent back with the same ID."
        )
        XCTAssertEqual(restored.summary, "Parent story")
        XCTAssertEqual(restored.children.map(\.summary), ["Child task"], "Undo restores the child under the parent.")
        XCTAssertEqual(restored.comments.map(\.body), ["Keep this"], "Undo restores the parent's comment.")
        XCTAssertEqual(history.entries.first?.kind, .permanent, "Undo records a permanent 'Undid' entry.")
        XCTAssertEqual(history.entries.dropFirst().first?.undone, true, "The original delete entry is marked undone.")
    }
}
