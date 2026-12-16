import Foundation

public struct CalculatorInput: Equatable {
  public private(set) var expression: String
  public private(set) var completedExpression: String?

  public init(expression: String = "") {
    self.expression = expression.replacingOccurrences(of: ".", with: ",")
  }

  public func amount(currency: String) throws -> Decimal {
    try Money.amount(expression, currency: currency)
  }

  public func preview(currency: String) -> String {
    if let amount = try? amount(currency: currency) {
      return Money.text(amount, currency: currency)
    }
    if expression.hasSuffix(" "),
      let previous = try? Money.amount(String(expression.dropLast(3)), currency: currency)
    {
      return Money.text(previous, currency: currency)
    }
    let operand = currentOperand
    let fallback =
      Decimal(
        string: operand.replacingOccurrences(of: ",", with: "."),
        locale: Locale(identifier: "en_US_POSIX")) ?? 0
    return Money.text(max(0, fallback), currency: currency)
  }

  public var expressionLabel: String? {
    if let completedExpression { return completedExpression }
    return expression.contains(" ") ? expression : nil
  }

  private var currentOperand: String {
    expression.hasSuffix(" ") ? "" : expression.split(separator: " ").last.map(String.init) ?? ""
  }

  public mutating func press(_ key: String, currency: String) throws {
    switch key {
    case "C":
      expression = ""
      completedExpression = nil
    case "⌫":
      completedExpression = nil
      expression =
        expression.hasSuffix(" ")
        ? String(expression.dropLast(3)) : String(expression.dropLast())
    case ",", ".":
      if completedExpression != nil {
        expression = ""
        completedExpression = nil
      }
      let operand = currentOperand
      guard !operand.contains(","), !operand.contains(".") else { return }
      expression += operand.isEmpty ? "0," : ","
    case "+", "−", "×", "÷":
      completedExpression = nil
      guard !expression.isEmpty, !expression.hasSuffix(",") else { return }
      if expression.hasSuffix(" ") {
        expression = String(expression.dropLast(3))
      }
      expression += " \(key) "
    case "0"..."9":
      if completedExpression != nil {
        expression = ""
        completedExpression = nil
      }
      let operand = currentOperand
      if operand == "0" {
        expression.removeLast()
      }
      expression += key
    case "=":
      let result = try amount(currency: currency)
      let previous = expression
      expression = NSDecimalNumber(decimal: result).stringValue.replacingOccurrences(
        of: ".", with: ",")
      completedExpression = "\(previous) ="
    default:
      break
    }
  }
}
