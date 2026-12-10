import CSQLite
import Foundation
import XCTest

@testable import MoneyLogCore

final class SQLiteStorageTests: XCTestCase {
  @MainActor func testLargeHistoryEditsOnlyOneDatabaseRow() async throws {
    let folder = try directory()
    let file = folder.appendingPathComponent("history.json")
    var history = LocalHistory(HistorySnapshot(try Ledger(currency: "RUB")))
    for index in 0..<10_000 {
      let id = UUID().uuidString
      history.snapshot.ledger.entries[id] = Entry(
        id: id, categoryID: "expense.0", amount: 250, day: Day(2026, 12, 9),
        note: "Покупка \(index)", stamp: .next(Date()), isDeleted: false)
    }
    try JSONEncoder().encode(history).write(to: file)
    let store = try LedgerRepository(file: file)
    XCTAssertEqual(store.local?.snapshot.ledger.entries.count, 10_000)
    var database: OpaquePointer?
    let databaseURL = file.deletingPathExtension().appendingPathExtension("sqlite")
    XCTAssertEqual(sqlite3_open(databaseURL.path, &database), SQLITE_OK)
    defer { sqlite3_close(database) }
    XCTAssertEqual(
      sqlite3_exec(
        database,
        """
        CREATE TABLE audit (changes INTEGER);
        INSERT INTO audit VALUES(0);
        CREATE TRIGGER count_updates AFTER UPDATE ON entries
        BEGIN UPDATE audit SET changes = changes + 1; END;
        CREATE TRIGGER reject_deletes BEFORE DELETE ON entries
        BEGIN SELECT RAISE(ABORT, 'unexpected rewrite'); END;
        """, nil, nil, nil), SQLITE_OK)
    let entry = try XCTUnwrap(history.snapshot.ledger.entries.values.first)
    let category = try XCTUnwrap(history.snapshot.ledger.categories["expense.0"])
    try store.save(
      id: entry.id, expression: "300", category: category, day: entry.day, note: entry.note,
      generation: history.snapshot.generation, editing: true)
    var statement: OpaquePointer?
    XCTAssertEqual(
      sqlite3_prepare_v2(database, "SELECT changes FROM audit", -1, &statement, nil), SQLITE_OK)
    defer { sqlite3_finalize(statement) }
    XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
    XCTAssertEqual(sqlite3_column_int(statement, 0), 1)
    let reopened = try LedgerRepository(file: databaseURL)
    let ledger = try XCTUnwrap(reopened.local?.snapshot.ledger)
    XCTAssertEqual(Totals(ledger, period: Period(.all)).expense, 2_500_050)
  }

