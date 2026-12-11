import Foundation
import XCTest

@testable import MoneyLogCore

final class AcceptanceTests: XCTestCase {
  func testCalculatorAndCurrencyPrecision() throws {
    for (expression, amount) in [
      ("1800 ÷ 3", "600"), ("250 + 90", "340"), ("250 − 90", "160"),
      ("90 × 3", "270"), ("100 ÷ 3", "33.33"),
    ] {
      XCTAssertEqual(try Money.amount(expression, currency: "RUB"), Decimal(string: amount))
    }
    for expression in ["", "90 ÷ 0", "0", "1 +", "1 − 2", "0.001", "1 2"] {
      XCTAssertThrowsError(try Money.amount(expression, currency: "RUB"))
    }
    XCTAssertEqual(Money.precision("JPY"), 0)
    XCTAssertEqual(Money.precision("KWD"), 3)
  }

  @MainActor func testRepeatedSyncKeepsIndependentIdenticalPurchases() async throws {
    let a = try store()
    let b = try store()
    try purchase(a)
    try purchase(b)
    let first = try XCTUnwrap(a.prepareSync(remote: b.local?.snapshot))
    let second = try XCTUnwrap(b.prepareSync(remote: first))
    _ = try a.prepareSync(remote: second)
    XCTAssertEqual(a.local?.snapshot.ledger.entries.count, 2)
    XCTAssertEqual(a.local?.snapshot, b.local?.snapshot)
    XCTAssertEqual(Totals(first.ledger, period: Period(.all)).expense, 500)
  }

  @MainActor func testRestoreRetiresOldDevicesIncludingDelayedEdits() async throws {
    let a = try store()
    let b = try store()
    try purchase(a)
    _ = try b.prepareSync(remote: a.local?.snapshot)
    let old = try XCTUnwrap(b.local?.snapshot)
    let euro = try Ledger(currency: "EUR")
    try a.restore(Backup(euro))
    let restored = try XCTUnwrap(a.prepareSync(remote: old))
    try a.acknowledgeSync(restored)
    try purchase(b)
    _ = try b.prepareSync(remote: restored)
    _ = try a.prepareSync(remote: b.local?.snapshot)
    XCTAssertEqual(b.local?.snapshot.ledger.currency, "EUR")
    XCTAssertEqual(b.local?.snapshot.ledger.entries.count, 0)
    XCTAssertEqual(a.local?.snapshot, b.local?.snapshot)
  }

  @MainActor func testLostAcknowledgementCannotUndoSubsequentRestore() async throws {
    let a = try store()
    let b = try store()
    try a.restore(Backup(Ledger(currency: "EUR")))
    let first = try XCTUnwrap(a.prepareSync(remote: b.local?.snapshot))
    _ = try b.prepareSync(remote: first)
    try b.restore(Backup(Ledger(currency: "JPY")))
    let second = try XCTUnwrap(b.prepareSync(remote: first))
    _ = try a.prepareSync(remote: second)
    XCTAssertEqual(a.local?.snapshot.ledger.currency, "JPY")
    try a.local?.snapshot.validate()
  }

  @MainActor func testLaterEditWinsInEitherDeliveryOrderAndDeletionPersists() async throws {
    let a = try store()
    let b = try store()
    try purchase(a)
    _ = try b.prepareSync(remote: a.local?.snapshot)
    let state = try XCTUnwrap(a.local?.snapshot)
    let entry = try XCTUnwrap(state.ledger.entries.values.first)
    let category = try XCTUnwrap(state.ledger.categories[entry.categoryID])
    for (store, amount, time) in [(a, "290", 100.0), (b, "300", 400.0)] {
      try store.save(
        id: entry.id, expression: amount, category: category, day: entry.day, note: "Правка",
        generation: try XCTUnwrap(store.local?.snapshot.generation), editing: true,
        now: entry.stamp.time.addingTimeInterval(time))
    }
    let merged = try XCTUnwrap(a.prepareSync(remote: b.local?.snapshot))
    _ = try b.prepareSync(remote: merged)
    XCTAssertEqual(merged.ledger.entries[entry.id]?.amount, 300)
    try b.setDeleted(true, id: entry.id, generation: merged.generation)
    _ = try a.prepareSync(remote: b.local?.snapshot)
    XCTAssertEqual(a.local?.snapshot.ledger.history(in: Period(.all)).count, 0)
    try a.setDeleted(false, id: entry.id, generation: merged.generation)
    XCTAssertEqual(a.local?.snapshot.ledger.history(in: Period(.all)).count, 1)
  }

