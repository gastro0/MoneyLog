import Foundation

import XCTest

@testable import MoneyLogCore

final class HistoryOrderTests: XCTestCase {
  private let day = Day(2026, 12, 14)

  @MainActor func testUndoReturnsMiddleRecordToOriginalPositionEveryTime() async throws {
    let (store, _) = try repository()
    let original = try seed(store)
    let target = original[2]
    let snapshot = try XCTUnwrap(store.local?.snapshot)
    let orderStamp = try XCTUnwrap(snapshot.ledger.entries[target]).historyOrder
    for cycle in 0..<3 {
      try store.setDeleted(
        true, id: target, generation: snapshot.generation,
        now: Date(timeIntervalSince1970: Double(500 + cycle * 2)))
      XCTAssertEqual(
        store.local!.snapshot.ledger.history(in: Period(.all)).map(\.id),
        original.filter { $0 != target })
      let deletedStamp = try XCTUnwrap(store.local?.snapshot.ledger.entries[target]?.stamp)
      try store.setDeleted(
        false, id: target, generation: snapshot.generation,
        now: Date(timeIntervalSince1970: Double(501 + cycle * 2)))
      let ledger = try XCTUnwrap(store.local?.snapshot.ledger)
      XCTAssertEqual(ledger.history(in: Period(.all)).map(\.id), original)
      XCTAssertEqual(ledger.historyDays(in: Period(.all)).first?.entries.map(\.id), original)
      XCTAssertEqual(
        ledger.history(in: Period(.day, anchor: day), categoryID: "expense.0").map(\.id),
        original.filter { ledger.entries[$0]?.categoryID == "expense.0" })
      XCTAssertEqual(ledger.entries[target]?.historyOrder, orderStamp)
      XCTAssertGreaterThan(ledger.entries[target]!.stamp, deletedStamp)
      XCTAssertEqual(Totals(ledger, period: Period(.all)).expense, 60)
      XCTAssertEqual(Totals(ledger, period: Period(.all)).income, 100)
    }
  }

  @MainActor func testOrderSurvivesRestartBackupAndRestore() async throws {
    let (store, file) = try repository()
    let expected = try seed(store)
    let generation = try XCTUnwrap(store.local?.snapshot.generation)
    try store.setDeleted(true, id: expected[2], generation: generation)
    try store.setDeleted(false, id: expected[2], generation: generation)
    let reopened = try LedgerRepository(file: file)
    XCTAssertEqual(reopened.local!.snapshot.ledger.history(in: Period(.all)).map(\.id), expected)
    let backup = try Backup.read(Backup(reopened.local!.snapshot.ledger).data())
    let (other, _) = try repository()
    try other.restore(backup)
    let restoredGeneration = try XCTUnwrap(other.local?.snapshot.generation)
    try other.setDeleted(true, id: expected[2], generation: restoredGeneration)
    try other.setDeleted(false, id: expected[2], generation: restoredGeneration)
    XCTAssertEqual(other.local!.snapshot.ledger.history(in: Period(.all)).map(\.id), expected)
  }

  @MainActor func testLegacyFilePreservesItsOrderDuringUndoAndEditing() async throws {
    let folder = try directory()
    let file = folder.appendingPathComponent("history.json")
    let original = legacyLedger()
    let expected = original.history(in: Period(.all)).map(\.id)
    try JSONEncoder().encode(LocalHistory(HistorySnapshot(original))).write(to: file)
    let store = try LedgerRepository(file: file)
    let snapshot = try XCTUnwrap(store.local?.snapshot)
    let target = try XCTUnwrap(snapshot.ledger.entries[expected[1]])
    XCTAssertNil(target.orderStamp)
    try store.setDeleted(true, id: target.id, generation: snapshot.generation)
    try store.setDeleted(false, id: target.id, generation: snapshot.generation)
    XCTAssertEqual(store.local!.snapshot.ledger.history(in: Period(.all)).map(\.id), expected)
    try store.save(
      id: target.id, expression: "99", category: snapshot.ledger.categories[target.categoryID]!,
      day: target.day, note: "Правка", generation: snapshot.generation, editing: true)
    XCTAssertEqual(store.local!.snapshot.ledger.history(in: Period(.all)).map(\.id), expected)
    XCTAssertEqual(store.local?.snapshot.ledger.entries[target.id]?.orderStamp, target.stamp)
    try store.local!.snapshot.validate()
  }

