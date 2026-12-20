import XCTest

final class EntryFlowTests: XCTestCase {
  func testDebugLaunchDoesNotRequireCloudKitEntitlement() {
    let app = XCUIApplication()
    app.launchArguments = ["--launch-smoke-test", "--reset-history"]
    app.launch()
    finishSetup(app)
    app.tabBars.buttons["Настройки"].tap()
    XCTAssertTrue(
      app.staticTexts["Данные на iPhone. Для iCloud нужна сборка с CloudKit."]
        .waitForExistence(timeout: 5))
  }

  func testFirstRunShowsDocumentsAndKeepsPreferencesAfterRelaunch() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history"]
    app.launch()

    let currency = app.buttons["setup.currency"]
    XCTAssertTrue(currency.waitForExistence(timeout: 5))
    let start = app.buttons["setup.start"]
    XCTAssertFalse(start.isEnabled)
    XCTAssertTrue(
      app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Русский'")).firstMatch.exists)
    assertLegalDocument(app, id: "terms", title: "Условия использования")
    assertLegalDocument(app, id: "privacy", title: "Политика конфиденциальности")

    let theme = app.buttons["setup.theme"]
    theme.tap()
    app.buttons["Тёмная"].tap()
    XCTAssertEqual(theme.value as? String, "Тёмная")
    finishSetup(app, currency: "EUR")
    XCTAssertTrue(app.tabBars.buttons["Обзор"].waitForExistence(timeout: 5))
    app.terminate()
    app.launchArguments = ["--ui-testing"]
    app.launch()

    let settings = app.tabBars.buttons["Настройки"]
    XCTAssertTrue(settings.waitForExistence(timeout: 5))
    XCTAssertFalse(currency.exists)
    settings.tap()
    XCTAssertTrue(app.staticTexts["EUR"].firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Тёмная"].firstMatch.exists)
    assertLegalDocument(app, id: "privacy", title: "Политика конфиденциальности")
  }

  func testExistingHistoryOpensWithoutFirstRun() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history-days"]
    app.launch()

    XCTAssertTrue(app.tabBars.buttons["История"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["setup.start"].exists)
  }

  private func finishSetup(
    _ app: XCUIApplication, currency: String = "RUB", useSearch: Bool = false
  ) {
    let chooseCurrency = app.buttons["setup.currency"]
    XCTAssertTrue(chooseCurrency.waitForExistence(timeout: 5))
    chooseCurrency.tap()
    if useSearch {
      let search = app.textFields["currency.search"]
      XCTAssertTrue(search.waitForExistence(timeout: 5))
      search.tap()
      search.typeText(currency)
    }
    let option = app.buttons["currency.\(currency)"]
    XCTAssertTrue(option.waitForExistence(timeout: 5))
    option.tap()
    let start = app.buttons["setup.start"]
    XCTAssertTrue(start.waitForExistence(timeout: 5))
    XCTAssertTrue(start.isEnabled)
    start.tap()
  }

  private func assertLegalDocument(_ app: XCUIApplication, id: String, title: String) {
    let link = app.buttons["legal.\(id)"]
    XCTAssertTrue(link.waitForExistence(timeout: 5))
    if !link.isHittable { app.swipeUp() }
    link.tap()
    XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
    let draft = app.staticTexts.containing(
      NSPredicate(format: "label CONTAINS 'Проект для тестирования'"))
    XCTAssertTrue(draft.firstMatch.exists)
    app.buttons["legal.close"].tap()
  }

  func testHistoryRetainsPeriodAndVisiblePositionAcrossTabs() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    selectMonth(app)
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
    finishSetup(app, useSearch: true)
    app.buttons["entry.add.expense"].tap()
    XCTAssertTrue(app.buttons["entry.chooseCategory"].waitForExistence(timeout: 3))
    XCTAssertFalse(app.buttons["entry.chooseCategory"].isEnabled)
    tapKeys(app, ["1", "8", "0", "0", "÷", "3", "0"])
    let amount = app.staticTexts["calculator.amount"]
    XCTAssertEqual(amount.label.filter(\.isNumber), "60")
    tapKeys(app, ["⌫"])
    XCTAssertEqual(app.staticTexts["calculator.expression"].label, "1800 ÷ 3")
    XCTAssertEqual(amount.label.filter(\.isNumber), "600")
    app.buttons["entry.chooseCategory"].tap()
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
    finishSetup(app)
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
    tapKeys(app, ["1", "0", "0"])
    app.buttons["entry.chooseCategory"].tap()
    app.buttons["category.income.0"].tap()
    app.tabBars.buttons["Настройки"].tap()
    XCTAssertFalse(app.buttons["currency.change"].exists)
  }

