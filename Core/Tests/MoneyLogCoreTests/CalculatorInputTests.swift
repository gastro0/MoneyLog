import XCTest

@testable import MoneyLogCore

final class CalculatorInputTests: XCTestCase {
  func testArithmeticResultAndNextDigit() throws {
    var input = CalculatorInput()
    for key in ["1", "8", "0", "0", "÷"] {
      try input.press(key, currency: "RUB")
    }
    XCTAssertEqual(input.preview(currency: "RUB"), Money.text(1800, currency: "RUB"))
    for key in ["3", "="] { try input.press(key, currency: "RUB") }
    XCTAssertEqual(try input.amount(currency: "RUB"), 600)
    XCTAssertEqual(input.completedExpression, "1800 ÷ 3 =")
    XCTAssertTrue(input.preview(currency: "RUB").contains("600"))
    try input.press("7", currency: "RUB")
    XCTAssertEqual(input.expression, "7")
    XCTAssertNil(input.completedExpression)
  }

  func testBackspaceEditsOperandAndRecalculatesLiveAmount() throws {
    var input = CalculatorInput()
    for key in ["1", "2", "+", "3", "4"] {
      try input.press(key, currency: "RUB")
    }
    XCTAssertEqual(input.preview(currency: "RUB"), Money.text(46, currency: "RUB"))

    try input.press("⌫", currency: "RUB")
    XCTAssertEqual(input.expression, "12 + 3")
    XCTAssertEqual(input.preview(currency: "RUB"), Money.text(15, currency: "RUB"))
    XCTAssertEqual(try input.amount(currency: "RUB"), 15)
  }

  func testDecimalDeleteOperatorReplacementAndClear() throws {
    var input = CalculatorInput()
    for key in ["0", ",", "5", ",", "+", "−", "2"] {
      try input.press(key, currency: "RUB")
    }
    XCTAssertEqual(input.expression, "0,5 − 2")
    try input.press("⌫", currency: "RUB")
    XCTAssertEqual(input.expression, "0,5 − ")
    try input.press("⌫", currency: "RUB")
    XCTAssertEqual(input.expression, "0,5")
    try input.press("+", currency: "RUB")
    try input.press(",", currency: "RUB")
    XCTAssertEqual(input.expression, "0,5 + 0,")
    try input.press("C", currency: "RUB")
    XCTAssertEqual(input.expression, "")
    XCTAssertThrowsError(try input.amount(currency: "RUB"))
  }

  func testDivisionByZeroDoesNotLoseInput() throws {
    var input = CalculatorInput()
    for key in ["5", "÷", "0"] {
      try input.press(key, currency: "RUB")
    }
    XCTAssertThrowsError(try input.press("=", currency: "RUB"))
    XCTAssertEqual(input.expression, "5 ÷ 0")
    try input.press("⌫", currency: "RUB")
    try input.press("2", currency: "RUB")
    XCTAssertEqual(try input.amount(currency: "RUB"), Decimal(string: "2.5")!)
  }
}