  @MainActor func testCustomCategoryIsAtomicAndInvalidBackupLeavesHistory() async throws {
    let store = try store()
    let state = try XCTUnwrap(store.local?.snapshot)
    let custom = Category(kind: .expense, name: "Доставка", symbol: "basket.fill", color: "123456")
    XCTAssertThrowsError(
      try store.save(
        id: UUID().uuidString, expression: "1 / 0", category: custom,
        day: Day(), note: "", generation: state.generation, creatingCategory: true))
    XCTAssertEqual(store.local?.snapshot, state)
    try store.save(
      id: UUID().uuidString, expression: "700", category: custom, day: Day(), note: "",
      generation: state.generation, creatingCategory: true)
    let saved = store.local?.snapshot
    XCTAssertThrowsError(try Backup.read(Data("broken".utf8)))
    XCTAssertEqual(store.local?.snapshot, saved)
    XCTAssertEqual(saved?.ledger.categories[custom.id]?.name, "Доставка")
    XCTAssertEqual(saved?.ledger.entries.count, 1)
  }

  @MainActor func testCurrencyCanChangeBeforeFirstEntryAndSyncToAnotherDevice() async throws {
    let first = try store()
    let second = try store()
    let original = try XCTUnwrap(first.local?.snapshot)
    try first.changeCurrency(to: "EUR", generation: original.generation)
    let changed = try XCTUnwrap(first.local?.snapshot)
    XCTAssertEqual(changed.ledger.currency, "EUR")
    XCTAssertTrue(changed.retired.contains(original.generation))
    let uploaded = try XCTUnwrap(first.prepareSync(remote: second.local?.snapshot))
    try first.acknowledgeSync(uploaded)
    _ = try second.prepareSync(remote: uploaded)
    XCTAssertEqual(second.local?.snapshot.ledger.currency, "EUR")
    XCTAssertTrue(second.local?.snapshot.ledger.entries.isEmpty == true)
  }

  @MainActor func testCurrencyIsLockedAfterFirstEntryEvenWhenDeleted() async throws {
    let repository = try store()
    let original = try XCTUnwrap(repository.local?.snapshot)
    let category = try XCTUnwrap(original.ledger.categories["expense.0"])
    let id = UUID().uuidString
    try repository.save(
      id: id, expression: "10", category: category, day: Day(), note: "",
      generation: original.generation)
    XCTAssertThrowsError(
      try repository.changeCurrency(to: "EUR", generation: original.generation)
    ) {
      XCTAssertEqual($0 as? LedgerError, .currencyLocked)
    }
    try repository.setDeleted(true, id: id, generation: original.generation)
    XCTAssertThrowsError(
      try repository.changeCurrency(to: "EUR", generation: original.generation)
    ) {
      XCTAssertEqual($0 as? LedgerError, .currencyLocked)
    }
    XCTAssertEqual(repository.local?.snapshot.ledger.currency, "RUB")
  }

  @MainActor func testOfflineCurrencyChangeDoesNotEraseRemotePurchase() async throws {
    let local = try store()
    let remote = try store()
    try purchase(remote)
    let original = try XCTUnwrap(local.local?.snapshot)
    try local.changeCurrency(to: "EUR", generation: original.generation)
    let changed = local.local
    XCTAssertNil(try local.prepareSync(remote: remote.local?.snapshot))
    XCTAssertEqual(local.local, changed)
    XCTAssertEqual(remote.local?.snapshot.ledger.entries.count, 1)
  }

