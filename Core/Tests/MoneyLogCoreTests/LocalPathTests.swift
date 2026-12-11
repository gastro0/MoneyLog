import Foundation
import XCTest

@testable import MoneyLogCore

final class LocalPathTests: XCTestCase {
  @MainActor func testCurrencyToExpenseAndTotalsSurvivesReopening() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("history.json")
    let store = try LedgerRepository(file: file)
    try store.create(currency: "RUB")
    let start = try XCTUnwrap(store.local?.snapshot)
    let cafe = try XCTUnwrap(start.ledger.categories["expense.1"])
    let id = UUID().uuidString
    for _ in 0..<2 {
      try store.save(
        id: id, expression: "250 + 90", category: cafe, day: Day(), note: "",
        generation: start.generation)
    }
    let reopened = try XCTUnwrap(LedgerRepository(file: file).local?.snapshot.ledger)
    XCTAssertEqual(reopened.currency, "RUB")
    XCTAssertEqual(reopened.history(in: Period()).map(\.id), [id])
    XCTAssertEqual(Totals(reopened, period: Period()).expense, 340)
  }

  @MainActor func testPendingCurrencyChangeStillProtectsRemoteEntriesAfterReopening() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let localFile = directory.appendingPathComponent("local.sqlite")
    let remoteFile = directory.appendingPathComponent("remote.sqlite")
    let local = try LedgerRepository(file: localFile)
    try local.create(currency: "RUB")
    try local.changeCurrency(to: "EUR", generation: try XCTUnwrap(local.local?.snapshot.generation))

    let remote = try LedgerRepository(file: remoteFile)
    try remote.create(currency: "RUB")
    let remoteState = try XCTUnwrap(remote.local?.snapshot)
    try remote.save(
      id: UUID().uuidString, expression: "10",
      category: try XCTUnwrap(remoteState.ledger.categories["expense.0"]), day: Day(), note: "",
      generation: remoteState.generation)

    let reopened = try LedgerRepository(file: localFile)
    XCTAssertNil(try reopened.prepareSync(remote: remote.local?.snapshot))
    XCTAssertEqual(reopened.local?.snapshot.ledger.currency, "EUR")
  }
}
