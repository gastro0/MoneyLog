import XCTest

final class EntryFlowTests: XCTestCase {
  func testHistoryRetainsPeriodAndVisiblePositionAcrossTabs() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    app.buttons["Предыдущий период"].tap()
    let history = app.scrollViews.firstMatch
    history.swipeUp()
    history.swipeUp()
    let notes = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Покупка '"))
    let visible = notes.allElementsBoundByIndex.filter { $0.isHittable }
    XCTAssertFalse(visible.isEmpty)
    guard let anchor = visible.first else { return }
    let label = anchor.label
    let position = anchor.frame.minY
    app.tabBars.buttons["Обзор"].tap()
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ru_RU")
    formatter.dateFormat = "LLLL yyyy"
    app.buttons[formatter.string(from: Date()).capitalized].tap()
    app.buttons["Год"].tap()
    app.tabBars.buttons["История"].tap()
    let returned = app.staticTexts[label]
    XCTAssertTrue(returned.waitForExistence(timeout: 3))
    XCTAssertTrue(returned.isHittable)
    XCTAssertEqual(returned.frame.minY, position, accuracy: 3)
    let previous = Calendar.current.date(byAdding: .month, value: -1, to: Date())!
    XCTAssertTrue(app.buttons[formatter.string(from: previous).capitalized].exists)
  }

  func testExpenseChangesVisibleTotals() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history"]
    app.launch()
    let search = app.searchFields.firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 3))
    search.tap()
    search.typeText("RUB")
    app.buttons["currency.RUB"].tap()
    app.buttons["Расход"].tap()
    let amount = app.textFields["amount"]
    XCTAssertTrue(amount.waitForExistence(timeout: 3))
    amount.tap()
    amount.typeText("1800")
    app.buttons["÷"].tap()
    amount.typeText("3")
    app.buttons["category.expense.1"].tap()
    XCTAssertTrue(app.buttons["Изменить последнюю запись"].waitForExistence(timeout: 3))
    app.tabBars.buttons["История"].tap()
    XCTAssertTrue(app.staticTexts["Кафе и рестораны"].firstMatch.waitForExistence(timeout: 3))
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label CONTAINS '600'")).firstMatch.exists)
    app.terminate()
    app.launchArguments = ["--ui-testing"]
    app.launch()
    XCTAssertTrue(app.buttons["total.expense"].waitForExistence(timeout: 3))
    XCTAssertTrue(app.buttons["total.expense"].label.contains("600"))
  }
}