  @MainActor func testStandaloneCategoriesForExpenseAndIncomeCanReceiveEntries() async throws {
    let repository = try store()
    let generation = try XCTUnwrap(repository.local?.snapshot.generation)
    let expense = Category(kind: .expense, name: "Доставка", symbol: "basket.fill", color: "019563")
    let income = Category(
      kind: .income, name: "Возврат", symbol: "creditcard.fill", color: "019563")
    try repository.saveCategory(expense, generation: generation)
    try repository.saveCategory(income, generation: generation)
    XCTAssertEqual(repository.local?.snapshot.ledger.entries.count, 0)
    XCTAssertEqual(repository.local?.snapshot.ledger.categories[expense.id]?.name, "Доставка")
    XCTAssertEqual(repository.local?.snapshot.ledger.categories[income.id]?.name, "Возврат")
    try repository.save(
      id: UUID().uuidString, expression: "120", category: expense, day: Day(), note: "",
      generation: generation)
    try repository.save(
      id: UUID().uuidString, expression: "80", category: income, day: Day(), note: "",
      generation: generation)
    let ledger = try XCTUnwrap(repository.local?.snapshot.ledger)
    XCTAssertEqual(Totals(ledger, period: Period(.all)).expense, 120)
    XCTAssertEqual(Totals(ledger, period: Period(.all)).income, 80)
  }

  func testInclusivePeriodsAndFutureDates() {
    let month = Period(.month, anchor: Day(2026, 12, 9))
    XCTAssertTrue(month.contains(Day(2026, 12, 1)))
    XCTAssertTrue(month.contains(Day(2026, 12, 31)))
    XCTAssertTrue(month.contains(Day(2026, 12, 15)))
    XCTAssertFalse(month.contains(Day(2026, 11, 30)))
    XCTAssertFalse(Period(.day, anchor: Day(2026, 12, 9)).contains(Day(2026, 12, 15)))
  }

  @MainActor func testFutureNavigationStopsAtLastRecordedMonth() async throws {
    let repository = try store()
    let state = try XCTUnwrap(repository.local?.snapshot)
    let today = Day(2026, 12, 11)
    let march = Day(2027, 3, 5)
    var month = Period(.month, anchor: today)
    XCTAssertFalse(month.canAdvance(through: state.ledger.latestNavigableDay(today: today)))
    let category = try XCTUnwrap(state.ledger.categories["income.0"])
    let id = UUID().uuidString
    try repository.save(
      id: id, expression: "100", category: category, day: march, note: "",
      generation: state.generation)
    let latest = try XCTUnwrap(repository.local?.snapshot).ledger.latestNavigableDay(today: today)
    XCTAssertEqual(latest, march)
    for expected in [1, 2, 3] {
      XCTAssertTrue(month.canAdvance(through: latest))
      month = month.shifted(1)
      XCTAssertEqual(month.anchor.month, expected)
    }
    XCTAssertFalse(month.canAdvance(through: latest))
    XCTAssertTrue(Period(.year, anchor: today).canAdvance(through: latest))
    XCTAssertFalse(Period(.year, anchor: Day(2027, 1, 1)).canAdvance(through: latest))
    try repository.setDeleted(true, id: id, generation: state.generation)
    let afterDeletion = try XCTUnwrap(repository.local?.snapshot).ledger.latestNavigableDay(
      today: today)
    XCTAssertEqual(afterDeletion, today)
    XCTAssertEqual(month.clamped(through: afterDeletion).anchor, today)
  }