  @MainActor func testRepeatedSyncKeepsOrderAfterUndoAndConcurrentEdit() async throws {
    let (a, _) = try repository()
    let (b, _) = try repository()
    let expected = try seed(a)
    let shared = try a.prepareSync(remote: b.local?.snapshot)
    _ = try b.prepareSync(remote: shared)
    let snapshot = try XCTUnwrap(a.local?.snapshot)
    try a.setDeleted(
      true, id: expected[2], generation: snapshot.generation,
      now: Date(timeIntervalSince1970: 500))
    try a.setDeleted(
      false, id: expected[2], generation: snapshot.generation,
      now: Date(timeIntervalSince1970: 501))
    let edited = try XCTUnwrap(b.local?.snapshot.ledger.entries[expected[3]])
    try b.save(
      id: edited.id, expression: "77", category: snapshot.ledger.categories[edited.categoryID]!,
      day: edited.day, note: "Офлайн", generation: snapshot.generation, editing: true,
      now: Date(timeIntervalSince1970: 600))
    for _ in 0..<3 {
      let sent = try a.prepareSync(remote: b.local?.snapshot)
      _ = try b.prepareSync(remote: sent)
      XCTAssertEqual(a.local!.snapshot.ledger.history(in: Period(.all)).map(\.id), expected)
      XCTAssertEqual(b.local!.snapshot.ledger.history(in: Period(.all)).map(\.id), expected)
    }
    XCTAssertEqual(a.local?.snapshot, b.local?.snapshot)
    XCTAssertEqual(a.local?.snapshot.ledger.entries.count, 4)
    XCTAssertEqual(a.local?.snapshot.ledger.entries[edited.id]?.amount, 77)
  }

  func testOlderClientCannotLoseKnownOrderAndMergeIsSymmetric() throws {
    for knownOrder in [false, true] {
      var ledger = legacyLedger()
      let expected = ledger.history(in: Period(.all)).map(\.id)
      if knownOrder {
        for id in expected {
          var entry = ledger.entries[id]!
          entry.orderStamp = entry.stamp
          ledger.entries[id] = entry
        }
      }
      let local = HistorySnapshot(ledger)
      var remote = local
      let old = try XCTUnwrap(ledger.entries[expected[1]])
      remote.ledger.entries[old.id] = Entry(
        id: old.id, categoryID: old.categoryID, amount: 999,
        day: old.day, note: "Старый клиент", stamp: .next(Date(timeIntervalSince1970: 600)),
        isDeleted: false)
      var results: [HistorySnapshot] = []
      for pair in [(local, remote), (remote, local)] {
        guard case .merged(let merged) = HistoryMerge.merge(pair.0, pair.1) else {
          return XCTFail("Ожидалось объединение")
        }
        XCTAssertEqual(merged.ledger.history(in: Period(.all)).map(\.id), expected)
        XCTAssertEqual(merged.ledger.entries[old.id]?.amount, 999)
        results.append(merged)
      }
      XCTAssertEqual(results[0], results[1])
    }
  }

  private func legacyLedger() -> Ledger {
    var ledger = try! Ledger(currency: "RUB")
    for time in [100.0, 200.0, 300.0] {
      let id = UUID().uuidString
      ledger.entries[id] = Entry(
        id: id, categoryID: "expense.0", amount: 10, day: day,
        note: "Старая запись", stamp: .next(Date(timeIntervalSince1970: time)), isDeleted: false)
    }
    return ledger
  }

  @MainActor private func seed(_ store: LedgerRepository) throws -> [String] {
    let snapshot = try XCTUnwrap(store.local?.snapshot)
    for (time, category, amount) in [
      (100.0, "expense.0", "10"), (200, "expense.0", "20"),
      (250, "income.0", "100"), (300, "expense.0", "30"),
    ] {
      try store.save(
        id: UUID().uuidString, expression: amount, category: snapshot.ledger.categories[category]!,
        day: day, note: "Порядок", generation: snapshot.generation,
        now: Date(timeIntervalSince1970: time))
    }
    return try XCTUnwrap(store.local?.snapshot.ledger.history(in: Period(.all)).map(\.id))
  }

  @MainActor private func repository() throws -> (LedgerRepository, URL) {
    let file = try directory().appendingPathComponent("history.sqlite")
    let store = try LedgerRepository(file: file)
    try store.create(currency: "RUB")
    return (store, file)
  }

  private func directory() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    return folder
  }
}
