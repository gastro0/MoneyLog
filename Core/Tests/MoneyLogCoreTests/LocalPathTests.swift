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
}