  func testAddingCategoriesFromEntryAndSettings() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history"]
    app.launch()
    finishSetup(app)
    app.buttons["entry.add.expense"].tap()
    tapKeys(app, ["5", "0"])
    app.buttons["entry.chooseCategory"].tap()
    app.buttons["category.add"].tap()
    let name = app.textFields["category.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 3))
    XCTAssertFalse(app.staticTexts["Цвет"].exists)
    name.tap()
    name.typeText("Доставка")
    app.buttons["category.record"].tap()
    XCTAssertTrue(app.buttons["Изменить последнюю запись"].waitForExistence(timeout: 3))
    app.tabBars.buttons["Настройки"].tap()
    app.buttons["category.add.income"].tap()
    let incomeName = app.textFields["category.name"]
    XCTAssertTrue(incomeName.waitForExistence(timeout: 3))
    XCTAssertFalse(app.staticTexts["Цвет"].exists)
    incomeName.tap()
    incomeName.typeText("Возврат")
    app.buttons["category.save"].tap()
    XCTAssertTrue(app.staticTexts["Возврат"].firstMatch.waitForExistence(timeout: 3))
    app.tabBars.buttons["Обзор"].tap()
    app.buttons["entry.add.income"].tap()
    tapKeys(app, ["1", "0"])
    app.buttons["entry.chooseCategory"].tap()
    XCTAssertTrue(app.staticTexts["Возврат"].firstMatch.waitForExistence(timeout: 3))
  }

  func testEditingCategoryKeepsNameAndSavesIconFromExpandedCatalog() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history-days"]
    app.launch()
    app.tabBars.buttons["Настройки"].tap()
    let category = app.buttons["settings.category.expense.0"]
    for _ in 0..<5 where !category.isHittable { app.swipeUp() }
    XCTAssertTrue(category.isHittable)
    category.tap()

    let icon = app.descendants(matching: .any)["category.icon"].firstMatch
    XCTAssertTrue(icon.waitForExistence(timeout: 3))
    icon.tap()
    let banknote = app.buttons["category.icon.banknote.fill"]
    for _ in 0..<5 where !banknote.isHittable { app.swipeUp() }
    XCTAssertTrue(banknote.isHittable)
    banknote.tap()

    let name = app.textFields["category.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 3))
    XCTAssertEqual(name.value as? String, "Продукты")
    XCTAssertEqual(icon.value as? String, "Наличные")
    app.buttons["category.save"].tap()
    XCTAssertTrue(category.waitForExistence(timeout: 3))
    category.tap()
    XCTAssertTrue(icon.waitForExistence(timeout: 3))
    XCTAssertEqual(icon.value as? String, "Наличные")
  }

  func testCreatingCategoryAndExpenseTogether() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history"]
    app.launch()
    finishSetup(app)
    app.buttons["entry.add.expense"].tap()
    tapKeys(app, ["7", "5"])
    app.buttons["entry.chooseCategory"].tap()
    app.buttons["category.add"].tap()
    let name = app.textFields["category.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 3))
    XCTAssertFalse(app.staticTexts["Цвет"].exists)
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
    finishSetup(app)
    app.buttons["entry.add.income"].tap()
    tapKeys(app, ["3", "0"])
    app.buttons["entry.chooseCategory"].tap()
    app.buttons["category.add"].tap()
    let incomeName = app.textFields["category.name"]
    XCTAssertTrue(incomeName.waitForExistence(timeout: 3))
    XCTAssertFalse(app.staticTexts["Цвет"].exists)
    incomeName.tap()
    incomeName.typeText("Подарки")
    app.buttons["category.record"].tap()
    XCTAssertTrue(app.buttons["Изменить последнюю запись"].waitForExistence(timeout: 3))
    app.tabBars.buttons["Настройки"].tap()
    app.buttons["category.add.expense"].tap()
    let expenseName = app.textFields["category.name"]
    XCTAssertTrue(expenseName.waitForExistence(timeout: 3))
    XCTAssertFalse(app.staticTexts["Цвет"].exists)
    expenseName.tap()
    expenseName.typeText("Транспорт")
    app.buttons["category.save"].tap()
    XCTAssertTrue(app.staticTexts["Транспорт"].firstMatch.waitForExistence(timeout: 3))
    app.tabBars.buttons["Обзор"].tap()
    app.buttons["entry.add.expense"].tap()
    tapKeys(app, ["1", "0"])
    app.buttons["entry.chooseCategory"].tap()
    XCTAssertTrue(app.staticTexts["Транспорт"].firstMatch.waitForExistence(timeout: 3))
  }

