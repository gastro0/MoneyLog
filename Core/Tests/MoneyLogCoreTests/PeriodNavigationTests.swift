import Foundation

import XCTest

@testable import MoneyLogCore

final class PeriodNavigationTests: XCTestCase {
  func testWeeklyNavigationKeepsWeeksAcrossYearBoundary() {
    let today = Day(2027, 1, 6)
    let current = Period(.week, anchor: today)
    XCTAssertEqual(current.bounds, Day(2027, 1, 4)...Day(2027, 1, 10))
    let previous = current.shifted(-1, through: today)
    XCTAssertEqual(previous.unit, .week)
    XCTAssertEqual(previous.bounds, Day(2026, 12, 28)...Day(2027, 1, 3))
    XCTAssertEqual(previous.shifted(1, through: today).bounds, current.bounds)
    XCTAssertEqual(current.shifted(1, through: today), current)
  }

  func testPreviousEmptyYearShowsZeroInsteadOfSwitchingToMonth() throws {
    let today = Day(2026, 12, 16)
    var ledger = try Ledger(currency: "RUB")
    let entry = Entry(
      id: "current", categoryID: "expense.0", amount: 250,
      day: today, note: "", stamp: .seed, isDeleted: false)
    ledger.entries[entry.id] = entry
    let current = Period(.year, anchor: today)
    let previous = current.shifted(-1, through: today)
    XCTAssertEqual(previous.unit, .year)
    XCTAssertEqual(previous.title, "2025")
    XCTAssertEqual(Totals(ledger, period: previous).expense, 0)
    XCTAssertEqual(Totals(ledger, period: current).expense, 250)
    XCTAssertEqual(previous.shifted(1, through: today).bounds, current.bounds)
  }

  func testAllTimeIncludesEveryYearAndDoesNotShift() throws {
    var ledger = try Ledger(currency: "RUB")
    for (index, year) in [2020, 2025, 2026, 2027].enumerated() {
      let expense = Entry(
        id: "expense-\(year)", categoryID: "expense.0", amount: Decimal(index + 1) * 100,
        day: Day(year, 1, 1), note: "", stamp: .seed, isDeleted: false)
      ledger.entries[expense.id] = expense
      let income = Entry(
        id: "income-\(year)", categoryID: "income.0", amount: 200,
        day: Day(year, 1, 1), note: "", stamp: .seed, isDeleted: false)
      ledger.entries[income.id] = income
    }
    ledger.entries["deleted"] = Entry(
      id: "deleted", categoryID: "expense.0", amount: 9999,
      day: Day(2019, 1, 1), note: "", stamp: .seed, isDeleted: true)
    let all = Period(.all, anchor: Day(2025, 1, 1))
    let totals = Totals(ledger, period: all)
    XCTAssertEqual(totals.expense, 1000)
    XCTAssertEqual(totals.income, 800)
    XCTAssertEqual(ledger.history(in: all).count, 8)
    XCTAssertEqual(all.shifted(-1, through: Day(2027, 3, 7)), all)
    XCTAssertEqual(all.shifted(1, through: Day(2027, 3, 7)), all)
    let custom = Period(.custom, anchor: Day(2025, 1, 1), end: Day(2026, 12, 31))
    XCTAssertEqual(custom.shifted(-1, through: Day(2027, 3, 7)), custom)
    XCTAssertEqual(custom.shifted(1, through: Day(2027, 3, 7)), custom)
  }

  func testEveryUnitStopsAtPeriodContainingLatestFutureTransaction() {
    let today = Day(2026, 12, 16)
    let latest = Day(2027, 3, 7)
    for unit in [PeriodUnit.day, .week, .month, .year] {
      var period = Period(unit, anchor: today)
      for _ in 0..<100 {
        let next = period.shifted(1, through: latest)
        XCTAssertEqual(next.unit, unit)
        if next == period { break }
        XCTAssertLessThanOrEqual(next.bounds!.lowerBound, latest)
        period = next
      }
      XCTAssertTrue(period.contains(latest))
      XCTAssertEqual(period.shifted(1, through: latest), period)
      XCTAssertEqual(period.shifted(-1, through: latest).unit, unit)
      XCTAssertEqual(
        Period(unit, anchor: today).shifted(1, through: today), Period(unit, anchor: today))
    }
  }
}
