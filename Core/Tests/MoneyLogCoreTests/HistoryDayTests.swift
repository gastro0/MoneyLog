import XCTest

@testable import MoneyLogCore

final class HistoryDayTests: XCTestCase {
  func testFullHistoryGroupsByDayAndTotalsByKind() throws {
    var ledger = try Ledger(currency: "RUB")
    let monday = Day(2026, 12, 14)
    let sunday = Day(2026, 12, 13)
    let food = Entry(
      id: "1", categoryID: "expense.0", amount: 250, day: monday, note: "Продукты",
      stamp: .seed, isDeleted: false)
    let taxi = Entry(
      id: "2", categoryID: "expense.7", amount: 100, day: monday, note: "Такси",
      stamp: .seed, isDeleted: false)
    let salary = Entry(
      id: "3", categoryID: "income.0", amount: 1000, day: monday, note: "Зарплата",
      stamp: .seed, isDeleted: false)
    let old = Entry(
      id: "4", categoryID: "expense.0", amount: 50, day: sunday, note: "Вчера",
      stamp: .seed, isDeleted: false)
    let deleted = Entry(
      id: "5", categoryID: "expense.0", amount: 999, day: monday, note: "Удалено",
      stamp: .seed, isDeleted: true)
    ledger.entries = [food, taxi, salary, old, deleted].reduce(into: [:]) { $0[$1.id] = $1 }

    let days = ledger.historyDays(in: Period(.all))
    XCTAssertEqual(days.map(\.day), [monday, sunday])
    XCTAssertEqual(days[0].entries.count, 3)
    XCTAssertEqual(days[0].expense, 350)
    XCTAssertEqual(days[0].income, 1000)
    XCTAssertEqual(days[0].balance, 650)
    XCTAssertEqual(days[1].expense, 50)
    XCTAssertEqual(days[1].income, 0)
    XCTAssertEqual(days[1].balance, -50)
  }

  func testDailyBalanceHandlesIncomeExpenseAndZeroWithDecimalPrecision() throws {
    for (income, expense, expected) in [
      ("55000", "5000", "50000"),
      ("5000", "55000", "-50000"),
      ("5000", "5000", "0"),
      ("0", "0", "0"),
      ("0.30", "0.20", "0.10"),
    ] {
      let summary = HistoryDay(
        day: Day(2026, 12, 15), entries: [],
        expense: try XCTUnwrap(Decimal(string: expense)),
        income: try XCTUnwrap(Decimal(string: income)))
      XCTAssertEqual(summary.balance, try XCTUnwrap(Decimal(string: expected)))
    }
  }

  func testPeriodAndCategoryFilterApplyToDailySummary() throws {
    var ledger = try Ledger(currency: "RUB")
    let monday = Day(2026, 12, 14)
    ledger.entries = [
      "1": Entry(
        id: "1", categoryID: "expense.0", amount: 250, day: monday, note: "",
        stamp: .seed, isDeleted: false),
      "2": Entry(
        id: "2", categoryID: "expense.7", amount: 100, day: monday, note: "",
        stamp: .seed, isDeleted: false),
      "3": Entry(
        id: "3", categoryID: "income.0", amount: 1000, day: monday, note: "",
        stamp: .seed, isDeleted: false),
    ]
    let filtered = ledger.historyDays(
      in: Period(.day, anchor: monday), categoryID: "expense.0")
    XCTAssertEqual(filtered.count, 1)
    XCTAssertEqual(filtered[0].entries.map(\.id), ["1"])
    XCTAssertEqual(filtered[0].expense, 250)
    XCTAssertEqual(filtered[0].income, 0)
    XCTAssertEqual(filtered[0].balance, -250)
    XCTAssertTrue(
      ledger.historyDays(in: Period(.day, anchor: Day(2026, 12, 12))).isEmpty)
  }
}