  func testOverviewRingSwitchesBetweenExpenseAndIncome() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history"]
    app.launch()
    finishSetup(app)
    XCTAssertTrue(app.staticTexts["Расходы по категориям"].waitForExistence(timeout: 3))
    let tabBar = app.tabBars.firstMatch
    XCTAssertTrue(tabBar.exists)
    XCTAssertLessThanOrEqual(app.buttons["entry.add.expense"].frame.maxY, tabBar.frame.minY + 2)
    XCTAssertEqual(app.buttons["entry.add.expense"].staticTexts.count, 0)
    XCTAssertEqual(app.buttons["entry.add.income"].staticTexts.count, 0)
    XCTAssertFalse(app.buttons["Следующий период"].isEnabled)
    XCTAssertFalse(app.buttons["Показать полосы"].exists)
    let ring = app.buttons["dashboard.ring.toggle"]
    ring.tap()
    XCTAssertTrue(app.staticTexts["Доходы по категориям"].exists)
    XCTAssertFalse(app.buttons["Показать кольцо"].exists)
    ring.tap()
    XCTAssertTrue(app.staticTexts["Расходы по категориям"].exists)
  }

  func testOverviewActionButtonsAlignWithCategoryCardAndClearTheTabBar() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-chart-scroll"]
    app.launch()

    let card = app.buttons["dashboard.category.expense.0"]
    XCTAssertTrue(card.waitForExistence(timeout: 3))
    let expense = app.buttons["entry.add.expense"]
    let income = app.buttons["entry.add.income"]
    let tabBar = app.tabBars.firstMatch
    XCTAssertTrue(expense.isHittable)
    XCTAssertTrue(income.isHittable)
    XCTAssertTrue(tabBar.exists)

    XCTAssertEqual(expense.frame.height, card.frame.height, accuracy: 1)
    XCTAssertEqual(income.frame.height, card.frame.height, accuracy: 1)
    XCTAssertEqual(expense.frame.midY, income.frame.midY, accuracy: 1)
    XCTAssertEqual(expense.frame.minX, card.frame.minX, accuracy: 1)
    XCTAssertEqual(income.frame.maxX, card.frame.maxX, accuracy: 1)
    XCTAssertGreaterThanOrEqual(tabBar.frame.minY - expense.frame.maxY, 8)
  }

  func testSwipesMoveBetweenTabsAndKeepHistoryPeriod() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    app.launch()
    swipe(app, from: 0.78, to: 0.18)
    XCTAssertTrue(app.navigationBars["История"].waitForExistence(timeout: 3))
    selectMonth(app)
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

  func testTabSwipesWorkAfterVerticalScrollAndShortSwipe() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-chart-scroll"]
    app.launch()
    let ring = app.buttons["dashboard.ring.toggle"]
    XCTAssertTrue(ring.waitForExistence(timeout: 3))
    ring.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      .press(
        forDuration: 0.05,
        thenDragTo: ring.coordinate(
          withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
        ).withOffset(CGVector(dx: 0, dy: -260)))
    let category = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'dashboard.category.'")
    ).allElementsBoundByIndex.first(where: \.isHittable)
    XCTAssertNotNil(category)
    guard let category else { return }
    let start = category.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
    start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -50, dy: 0)))
    XCTAssertTrue(app.tabBars.buttons["Обзор"].isSelected)
    start.press(
      forDuration: 0.05,
      thenDragTo: start.withOffset(
        CGVector(dx: -app.frame.width * 0.6, dy: 0)))
    XCTAssertTrue(app.tabBars.buttons["История"].isSelected)
    XCTAssertFalse(app.buttons["entry.chooseCategory"].exists)
    XCTAssertTrue(app.buttons["Все категории"].exists)
    XCTAssertTrue(app.buttons["Всё время"].exists)
    XCTAssertFalse(app.buttons["history.resetFilters"].exists)
    swipe(app, from: 0.78, to: 0.18)
    XCTAssertTrue(app.tabBars.buttons["Настройки"].isSelected)
    swipe(app, from: 0.22, to: 0.82)
    XCTAssertTrue(app.tabBars.buttons["История"].isSelected)
  }

  func testHistoryDeleteRevealRequiresRightEdgeSwipe() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    selectMonth(app)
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
    swipeChartToPreviousPeriod(app)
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

  func testSelectingWeekUsesCurrentWeekAndSwipesKeepWeeklyPeriod() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-chart-scroll"]
    app.launch()
    let selector = app.buttons["period.select"]
    XCTAssertTrue(selector.waitForExistence(timeout: 3))
    app.buttons["Предыдущий период"].tap()
    selector.tap()
    app.buttons["Неделя"].tap()
    XCTAssertEqual(selector.label, weekTitle(containing: Date()))
    XCTAssertEqual(selector.value as? String, "Неделя")
    let ring = app.buttons["dashboard.ring.toggle"]
    XCTAssertEqual((ring.value as? String)?.filter(\.isNumber), "2500")
    swipeChartToPreviousPeriod(app)
    let previousWeek = Calendar.current.date(byAdding: .day, value: -7, to: Date())!
    XCTAssertEqual(selector.label, weekTitle(containing: previousWeek))
    XCTAssertEqual(selector.value as? String, "Неделя")
    XCTAssertEqual((ring.value as? String)?.filter(\.isNumber), "0")
    selector.tap()
    app.buttons["Неделя"].tap()
    XCTAssertEqual(selector.label, weekTitle(containing: Date()))
    XCTAssertEqual((ring.value as? String)?.filter(\.isNumber), "2500")
    XCTAssertFalse(app.buttons["Следующий период"].isEnabled)
  }

  func testYearAndAllTimeRemainSelectedDuringChartSwipes() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-chart-scroll"]
    app.launch()
    let selector = app.buttons["period.select"]
    XCTAssertTrue(selector.waitForExistence(timeout: 3))
    app.buttons["Предыдущий период"].tap()
    selector.tap()
    app.buttons["Год"].tap()
    let year = Calendar.current.component(.year, from: Date())
    XCTAssertEqual(selector.label, String(year))
    XCTAssertEqual(selector.value as? String, "Год")
    let ring = app.buttons["dashboard.ring.toggle"]
    XCTAssertEqual((ring.value as? String)?.filter(\.isNumber), "2500")
    swipeChartToPreviousPeriod(app)
    XCTAssertEqual(selector.label, String(year - 1))
    XCTAssertEqual(selector.value as? String, "Год")
    XCTAssertEqual((ring.value as? String)?.filter(\.isNumber), "0")
    selector.tap()
    app.buttons["Год"].tap()
    XCTAssertEqual(selector.label, String(year))
    selector.tap()
    app.buttons["Всё время"].tap()
    swipeChartToPreviousPeriod(app)
    XCTAssertEqual(selector.label, "Всё время")
    XCTAssertEqual((ring.value as? String)?.filter(\.isNumber), "2500")
    XCTAssertFalse(app.buttons["Предыдущий период"].exists)
    XCTAssertFalse(app.buttons["Следующий период"].exists)
  }

  func testChartHoldLocksScrollAndReleaseImmediatelyUnlocksIt() {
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
    slice.press(
      forDuration: 0.6,
      thenDragTo: slice.withOffset(CGVector(dx: 0, dy: -120)))
    XCTAssertEqual(heading.frame.minY, initialY, accuracy: 2)
    XCTAssertEqual(ring.value as? String, total)
    // The next drag must scroll immediately; inspection must leave no stale lock.
    slice.press(
      forDuration: 0.05,
      thenDragTo: slice.withOffset(CGVector(dx: 0, dy: -120)))
    XCTAssertLessThan(heading.frame.minY, initialY - 40)
    let scrolledY = heading.frame.minY
    app.scrollViews.firstMatch.swipeDown()
    XCTAssertGreaterThan(heading.frame.minY, scrolledY + 40)
  }

  func testOverviewScrollsFromChartCenterRingHeaderAndPageMargins() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-chart-scroll"]
    for area in ["center", "ring", "header", "category", "left", "right"] {
      app.launch()
      let ring = app.buttons["dashboard.ring.toggle"]
      XCTAssertTrue(ring.waitForExistence(timeout: 3))
      let heading = app.staticTexts["Расходы по категориям"]
      let initialY = heading.frame.minY
      let start: XCUICoordinate
      switch area {
      case "category":
        let category = app.buttons.matching(
          NSPredicate(format: "identifier BEGINSWITH 'dashboard.category.'")
        ).firstMatch
        XCTAssertTrue(category.isHittable)
        start = category.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      case "header": start = heading.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      case "ring": start = ring.coordinate(withNormalizedOffset: CGVector(dx: 1.15, dy: 0.5))
      case "left", "right":
        start = app.coordinate(withNormalizedOffset: .zero).withOffset(
          CGVector(dx: app.frame.width * (area == "left" ? 0.02 : 0.98), dy: ring.frame.midY))
      default: start = ring.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      }
      start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -100)))
      XCTAssertLessThan(heading.frame.minY, initialY - 35, area)
      XCTAssertFalse(app.scrollViews["dashboard.scroll"].scrollBars.firstMatch.exists, area)
      XCTAssertTrue(app.navigationBars["MoneyLog"].isHittable, area)
      XCTAssertFalse(app.buttons["entry.chooseCategory"].exists, area)
      app.terminate()
    }
  }

  func testHistoryScrollsFromRowsDayHeaderAndPageMargins() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    for area in ["row", "header", "left", "right"] {
      app.launch()
      app.tabBars.buttons["История"].tap()
      let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.entry.'"))
      XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 3))
      let visible = rows.allElementsBoundByIndex.filter(\.isHittable)
      XCTAssertGreaterThan(visible.count, 2)
      guard visible.count > 2 else {
        app.terminate()
        continue
      }
      let row = visible[2]
      let initialY = row.frame.minY
      let start: XCUICoordinate
      if area == "header" {
        start = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Итог дня'"))
          .firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      } else if area == "left" || area == "right" {
        start = app.coordinate(withNormalizedOffset: .zero).withOffset(
          CGVector(dx: app.frame.width * (area == "left" ? 0.02 : 0.98), dy: row.frame.midY))
      } else {
        start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
      }
      start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -100)))
      XCTAssertTrue(row.isHittable, area)
      XCTAssertLessThan(row.frame.minY, initialY - 35, area)
      XCTAssertFalse(app.scrollViews["history.scroll"].scrollBars.firstMatch.exists, area)
      XCTAssertTrue(app.navigationBars["История"].isHittable, area)
      XCTAssertFalse(app.buttons["entry.chooseCategory"].exists, area)
      XCTAssertFalse(app.buttons["Удалить"].exists, area)
      app.terminate()
    }
  }

  func testShortCategorySwipeDoesNotApplyFilterButNextTapDoes() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-chart-scroll"]
    app.launch()
    app.scrollViews["dashboard.scroll"].swipeUp()
    let category = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'dashboard.category.'")
    ).allElementsBoundByIndex.first(where: \.isHittable)
    XCTAssertNotNil(category)
    guard let category else { return }
    let start = category.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
    start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -50, dy: 0)))
    XCTAssertTrue(app.tabBars.buttons["Обзор"].isSelected)
    XCTAssertFalse(app.buttons["entry.chooseCategory"].exists)
    category.tap()
    XCTAssertTrue(app.tabBars.buttons["История"].isSelected)
    XCTAssertTrue(app.buttons["history.resetFilters"].exists)
    XCTAssertFalse(app.buttons["Все категории"].exists)
  }

  func testDraggingAcrossHistoryRowsDoesNotOpenEditorButNextTapDoes() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    let query = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.entry.'"))
    XCTAssertTrue(query.firstMatch.waitForExistence(timeout: 3))
    let rows = query.allElementsBoundByIndex.filter(\.isHittable)
    guard rows.count > 2 else {
      XCTFail("Недостаточно видимых записей")
      return
    }
    let start = rows[2].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    let end = rows[0].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.8)
    XCTAssertTrue(app.tabBars.buttons["История"].isSelected)
    XCTAssertFalse(app.buttons["entry.chooseCategory"].exists)
    guard let row = query.allElementsBoundByIndex.first(where: \.isHittable) else {
      XCTFail("После свайпа нет видимой записи")
      return
    }
    row.tap()
    XCTAssertTrue(app.buttons["entry.chooseCategory"].waitForExistence(timeout: 3))
  }

  func testHistorySwipeDoesNotOpenEntryButTapDoes() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    selectMonth(app)
    app.buttons["Предыдущий период"].tap()
    let row = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'history.entry.'")
    ).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 3))

    row.swipeUp()
    XCTAssertFalse(app.buttons["entry.chooseCategory"].exists)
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
    XCTAssertFalse(app.buttons["entry.chooseCategory"].exists)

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
    XCTAssertTrue(app.buttons["entry.chooseCategory"].waitForExistence(timeout: 3))
  }

  func testCalculatorLayoutAndClearKeyResetTheInput() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history-days"]
    app.launch()
    app.buttons["entry.add.income"].tap()

    let actionKeys = ["⌫", "+", "−", "÷", "×"].map { app.buttons["calculator.key.\($0)"] }
    guard let backspace = actionKeys.first, backspace.waitForExistence(timeout: 3) else {
      return XCTFail("Calculator keypad did not appear")
    }
    XCTAssertFalse(app.buttons["calculator.key.="].exists)
    let clear = app.buttons["calculator.key.C"]
    XCTAssertTrue(clear.isHittable)
    XCTAssertEqual(clear.frame.midY, backspace.frame.midY, accuracy: 1)
    XCTAssertEqual(clear.frame.midX, app.buttons["calculator.key.9"].frame.midX, accuracy: 1)
    for key in actionKeys {
      XCTAssertTrue(key.isHittable)
      XCTAssertEqual(key.frame.midX, backspace.frame.midX, accuracy: 1)
    }
    for (above, below) in zip(actionKeys, actionKeys.dropFirst()) {
      XCTAssertLessThanOrEqual(above.frame.maxY, below.frame.minY)
    }

    let amount = app.staticTexts["calculator.amount"]
    let chooseCategory = app.buttons["entry.chooseCategory"]
    tapKeys(app, ["1", "2", "+", "3"])
    XCTAssertEqual(amount.label.filter(\.isNumber), "15")
    XCTAssertTrue(chooseCategory.isEnabled)
    clear.tap()
    XCTAssertEqual(amount.label.filter(\.isNumber), "0")
    XCTAssertFalse(chooseCategory.isEnabled)
    tapKeys(app, ["7"])
    XCTAssertEqual(amount.label.filter(\.isNumber), "7")
    XCTAssertTrue(chooseCategory.isEnabled)
  }

  func testCalculatorKeepsAmountWhenAddingNote() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history"]
    app.launch()
    finishSetup(app)
    app.buttons["entry.add.expense"].tap()
    tapKeys(app, ["1", "2", ",", "5"])
    let note = app.textFields["entry.note"]
    note.tap()
    note.typeText("Обед")
    app.buttons["Готово"].tap()
    XCTAssertTrue(app.staticTexts["calculator.amount"].label.contains("12"))
    app.buttons["entry.chooseCategory"].tap()
    app.buttons["category.expense.1"].tap()
    app.tabBars.buttons["История"].tap()
    XCTAssertTrue(app.staticTexts["Обед"].waitForExistence(timeout: 3))
  }

  private func tapKeys(_ app: XCUIApplication, _ keys: [String]) {
    for key in keys { app.buttons["calculator.key.\(key)"].tap() }
  }

  func testFullHistoryShowsDailyGroupsAndDayFilter() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history-days"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    XCTAssertTrue(app.buttons["Всё время"].waitForExistence(timeout: 3))

    let today = Calendar.current.dateComponents([.year, .month, .day], from: Date())
    let yesterday = Calendar.current.dateComponents(
      [.year, .month, .day], from: Calendar.current.date(byAdding: .day, value: -1, to: Date())!)
    let todayID = "history.day.\(today.year!).\(today.month!).\(today.day!)"
    let yesterdayID = "history.day.\(yesterday.year!).\(yesterday.month!).\(yesterday.day!)"
    XCTAssertTrue(app.descendants(matching: .any)[todayID].exists)
    XCTAssertTrue(app.descendants(matching: .any)[yesterdayID].exists)
    let todayBalance = app.staticTexts[
      "history.balance.\(today.year!).\(today.month!).\(today.day!)"]
    let yesterdayBalance = app.staticTexts[
      "history.balance.\(yesterday.year!).\(yesterday.month!).\(yesterday.day!)"]
    XCTAssertTrue(todayBalance.label.contains("+ 650"))
    XCTAssertTrue(yesterdayBalance.label.contains("− 50"))
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '−'"))
        .firstMatch.exists)
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '+'"))
        .firstMatch.exists)
    app.buttons["Всё время"].tap()
    app.buttons["День"].tap()
    XCTAssertTrue(app.descendants(matching: .any)[todayID].exists)
    XCTAssertFalse(app.descendants(matching: .any)[yesterdayID].exists)
  }

  func testSettingsDeletesUnusedCategoryAfterConfirmationAndCancelKeepsIt() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-chart-scroll"]
    app.launch()
    app.tabBars.buttons["Настройки"].tap()
    let remove = app.buttons["settings.category.delete.expense.12"]
    for _ in 0..<8 where !remove.isHittable { app.swipeUp() }
    XCTAssertTrue(remove.isHittable)
    remove.tap()
    app.buttons["Отмена"].tap()
    XCTAssertTrue(remove.exists)
    remove.tap()
    app.buttons["Удалить категорию"].tap()
    XCTAssertFalse(remove.exists)
    XCTAssertFalse(app.buttons["settings.category.expense.12"].exists)
    app.tabBars.buttons["Обзор"].tap()
    app.buttons["entry.add.expense"].tap()
    tapKeys(app, ["1", "0"])
    app.buttons["entry.chooseCategory"].tap()
    XCTAssertFalse(app.buttons["category.expense.12"].exists)
  }

  func testDeletingUsedCategoryKeepsItsHistoryAndTotal() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-chart-scroll"]
    app.launch()
    let total = app.buttons["dashboard.ring.toggle"].value as? String
    app.tabBars.buttons["Настройки"].tap()
    let remove = app.buttons["settings.category.delete.expense.0"]
    for _ in 0..<5 where !remove.isHittable { app.swipeUp() }
    XCTAssertTrue(remove.isHittable)
    remove.tap()
    app.buttons["Удалить категорию"].tap()
    XCTAssertFalse(remove.exists)
    app.tabBars.buttons["Обзор"].tap()
    XCTAssertEqual(app.buttons["dashboard.ring.toggle"].value as? String, total)
    app.tabBars.buttons["История"].tap()
    XCTAssertTrue(
      app.buttons.matching(
        NSPredicate(
          format: "identifier BEGINSWITH 'history.entry.' AND label CONTAINS 'Продукты'")
      ).firstMatch.exists)
  }

  func testHistoryResetFiltersIsConditionalAndLocatedAtBottomRight() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history-days"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    let reset = app.buttons["history.resetFilters"]
    let scroll = app.scrollViews["history.scroll"]
    XCTAssertTrue(scroll.waitForExistence(timeout: 3))
    let unfilteredBottom = scroll.frame.maxY
    XCTAssertFalse(reset.exists)

    app.buttons["Все категории"].tap()
    app.buttons["Продукты"].tap()
    XCTAssertTrue(reset.waitForExistence(timeout: 3))
    XCTAssertTrue(reset.isHittable)
    XCTAssertGreaterThan(reset.frame.midX, app.frame.midX)
    XCTAssertGreaterThan(reset.frame.minY, app.frame.height * 0.65)
    XCTAssertLessThanOrEqual(reset.frame.maxY, app.tabBars.firstMatch.frame.minY - 16)
    XCTAssertEqual(scroll.frame.maxY, unfilteredBottom, accuracy: 1)
    XCTAssertFalse(app.navigationBars["История"].buttons["Сбросить фильтры"].exists)
    reset.tap()
    XCTAssertFalse(reset.exists)
    XCTAssertTrue(app.buttons["Все категории"].exists)
    XCTAssertTrue(app.buttons["Всё время"].exists)
    XCTAssertEqual(scroll.frame.maxY, unfilteredBottom, accuracy: 1)

    app.buttons["Всё время"].tap()
    app.buttons["День"].tap()
    XCTAssertTrue(reset.waitForExistence(timeout: 3))
    reset.tap()
    XCTAssertFalse(reset.exists)
    XCTAssertTrue(app.buttons["Всё время"].exists)
    app.buttons["Все категории"].tap()
    app.buttons["Зарплата"].tap()
    XCTAssertTrue(reset.waitForExistence(timeout: 3))
  }

  func testHistoryResetClearsFiltersAppliedFromOverview() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-chart-scroll"]
    app.launch()
    let category = app.buttons["dashboard.category.expense.0"]
    XCTAssertTrue(category.waitForExistence(timeout: 3))
    category.tap()
    let reset = app.buttons["history.resetFilters"]
    XCTAssertTrue(reset.waitForExistence(timeout: 3))
    reset.tap()
    XCTAssertFalse(reset.exists)
    XCTAssertTrue(app.buttons["Все категории"].exists)
    XCTAssertTrue(app.buttons["Всё время"].exists)
  }

  func testPartialDeleteSwipeRevealsButtonAndTapCancelsIt() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history-days"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.entry.'"))
      .firstMatch
    XCTAssertTrue(first.waitForExistence(timeout: 3))
    let row = app.buttons[first.identifier]
    revealDelete(on: row)
    XCTAssertTrue(
      app.buttons.matching(
        NSPredicate(
          format: "identifier BEGINSWITH 'history.delete.'")
      ).firstMatch.waitForExistence(timeout: 3))
    XCTAssertTrue(row.exists)
    XCTAssertFalse(app.buttons["Отменить"].exists)
    XCTAssertFalse(app.buttons["entry.chooseCategory"].exists)
    row.tap()
    XCTAssertFalse(
      app.buttons.matching(
        NSPredicate(
          format: "identifier BEGINSWITH 'history.delete.'")
      ).firstMatch.exists)
    XCTAssertTrue(row.exists)
    XCTAssertFalse(app.buttons["entry.chooseCategory"].exists)
  }

  func testFullDeleteSwipeDeletesIncomeAndExpenseAndUndoRestoresThem() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history-days"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    for kind in ["Доход", "Расход"] {
      let first = app.buttons.matching(
        NSPredicate(
          format: "identifier BEGINSWITH 'history.entry.' AND label CONTAINS %@", kind)
      ).firstMatch
      XCTAssertTrue(first.waitForExistence(timeout: 3))
      let row = app.buttons[first.identifier]
      let originalLabel = row.label
      for _ in 0..<2 {
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5))
          .press(
            forDuration: 0.05,
            thenDragTo: row.coordinate(
              withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)))
        let undo = app.buttons["history.undoDelete"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        XCTAssertFalse(row.exists)
        XCTAssertTrue(app.tabBars.buttons["История"].isSelected)
        XCTAssertFalse(app.buttons["entry.chooseCategory"].exists)
        undo.tap()
        assertRestoredHistoryRow(app, row: row, label: originalLabel)
      }
      row.tap()
      XCTAssertTrue(app.buttons["entry.chooseCategory"].waitForExistence(timeout: 3))
      app.buttons["Отмена"].tap()
    }
  }

  func testUndoReturnsMiddleRecordToSamePositionWithinDay() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history-days"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    let query = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.entry.'"))
    XCTAssertTrue(query.firstMatch.waitForExistence(timeout: 3))
    let originalOrder = query.allElementsBoundByIndex.map(\.identifier)
    XCTAssertGreaterThanOrEqual(originalOrder.count, 3)
    guard originalOrder.count >= 3 else { return }
    let row = app.buttons[originalOrder[1]]
    let originalLabel = row.label
    for _ in 0..<2 {
      row.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5))
        .press(
          forDuration: 0.05,
          thenDragTo: row.coordinate(
            withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)))
      let undo = app.buttons["history.undoDelete"]
      XCTAssertTrue(undo.waitForExistence(timeout: 3))
      undo.tap()
      assertRestoredHistoryRow(app, row: row, label: originalLabel)
      XCTAssertEqual(query.allElementsBoundByIndex.map(\.identifier), originalOrder)
    }
  }

  func testDeleteButtonUndoRestoresNormalTappableRow() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history-days"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.entry.'"))
      .firstMatch
    XCTAssertTrue(first.waitForExistence(timeout: 3))
    let row = app.buttons[first.identifier]
    let label = row.label
    revealDelete(on: row)
    let deleteID = row.identifier.replacingOccurrences(
      of: "history.entry.", with: "history.delete.")
    let remove = app.buttons[deleteID]
    XCTAssertTrue(remove.waitForExistence(timeout: 3))
    remove.tap()
    let undo = app.buttons["history.undoDelete"]
    XCTAssertTrue(undo.waitForExistence(timeout: 3))
    undo.tap()
    assertRestoredHistoryRow(app, row: row, label: label)
    row.tap()
    XCTAssertTrue(app.buttons["entry.chooseCategory"].waitForExistence(timeout: 3))
  }

  func testDeleteNoticeIsAboveTabBarAndUndoExpiresAfterTenSeconds() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history-days"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'history.entry.'"))
      .firstMatch
    XCTAssertTrue(first.waitForExistence(timeout: 3))
    let row = app.buttons[first.identifier]
    row.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5))
      .press(
        forDuration: 0.05,
        thenDragTo: row.coordinate(
          withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)))
    let undo = app.buttons["history.undoDelete"]
    XCTAssertTrue(undo.waitForExistence(timeout: 3))
    XCTAssertTrue(undo.isHittable)
    let notice = app.descendants(matching: .any)["history.undoNotice"]
    XCTAssertTrue(notice.exists)
    XCTAssertLessThanOrEqual(notice.frame.maxY, app.tabBars.firstMatch.frame.minY - 4)
    XCTAssertFalse(row.exists)
    let expired = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "exists == false"), object: notice)
    XCTAssertEqual(XCTWaiter.wait(for: [expired], timeout: 12), .completed)
    XCTAssertFalse(undo.exists)
    XCTAssertFalse(row.exists)
    XCTAssertFalse(app.buttons["entry.chooseCategory"].exists)
  }

  func testRevealedDeleteClosesAfterTapScrollAndTabChange() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-history", "--seed-history-days"]
    app.launch()
    app.tabBars.buttons["История"].tap()
    let row = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'history.entry.'")
    ).firstMatch
    let deleteButton = app.buttons.matching(
      NSPredicate(format: "identifier BEGINSWITH 'history.delete.'")
    ).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 3))

    revealDelete(on: row)
    XCTAssertTrue(deleteButton.waitForExistence(timeout: 3))
    row.tap()
    XCTAssertFalse(deleteButton.exists)
    XCTAssertFalse(app.textFields["amount"].exists)

    revealDelete(on: row)
    XCTAssertTrue(deleteButton.waitForExistence(timeout: 3))
    app.tabBars.buttons["Обзор"].tap()
    app.tabBars.buttons["История"].tap()
    XCTAssertFalse(deleteButton.exists)

    revealDelete(on: row)
    XCTAssertTrue(deleteButton.waitForExistence(timeout: 3))
    app.scrollViews.firstMatch.swipeUp()
    XCTAssertFalse(deleteButton.exists)
  }

  private func assertRestoredHistoryRow(_ app: XCUIApplication, row: XCUIElement, label: String) {
    XCTAssertTrue(row.waitForExistence(timeout: 3))
    let deleteID = row.identifier.replacingOccurrences(
      of: "history.entry.", with: "history.delete.")
    let ready = XCTNSPredicateExpectation(
      predicate: NSPredicate { _, _ in
        row.exists && row.isHittable && !app.buttons[deleteID].exists
      }, object: nil)
    XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 3), .completed)
    XCTAssertEqual(row.label, label)
  }

  private func swipeChartToPreviousPeriod(_ app: XCUIApplication) {
    let ring = app.buttons["dashboard.ring.toggle"]
    ring.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
      .press(
        forDuration: 0.05,
        thenDragTo: ring.coordinate(
          withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
  }

  private func weekTitle(containing date: Date) -> String {
    let calendar = Calendar(identifier: .iso8601)
    let start = calendar.dateInterval(of: .weekOfYear, for: date)!.start
    let end = calendar.date(byAdding: .day, value: 6, to: start)!
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ru_RU")
    formatter.dateFormat = "dd.MM.yy"
    return "\(formatter.string(from: start)) – \(formatter.string(from: end))"
  }

  private func swipe(_ app: XCUIApplication, from start: CGFloat, to end: CGFloat) {
    let source = app.coordinate(withNormalizedOffset: CGVector(dx: start, dy: 0.55))
    let target = app.coordinate(withNormalizedOffset: CGVector(dx: end, dy: 0.55))
    source.press(forDuration: 0.05, thenDragTo: target)
  }

  private func selectMonth(_ app: XCUIApplication) {
    app.buttons["Всё время"].tap()
    app.buttons["Месяц"].tap()
  }

  private func revealDelete(on row: XCUIElement) {
    row.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5))
      .press(
        forDuration: 0.05,
        thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5)))
  }
}
