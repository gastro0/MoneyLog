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
    let search = app.textFields["currency.search"]
    XCTAssertTrue(search.waitForExistence(timeout: 3))
    search.tap()
    search.typeText("RUB")
    app.buttons["currency.RUB"].tap()
    app.buttons["entry.add.expense"].tap()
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

  func testCurrencyChangeDisappearsAfterFirstTransaction() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history"]
    app.launch()
    app.buttons["currency.RUB"].tap()
    app.tabBars.buttons["Настройки"].tap()
    XCTAssertTrue(app.buttons["currency.change"].waitForExistence(timeout: 3))
    app.buttons["currency.change"].tap()
    let search = app.textFields["currency.search"]
    search.tap()
    search.typeText("EUR")
    app.buttons["currency.EUR"].tap()
    XCTAssertTrue(app.staticTexts["EUR"].firstMatch.waitForExistence(timeout: 3))
    app.tabBars.buttons["Обзор"].tap()
    app.buttons["entry.add.income"].tap()
    let amount = app.textFields["amount"]
    amount.tap()
    amount.typeText("100")
    app.buttons["category.income.0"].tap()
    app.tabBars.buttons["Настройки"].tap()
    XCTAssertFalse(app.buttons["currency.change"].exists)
  }

  func testAddingCategoriesFromEntryAndSettings() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history"]
    app.launch()
    app.buttons["currency.RUB"].tap()
    app.buttons["entry.add.expense"].tap()
    app.buttons["category.add"].tap()
    let name = app.textFields["category.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 3))
    name.tap()
    name.typeText("Доставка")
    app.buttons["category.save"].tap()
    XCTAssertTrue(app.staticTexts["Доставка"].firstMatch.waitForExistence(timeout: 3))
    app.buttons["Отмена"].tap()
    app.tabBars.buttons["Настройки"].tap()
    app.buttons["category.add.income"].tap()
    let incomeName = app.textFields["category.name"]
    XCTAssertTrue(incomeName.waitForExistence(timeout: 3))
    incomeName.tap()
    incomeName.typeText("Возврат")
    app.buttons["category.save"].tap()
    XCTAssertTrue(app.staticTexts["Возврат"].firstMatch.waitForExistence(timeout: 3))
    app.tabBars.buttons["Обзор"].tap()
    app.buttons["entry.add.income"].tap()
    XCTAssertTrue(app.staticTexts["Возврат"].firstMatch.waitForExistence(timeout: 3))
  }

  func testCreatingCategoryAndExpenseTogether() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history"]
    app.launch()
    app.buttons["currency.RUB"].tap()
    app.buttons["entry.add.expense"].tap()
    let amount = app.textFields["amount"]
    amount.tap()
    amount.typeText("75")
    app.buttons["category.add"].tap()
    let name = app.textFields["category.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 3))
    name.tap()
    name.typeText("Книги")
    app.buttons["category.record"].tap()
    XCTAssertTrue(app.buttons["total.expense"].waitForExistence(timeout: 3))
    XCTAssertTrue(app.buttons["total.expense"].label.contains("75"))
  }

  func testAddingIncomeCategoryFromEntryAndExpenseCategoryFromSettings() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history"]
    app.launch()
    app.buttons["currency.RUB"].tap()
    app.buttons["entry.add.income"].tap()
    app.buttons["category.add"].tap()
    let incomeName = app.textFields["category.name"]
    XCTAssertTrue(incomeName.waitForExistence(timeout: 3))
    incomeName.tap()
    incomeName.typeText("Подарки")
    app.buttons["category.save"].tap()
    XCTAssertTrue(app.staticTexts["Подарки"].firstMatch.waitForExistence(timeout: 3))
    app.buttons["Отмена"].tap()
    app.tabBars.buttons["Настройки"].tap()
    app.buttons["category.add.expense"].tap()
    let expenseName = app.textFields["category.name"]
    XCTAssertTrue(expenseName.waitForExistence(timeout: 3))
    expenseName.tap()
    expenseName.typeText("Транспорт")
    app.buttons["category.save"].tap()
    XCTAssertTrue(app.staticTexts["Транспорт"].firstMatch.waitForExistence(timeout: 3))
    app.tabBars.buttons["Обзор"].tap()
    app.buttons["entry.add.expense"].tap()
    XCTAssertTrue(app.staticTexts["Транспорт"].firstMatch.waitForExistence(timeout: 3))
  }

  func testOverviewRingSwitchesBetweenExpenseAndIncome() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history"]
    app.launch()
    app.buttons["currency.RUB"].tap()
    XCTAssertTrue(app.staticTexts["Расходы по категориям"].waitForExistence(timeout: 3))
    app.buttons["total.income"].tap()
    XCTAssertTrue(app.staticTexts["Доходы по категориям"].exists)
    app.buttons["Показать полосы"].tap()
    XCTAssertTrue(app.buttons["Показать кольцо"].exists)
    app.buttons["Показать кольцо"].tap()
    XCTAssertTrue(app.staticTexts["Доходы по категориям"].exists)
  }
}