  private func directory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    addTeardownBlock { try? FileManager.default.removeItem(at: url) }
    return url
  }

  @MainActor func testMigratesJSONOnceAndKeepsOriginalBackup() async throws {
    let folder = try directory()
    let file = folder.appendingPathComponent("history.json")
    var old = LocalHistory(HistorySnapshot(try Ledger(currency: "EUR")))
    let id = UUID().uuidString
    old.snapshot.ledger.entries[id] = Entry(
      id: id, categoryID: "expense.1", amount: Decimal(string: "12.50")!,
      day: Day(2026, 12, 9), note: "Кофе ☕️", stamp: .next(Date()), isDeleted: false
    )
    let original = try JSONEncoder().encode(old)
    try original.write(to: file)
    let migrated = try LedgerRepository(file: file)
    XCTAssertEqual(migrated.local, old)
    XCTAssertEqual(try Data(contentsOf: file), original)
    let sqlite = file.deletingPathExtension().appendingPathExtension("sqlite")
    XCTAssertTrue(
      String(decoding: try Data(contentsOf: sqlite).prefix(15), as: UTF8.self).hasPrefix(
        "SQLite format 3"))
    try migrated.setDeleted(true, id: id, generation: old.snapshot.generation)
    let reopened = try LedgerRepository(file: sqlite)
    XCTAssertEqual(reopened.local?.snapshot.ledger.entries[id]?.isDeleted, true)
    XCTAssertEqual(reopened.local?.snapshot.ledger.entries[id]?.note, "Кофе ☕️")
  }

  @MainActor func testCorruptLegacyFileCannotBecomeAnEmptyHistory() async throws {
    let file = try directory().appendingPathComponent("history.json")
    let broken = Data("corrupt backup".utf8)
    try broken.write(to: file)
    XCTAssertThrowsError(try LedgerRepository(file: file))
    XCTAssertEqual(try Data(contentsOf: file), broken)
    XCTAssertThrowsError(try LedgerRepository(file: file))
  }

  @MainActor func testStaleWriterCannotOverwriteAnotherConnection() async throws {
    let file = try directory().appendingPathComponent("history.sqlite")
    let first = try LedgerRepository(file: file)
    try first.create(currency: "RUB")
    let second = try LedgerRepository(file: file)
    let state = try XCTUnwrap(first.local?.snapshot)
    let category = try XCTUnwrap(state.ledger.categories["expense.0"])
    let id = UUID().uuidString
    try first.save(
      id: id, expression: "300", category: category, day: Day(), note: "",
      generation: state.generation)
    XCTAssertThrowsError(
      try second.save(
        id: UUID().uuidString, expression: "500", category: category, day: Day(), note: "",
        generation: state.generation
      ))
    let reopened = try LedgerRepository(file: file)
    XCTAssertEqual(reopened.local?.snapshot.ledger.entries.count, 1)
    XCTAssertEqual(reopened.local?.snapshot.ledger.entries[id]?.amount, 300)
  }

  @MainActor func testSQLFailureRollsBackCategoryAndPurchaseTogether() async throws {
    let file = try directory().appendingPathComponent("history.sqlite")
    let store = try LedgerRepository(file: file)
    try store.create(currency: "RUB")
    let before = try XCTUnwrap(store.local)
    var database: OpaquePointer?
    XCTAssertEqual(sqlite3_open(file.path, &database), SQLITE_OK)
    defer { sqlite3_close(database) }
    XCTAssertEqual(
      sqlite3_exec(
        database,
        """
        CREATE TRIGGER reject_entry BEFORE INSERT ON entries
        BEGIN SELECT RAISE(ABORT, 'simulated disk failure'); END
        """, nil, nil, nil), SQLITE_OK)
    let category = Category(
      kind: .expense, name: "Доставка", symbol: "basket.fill", color: "123456")
    XCTAssertThrowsError(
      try store.save(
        id: UUID().uuidString, expression: "700", category: category, day: Day(), note: "",
        generation: before.snapshot.generation, creatingCategory: true
      ))
    XCTAssertEqual(store.local, before)
    XCTAssertEqual(try LedgerRepository(file: file).local, before)
  }

  @MainActor func testAccountBindingSurvivesRelaunchAndRestore() async throws {
    let file = try directory().appendingPathComponent("history.sqlite")
    let store = try LedgerRepository(file: file)
    try store.create(currency: "RUB")
    XCTAssertTrue(try store.bindCloudAccount("account-a"))
    try store.restore(Backup(Ledger(currency: "EUR")))
    let reopened = try LedgerRepository(file: file)
    XCTAssertTrue(try reopened.bindCloudAccount("account-a"))
    XCTAssertFalse(try reopened.bindCloudAccount("account-b"))
    XCTAssertEqual(reopened.local?.snapshot.ledger.currency, "EUR")
  }

  @MainActor func testNewerSchemaIsRejectedWithoutChangingData() async throws {
    let file = try directory().appendingPathComponent("history.sqlite")
    let store = try LedgerRepository(file: file)
    try store.create(currency: "RUB")
    var database: OpaquePointer?
    XCTAssertEqual(sqlite3_open(file.path, &database), SQLITE_OK)
    defer { sqlite3_close(database) }
    XCTAssertEqual(sqlite3_exec(database, "PRAGMA user_version = 999", nil, nil, nil), SQLITE_OK)
    XCTAssertThrowsError(try LedgerRepository(file: file))
    XCTAssertEqual(sqlite3_exec(database, "PRAGMA user_version = 1", nil, nil, nil), SQLITE_OK)
    XCTAssertEqual(try LedgerRepository(file: file).local, store.local)
  }
}