  @MainActor func testRingSlicesKeepLargestCategoriesAndFullTotal() async throws {
    let repository = try store()
    let state = try XCTUnwrap(repository.local?.snapshot)
    let empty = Totals(state.ledger, period: Period(.all))
    XCTAssertTrue(empty.ringSlices(.expense).isEmpty)
    for index in 0..<7 {
      let category = try XCTUnwrap(state.ledger.categories["expense.\(index)"])
      try repository.save(
        id: UUID().uuidString, expression: String((index + 1) * 10),
        category: category, day: Day(), note: "", generation: state.generation)
    }
    let ledger = try XCTUnwrap(repository.local?.snapshot.ledger)
    let totals = Totals(ledger, period: Period(.all))
    let slices = totals.ringSlices(.expense)
    XCTAssertEqual(slices.count, 6)
    XCTAssertEqual(slices.first?.categoryID, "expense.6")
    XCTAssertEqual(slices.last?.name, "Остальное")
    XCTAssertNil(slices.last?.categoryID)
    XCTAssertEqual(slices.last?.amount, 30)
    XCTAssertEqual(slices.reduce(0) { $0 + $1.amount }, totals.expense)
    XCTAssertTrue(totals.ringSlices(.income).isEmpty)
  }

  @MainActor func testFrequencyUsesThirtyDaysAndEditUpdatesBothPeriods() async throws {
    let store = try store()
    let state = try XCTUnwrap(store.local?.snapshot)
    let food = try XCTUnwrap(state.ledger.categories["expense.0"])
    let taxi = try XCTUnwrap(state.ledger.categories["expense.7"])
    let today = Day(2026, 12, 9)
    for (category, count, day) in [
      (food, 4, today), (taxi, 2, today), (taxi, 10, Day(2026, 10, 1)),
    ] {
      for _ in 0..<count {
        try store.save(
          id: UUID().uuidString, expression: "250", category: category, day: day,
          note: "", generation: state.generation)
      }
    }
    let ledger = try XCTUnwrap(store.local?.snapshot.ledger)
    XCTAssertEqual(ledger.ranked(.expense, today: today).first?.id, food.id)
    let entry = try XCTUnwrap(ledger.history(in: Period(.day, anchor: today)).first)
    try store.save(
      id: entry.id, expression: "290", category: ledger.categories[entry.categoryID]!,
      day: Day(2026, 11, 30), note: "Заметка", generation: state.generation, editing: true)
    let changed = try XCTUnwrap(store.local?.snapshot.ledger)
    XCTAssertEqual(Totals(changed, period: Period(.month, anchor: today)).expense, 1250)
    XCTAssertEqual(Totals(changed, period: Period(.month, anchor: Day(2026, 11, 1))).expense, 290)
    XCTAssertEqual(changed.entries[entry.id]?.note, "Заметка")
  }

  @MainActor func testCurrencyConflictPreservesBothHistoriesAndEuroBackupRoundTrips() async throws {
    let rub = try store()
    let euro = try store()
    try euro.restore(Backup(Ledger(currency: "EUR")))
    let euroState = try XCTUnwrap(euro.local?.snapshot)
    try euro.acknowledgeSync(euroState)
    try euro.save(
      id: UUID().uuidString, expression: "12,50",
      category: euroState.ledger.categories["expense.1"]!, day: Day(), note: "",
      generation: euroState.generation)
    let before = rub.local
    XCTAssertNil(try rub.prepareSync(remote: euro.local?.snapshot))
    XCTAssertEqual(rub.local, before)
    let backup = try Backup.read(Backup(euro.local!.snapshot.ledger).data())
    try rub.restore(backup)
    XCTAssertEqual(rub.local?.snapshot.ledger.currency, "EUR")
    XCTAssertEqual(rub.local?.snapshot.ledger.entries.values.first?.amount, Decimal(string: "12.5"))
  }

  @MainActor private func store() throws -> LedgerRepository {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
    let repository = try LedgerRepository(file: directory.appendingPathComponent("history.json"))
    try repository.create(currency: "RUB")
    return repository
  }
  @MainActor private func purchase(_ store: LedgerRepository) throws {
    let state = try XCTUnwrap(store.local?.snapshot)
    try store.save(
      id: UUID().uuidString, expression: "250",
      category: try XCTUnwrap(state.ledger.categories["expense.1"]), day: Day(), note: "",
      generation: state.generation)
  }
}
