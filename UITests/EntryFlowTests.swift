import XCTest

final class EntryFlowTests: XCTestCase {
  func testDebugLaunchDoesNotRequireCloudKitEntitlement() {
    let app = XCUIApplication()
    app.launchArguments = ["--launch-smoke-test", "--reset-history"]
    app.launch()
    XCTAssertTrue(app.staticTexts["Выберите валюту"].waitForExistence(timeout: 5))
    app.buttons["currency.RUB"].tap()
    app.tabBars.buttons["Настройки"].tap()
    XCTAssertTrue(
      app.staticTexts["Данные на iPhone. Для iCloud нужна сборка с CloudKit."]
        .waitForExistence(timeout: 5))
  }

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
    let ring = app.buttons["dashboard.ring.toggle"]
    XCTAssertTrue(ring.waitForExistence(timeout: 3))
    XCTAssertTrue((ring.value as? String)?.contains("600") == true)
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
    let ring = app.buttons["dashboard.ring.toggle"]
    XCTAssertTrue(ring.waitForExistence(timeout: 3))
    XCTAssertTrue((ring.value as? String)?.contains("75") == true)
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
    let tabBar = app.tabBars.firstMatch
    XCTAssertTrue(tabBar.exists)
    XCTAssertLessThanOrEqual(app.buttons["entry.add.expense"].frame.maxY, tabBar.frame.minY + 2)
    XCTAssertEqual(app.buttons["entry.add.expense"].staticTexts.count, 0)
    XCTAssertEqual(app.buttons["entry.add.income"].staticTexts.count, 0)
    XCTAssertFalse(app.buttons["Следующий период"].isEnabled)
    app.buttons["dashboard.ring.toggle"].tap()
    XCTAssertTrue(app.staticTexts["Доходы по категориям"].exists)
    app.buttons["Показать полосы"].tap()
    XCTAssertTrue(app.buttons["Показать кольцо"].exists)
    app.buttons["dashboard.bars.toggle"].tap()
    XCTAssertTrue(app.staticTexts["Расходы по категориям"].exists)
    app.buttons["Показать кольцо"].tap()
    XCTAssertTrue(app.staticTexts["Расходы по категориям"].exists)
  }

  func testSwipesMoveBetweenTabsAndKeepHistoryPeriod() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    app.launch()
    swipe(app, from: 0.78, to: 0.18)
    XCTAssertTrue(app.navigationBars["История"].waitForExistence(timeout: 3))
    app.buttons["Предыдущий период"].tap()
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ru_RU")
    formatter.dateFormat = "LLLL yyyy"
    let previous = Calendar.current.date(byAdding: .month, value: -1, to: Date())!
    let periodTitle = formatter.string(from: previous).capitalized
    swipe(app, from: 0.78, to: 0.18)
    XCTAssertTrue(app.navigationBars["Настройки"].waitForExistence(timeout: 3))
    swipe(app, from: 0.22, to: 0.82)
    XCTAssertTrue(app.navigationBars["История"].waitForExistence(timeout: 3))
    XCTAssertTrue(app.buttons[periodTitle].exists)
    swipe(app, from: 0.22, to: 0.82)
    XCTAssertTrue(app.navigationBars["MoneyLog"].waitForExistence(timeout: 3))
  }

  func testShortTabSwipeReturnsToCurrentPage() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    app.launch()
    app.tabBars.buttons["Настройки"].tap()
    XCTAssertTrue(app.navigationBars["Настройки"].waitForExistence(timeout: 3))

    swipe(app, from: 0.4, to: 0.57)

    XCTAssertTrue(app.navigationBars["Настройки"].isHittable)
    XCTAssertTrue(app.tabBars.buttons["Настройки"].isSelected)
    swipe(app, from: 0.22, to: 0.82)
    XCTAssertTrue(app.navigationBars["История"].waitForExistence(timeout: 3))
  }

  func testHistoryDeleteRevealRequiresRightEdgeSwipe() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    app.buttons["Предыдущий период"].tap()
    swipe(app, from: 0.96, to: 0.45)
    XCTAssertTrue(app.buttons["Удалить"].firstMatch.waitForExistence(timeout: 3))
    XCTAssertTrue(app.navigationBars["История"].exists)
  }

  func testChartSwipeChangesMonthWithoutTogglingKindOrOpeningCategory() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    app.launch()
    let ring = app.buttons["dashboard.ring.toggle"]
    XCTAssertTrue(ring.waitForExistence(timeout: 3))
    ring.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
      .press(
        forDuration: 0.05,
        thenDragTo: ring.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)))
    XCTAssertTrue(app.staticTexts["Расходы по категориям"].exists)
    XCTAssertTrue(app.navigationBars["MoneyLog"].exists)
    let previous = Calendar.current.date(byAdding: .month, value: -1, to: Date())!
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ru_RU")
    formatter.dateFormat = "LLLL yyyy"
    XCTAssertTrue(app.buttons[formatter.string(from: previous).capitalized].exists)
    let category = app.buttons["dashboard.category.expense.1"]
    XCTAssertTrue(category.waitForExistence(timeout: 3))
    category.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
      .press(
        forDuration: 0.05,
        thenDragTo: category.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)))
    XCTAssertTrue(app.navigationBars["История"].waitForExistence(timeout: 3))
    XCTAssertTrue(app.buttons["Все категории"].exists)
  }

  func testChartHoldDoesNotDelayVerticalScroll() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-chart-scroll"]
    app.launch()
    let ring = app.buttons["dashboard.ring.toggle"]
    XCTAssertTrue(ring.waitForExistence(timeout: 3))
    let heading = app.staticTexts["Расходы по категориям"]
    let initialY = heading.frame.minY
    let total = ring.value as? String

    let slice = ring.coordinate(withNormalizedOffset: CGVector(dx: 1.15, dy: 0.5))
    slice.tap()
    XCTAssertEqual(ring.value as? String, total)
    slice.press(forDuration: 0.6)
    XCTAssertEqual(ring.value as? String, total)
    app.scrollViews.firstMatch.swipeUp()

    XCTAssertLessThan(heading.frame.minY, initialY - 40)
  }

  func testHistorySwipeDoesNotOpenEntryButTapDoes() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    app.buttons["Предыдущий период"].tap()
    let row = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'history.entry.'")
    ).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 3))

    row.swipeUp()
    XCTAssertFalse(app.textFields["amount"].exists)
    guard
      let visibleRow = app.buttons.matching(
        NSPredicate(format: "identifier BEGINSWITH 'history.entry.'")
      ).allElementsBoundByIndex.first(where: \.isHittable)
    else {
      XCTFail("После прокрутки нет видимой операции")
      return
    }
    visibleRow.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
      .press(
        forDuration: 0.05,
        thenDragTo: visibleRow.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)))
    XCTAssertTrue(app.navigationBars["Настройки"].waitForExistence(timeout: 3))
    XCTAssertFalse(app.textFields["amount"].exists)

    app.tabBars.buttons["История"].tap()
    guard
      let tappableRow = app.buttons.matching(
        NSPredicate(format: "identifier BEGINSWITH 'history.entry.'")
      ).allElementsBoundByIndex.first(where: \.isHittable)
    else {
      XCTFail("После возврата нет видимой операции")
      return
    }
    tappableRow.tap()
    XCTAssertTrue(app.textFields["amount"].waitForExistence(timeout: 3))
  }

  private func swipe(_ app: XCUIApplication, from start: CGFloat, to end: CGFloat) {
    let source = app.coordinate(withNormalizedOffset: CGVector(dx: start, dy: 0.55))
    let target = app.coordinate(withNormalizedOffset: CGVector(dx: end, dy: 0.55))
    source.press(forDuration: 0.05, thenDragTo: target)
  }
}
