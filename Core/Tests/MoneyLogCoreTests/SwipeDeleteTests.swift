import Foundation

import XCTest

@testable import MoneyLogCore

final class SwipeDeleteTests: XCTestCase {
  @MainActor func testUndoRestoresNormalPresentationForReusedDeletedRow() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    let store = try LedgerRepository(file: folder.appendingPathComponent("history.sqlite"))
    try store.create(currency: "RUB")
    let snapshot = try XCTUnwrap(store.local?.snapshot)
    let category = try XCTUnwrap(snapshot.ledger.categories["expense.0"])
    let id = UUID().uuidString
    try store.save(
      id: id, expression: "250", category: category, day: Day(), note: "Запись",
      generation: snapshot.generation)
    let original = try XCTUnwrap(store.local?.snapshot.ledger.entries[id])
    var state = SwipeDeleteState()
    state.synchronize(with: original.stamp)
    state.begin(rowWidth: 360)
    XCTAssertEqual(state.finish(translation: -300), .delete)
    state.remove(rowWidth: 360)
    XCTAssertTrue(state.isDeleting)
    try store.setDeleted(true, id: id, generation: snapshot.generation)
    try store.setDeleted(false, id: id, generation: snapshot.generation)
    let restored = try XCTUnwrap(store.local?.snapshot.ledger.entries[id])
    XCTAssertNotEqual(restored.stamp, original.stamp)
    XCTAssertEqual(restored.amount, original.amount)
    XCTAssertEqual(restored.note, original.note)
    // The first restored frame must be normal even before SwiftUI commits onChange.
    let rendered = state.presentation(for: restored.stamp)
    XCTAssertEqual(rendered.reveal, 0)
    XCTAssertFalse(rendered.isDeleting)
    XCTAssertFalse(rendered.isDragging)
    XCTAssertFalse(rendered.isArmed)
    state.synchronize(with: restored.stamp)
    state.begin(rowWidth: 360)
    state.update(translation: -50)
    XCTAssertTrue(state.isDragging)
    XCTAssertEqual(state.reveal, 50)
  }

  func testSameRevisionKeepsLiveGestureProgress() {
    var state = SwipeDeleteState()
    state.synchronize(with: .seed)
    state.begin(rowWidth: 360)
    state.update(translation: -120)
    state.synchronize(with: .seed)
    XCTAssertEqual(state.reveal, 120)
    XCTAssertTrue(state.isDragging)
    XCTAssertEqual(state.presentation(for: .seed).reveal, 120)
  }

  func testRepeatedRestorationClearsAllDeletionFlags() {
    var state = SwipeDeleteState()
    var revision = EditStamp.seed
    state.synchronize(with: revision)
    for _ in 0..<3 {
      state.begin(rowWidth: 360)
      XCTAssertEqual(state.finish(translation: -300), .delete)
      state.remove(rowWidth: 360)
      XCTAssertTrue(state.isDeleting)
      revision = .next(Date(), after: revision)
      state.synchronize(with: revision)
      XCTAssertEqual(state.reveal, 0)
      XCTAssertFalse(state.isDeleting)
      XCTAssertFalse(state.isDragging)
      XCTAssertFalse(state.isArmed)
    }
  }

  func testRowFollowsFingerAndAllowsReversingDirection() {
    var state = SwipeDeleteState()
    state.begin(rowWidth: 360)
    state.update(translation: -120)
    XCTAssertEqual(state.reveal, 120)
    state.update(translation: -60)
    XCTAssertEqual(state.reveal, 60)
    state.update(translation: 20)
    XCTAssertEqual(state.reveal, 0)
    XCTAssertEqual(state.finish(translation: 20), .close)
  }

  func testShortSwipeRevealsActionWithoutDeleting() {
    var state = SwipeDeleteState()
    state.begin(rowWidth: 360)
    XCTAssertEqual(state.finish(translation: -70), .reveal)
    XCTAssertEqual(state.reveal, 88)
    XCTAssertFalse(state.isDragging)
    XCTAssertFalse(state.isArmed)
  }

  func testSmallSwipeReturnsToClosedPosition() {
    var state = SwipeDeleteState()
    state.begin(rowWidth: 360)
    XCTAssertEqual(state.finish(translation: -20), .close)
    XCTAssertEqual(state.reveal, 0)
  }

  func testCrossingThresholdAndReturningDoesNotDelete() {
    var state = SwipeDeleteState()
    state.begin(rowWidth: 360)
    state.update(translation: -260)
    XCTAssertTrue(state.isArmed)
    state.update(translation: -150)
    XCTAssertFalse(state.isArmed)
    XCTAssertEqual(state.finish(translation: -150), .reveal)
    XCTAssertEqual(state.reveal, 88)
  }

  func testFullSwipeCommitsOnlyOnReleaseAndOnlyOnce() {
    var state = SwipeDeleteState()
    state.begin(rowWidth: 360)
    state.update(translation: -260)
    XCTAssertTrue(state.isDragging)
    XCTAssertTrue(state.isArmed)
    XCTAssertEqual(state.finish(translation: -260), .delete)
    XCTAssertFalse(state.isDragging)
    XCTAssertEqual(state.finish(translation: -260), .close)
  }

  func testCancelledArmedGestureCannotDelete() {
    var state = SwipeDeleteState()
    state.begin(rowWidth: 360)
    state.update(translation: -300)
    state.cancel()
    XCTAssertEqual(state.reveal, 0)
    XCTAssertFalse(state.isArmed)
    XCTAssertEqual(state.finish(translation: -300), .close)
  }

  func testOpenActionCanBeDraggedAgainAndOverswipeIsClamped() {
    var state = SwipeDeleteState()
    state.begin(rowWidth: 360)
    XCTAssertEqual(state.finish(translation: -70), .reveal)
    state.begin(rowWidth: 360)
    state.update(translation: -100)
    XCTAssertEqual(state.reveal, 188)
    XCTAssertEqual(state.finish(translation: 120), .close)
    for width in [288.0, 360.0, 600.0] {
      state.begin(rowWidth: width)
      state.update(translation: -10000)
      XCTAssertEqual(state.reveal, width)
      XCTAssertTrue(state.isArmed)
      state.cancel()
      state.begin(rowWidth: width)
      XCTAssertEqual(state.finish(translation: -width * 0.8), .delete)
      state.remove(rowWidth: width)
      XCTAssertEqual(state.reveal, width)
      state.cancel()
    }
  }
}
