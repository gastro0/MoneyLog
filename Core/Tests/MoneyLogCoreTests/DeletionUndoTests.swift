import Foundation

import XCTest

@testable import MoneyLogCore

final class DeletionUndoTests: XCTestCase {
  func testUndoExpiresExactlyAfterTenSeconds() {
    let now = Date(timeIntervalSince1970: 1000)
    let generation = UUID()
    let request = DeletionUndo(entryID: "entry", generation: generation, now: now)
    XCTAssertTrue(request.canUndo(in: generation, at: now))
    XCTAssertTrue(request.canUndo(in: generation, at: now.addingTimeInterval(9.999)))
    XCTAssertFalse(request.canUndo(in: generation, at: now.addingTimeInterval(10)))
    XCTAssertFalse(request.canUndo(in: generation, at: now.addingTimeInterval(100)))
  }

  func testUndoCannotModifyReplacedHistory() {
    let now = Date(timeIntervalSince1970: 1000)
    let request = DeletionUndo(entryID: "same-entry-id", generation: UUID(), now: now)
    XCTAssertFalse(request.canUndo(in: UUID(), at: now.addingTimeInterval(1)))
    XCTAssertTrue(request.canUndo(in: request.generation, at: now.addingTimeInterval(1)))
  }

  func testNormalSyncMergeKeepsUndoButReplacementInvalidatesIt() {
    let now = Date(timeIntervalSince1970: 1000)
    let original = UUID()
    let request = DeletionUndo(entryID: "entry", generation: original, now: now)
    let mergedMembers = Set([original, UUID()])
    XCTAssertTrue(request.canUndo(in: mergedMembers, at: now.addingTimeInterval(5)))
    XCTAssertFalse(request.canUndo(in: mergedMembers, at: now.addingTimeInterval(10)))
    let replacedMembers = Set([UUID()])
    XCTAssertFalse(request.canUndo(in: replacedMembers, at: now.addingTimeInterval(5)))
  }

  func testDeletingSameEntryAgainGetsNewTimerIdentityAndDeadline() {
    let now = Date(timeIntervalSince1970: 1000)
    let generation = UUID()
    let first = DeletionUndo(entryID: "entry", generation: generation, now: now)
    let next = DeletionUndo(
      entryID: "entry", generation: generation, now: now.addingTimeInterval(8))
    XCTAssertNotEqual(first.id, next.id)
    XCTAssertFalse(first.canUndo(in: generation, at: now.addingTimeInterval(11)))
    XCTAssertTrue(next.canUndo(in: generation, at: now.addingTimeInterval(11)))
    XCTAssertFalse(next.canUndo(in: generation, at: now.addingTimeInterval(18)))
  }

  func testNewestDeletionHasItsOwnEntryAndFullUndoWindow() {
    let now = Date(timeIntervalSince1970: 1000)
    let generation = UUID()
    let first = DeletionUndo(entryID: "first", generation: generation, now: now)
    let next = DeletionUndo(
      entryID: "second", generation: generation, now: now.addingTimeInterval(5))
    XCTAssertEqual(next.entryID, "second")
    XCTAssertNotEqual(first.id, next.id)
    XCTAssertFalse(first.canUndo(in: generation, at: now.addingTimeInterval(12)))
    XCTAssertTrue(next.canUndo(in: generation, at: now.addingTimeInterval(12)))
    XCTAssertFalse(next.canUndo(in: generation, at: now.addingTimeInterval(15)))
  }
}
