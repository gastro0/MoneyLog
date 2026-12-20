import Foundation

import XCTest

@testable import MoneyLogCore

final class CategoryDeletionTests: XCTestCase {
  @MainActor func testDeletingUsedCategoriesKeepsEntriesTotalsAndPersistsAcrossRestart()
    async throws
  {
    let (store, file) = try repository()
    let state = try XCTUnwrap(store.local?.snapshot)
    let expense = try XCTUnwrap(state.ledger.categories["expense.0"])
    let income = try XCTUnwrap(state.ledger.categories["income.0"])
    for (category, amount) in [(expense, "250"), (income, "1000")] {
      try store.save(
        id: UUID().uuidString, expression: amount, category: category,
        day: Day(), note: "До удаления", generation: state.generation)
      try store.deleteCategory(id: category.id, generation: state.generation)
    }
    let ledger = try XCTUnwrap(store.local?.snapshot.ledger)
    XCTAssertEqual(ledger.history(in: Period(.all)).count, 2)
    XCTAssertEqual(Totals(ledger, period: Period(.all)).expense, 250)
    XCTAssertEqual(Totals(ledger, period: Period(.all)).income, 1000)
    XCTAssertFalse(ledger.ranked(.expense).contains { $0.id == expense.id })
    XCTAssertFalse(ledger.ranked(.income).contains { $0.id == income.id })
    XCTAssertTrue(ledger.historyCategories.contains { $0.id == expense.id })
    XCTAssertTrue(ledger.historyCategories.contains { $0.id == income.id })
    try ledger.validate()
    let reopened = try LedgerRepository(file: file)
    XCTAssertEqual(reopened.local?.snapshot.ledger, ledger)
  }

  @MainActor func testDeletedCategoryRejectsNewEntriesAndStaleRenameButAllowsEditingOldEntry()
    async throws
  {
    let (store, _) = try repository()
    let state = try XCTUnwrap(store.local?.snapshot)
    let category = try XCTUnwrap(state.ledger.categories["expense.0"])
    let id = UUID().uuidString
    try store.save(
      id: id, expression: "10", category: category, day: Day(), note: "",
      generation: state.generation)
    try store.deleteCategory(id: category.id, generation: state.generation)
    let before = store.local
    XCTAssertThrowsError(
      try store.save(
        id: UUID().uuidString, expression: "20", category: category, day: Day(), note: "",
        generation: state.generation)
    ) { XCTAssertEqual($0 as? LedgerError, .unknownCategory) }
    XCTAssertThrowsError(try store.saveCategory(category, generation: state.generation)) {
      XCTAssertEqual($0 as? LedgerError, .unknownCategory)
    }
    XCTAssertEqual(store.local, before)
    try store.save(
      id: id, expression: "15", category: category, day: Day(), note: "Исправлено",
      generation: state.generation, editing: true)
    XCTAssertEqual(store.local?.snapshot.ledger.entries[id]?.amount, 15)
    XCTAssertEqual(store.local?.snapshot.ledger.categories[category.id]?.isDeleted, true)
  }

  @MainActor func testDeletingUnusedCategoryIsIdempotentAndRejectsStaleGeneration() async throws {
    let (store, _) = try repository()
    let state = try XCTUnwrap(store.local?.snapshot)
    try store.deleteCategory(id: "expense.0", generation: state.generation)
    let revision = store.revision
    try store.deleteCategory(id: "expense.0", generation: state.generation)
    XCTAssertEqual(store.revision, revision)
    XCTAssertFalse(store.local!.snapshot.ledger.activeCategories.contains { $0.id == "expense.0" })
    XCTAssertFalse(store.local!.snapshot.ledger.historyCategories.contains { $0.id == "expense.0" })
    let before = store.local
    XCTAssertThrowsError(try store.deleteCategory(id: "income.0", generation: UUID())) {
      XCTAssertEqual($0 as? LedgerError, .changedHistory)
    }
    XCTAssertThrowsError(try store.deleteCategory(id: "missing", generation: state.generation)) {
      XCTAssertEqual($0 as? LedgerError, .unknownCategory)
    }
    XCTAssertEqual(store.local, before)
  }

  @MainActor func testRepeatedSyncDoesNotResurrectCategoryAfterLaterOfflineRename() async throws {
    let (a, _) = try repository()
    let (b, _) = try repository()
    let shared = try a.prepareSync(remote: b.local?.snapshot)
    _ = try b.prepareSync(remote: shared)
    let state = try XCTUnwrap(a.local?.snapshot)
    var category = try XCTUnwrap(state.ledger.categories["expense.0"])
    let now = Date()
    try a.deleteCategory(id: category.id, generation: state.generation, now: now)
    category.name = "Переименована офлайн"
    try b.saveCategory(category, generation: state.generation, now: now.addingTimeInterval(60))
    let deleted = try XCTUnwrap(a.local?.snapshot)
    let renamed = try XCTUnwrap(b.local?.snapshot)
    for pair in [(deleted, renamed), (renamed, deleted)] {
      guard case .merged(let merged) = HistoryMerge.merge(pair.0, pair.1) else {
        return XCTFail("Ожидалось объединение")
      }
      XCTAssertEqual(merged.ledger.categories[category.id]?.isDeleted, true)
    }
    for _ in 0..<3 {
      let sent = try XCTUnwrap(a.prepareSync(remote: b.local?.snapshot))
      _ = try b.prepareSync(remote: sent)
    }
    XCTAssertEqual(a.local?.snapshot, b.local?.snapshot)
    XCTAssertEqual(a.local?.snapshot.ledger.categories[category.id]?.isDeleted, true)
  }

  @MainActor func testBackupKeepsDeletionAndExplicitRestoreCanRestoreOlderCategory() async throws {
    let (store, _) = try repository()
    let state = try XCTUnwrap(store.local?.snapshot)
    let original = Backup(state.ledger)
    try store.deleteCategory(id: "expense.0", generation: state.generation)
    let deleted = try XCTUnwrap(store.local?.snapshot)
    let backup = try Backup.read(Backup(deleted.ledger).data())
    try store.restore(backup)
    XCTAssertEqual(store.local?.snapshot.ledger.categories["expense.0"]?.isDeleted, true)
    try store.restore(original)
    XCTAssertEqual(store.local?.snapshot.ledger.categories["expense.0"]?.isDeleted, false)
    _ = try store.prepareSync(remote: deleted)
    XCTAssertEqual(store.local?.snapshot.ledger.categories["expense.0"]?.isDeleted, false)
  }

  func testLegacyCategoryWithoutDeletionFieldRemainsUsable() throws {
    var category = Category(kind: .expense, name: "Старая", symbol: "star.fill")
    category.isDeleted = true
    var payload = try XCTUnwrap(
      JSONSerialization.jsonObject(
        with: JSONEncoder().encode(category)) as? [String: Any])
    payload.removeValue(forKey: "deletionState")
    let decoded = try JSONDecoder().decode(
      Category.self, from: JSONSerialization.data(withJSONObject: payload))
    XCTAssertFalse(decoded.isDeleted)
    XCTAssertEqual(decoded.name, "Старая")
  }

  @MainActor private func repository() throws -> (LedgerRepository, URL) {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("history.sqlite")
    let store = try LedgerRepository(file: file)
    try store.create(currency: "RUB")
    return (store, file)
  }
}
