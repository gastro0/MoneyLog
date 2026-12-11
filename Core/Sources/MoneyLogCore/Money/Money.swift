import CoreFoundation
import Foundation

public enum LedgerError: LocalizedError, Equatable {
  case invalidAmount, divisionByZero, incomplete, invalidFile, unknownCategory, changedHistory,
    missingEntry, currencyLocked

  public var errorDescription: String? {
    switch self {
    case .invalidAmount:
      return "Сумма после округления должна быть положительной и помещаться в поле суммы."
    case .divisionByZero: return "На ноль делить нельзя."
    case .incomplete: return "Введите сумму или закончите выражение."
    case .invalidFile: return "Файл не содержит корректную историю MoneyLog."
    case .unknownCategory: return "Проверьте название и параметры категории."
    case .changedHistory: return "История изменилась. Откройте её ещё раз."
    case .missingEntry: return "Этой операции больше нет в истории."
    case .currencyLocked: return "После первой операции валюту истории изменить нельзя."
    }
  }
}

public enum Money {
  public static let currencyCodes = Locale.Currency.isoCurrencies.map(\.identifier).sorted()
  public static let displayLocale = Locale(identifier: "ru_RU")

  public static func precision(_ code: String) -> Int {
    var digits: Int32 = 2
    let currency = CFStringCreateWithCString(nil, code, CFStringBuiltInEncodings.UTF8.rawValue)
    CFNumberFormatterGetDecimalInfoForCurrencyCode(currency, &digits, nil)
    return Int(digits)
  }

  public static func rounded(_ value: Decimal, currency: String) -> Decimal {
    var input = value
    var result = Decimal()
    NSDecimalRound(&result, &input, precision(currency), .plain)
    return result
  }

  public static func text(_ amount: Decimal, currency: String) -> String {
    let formatter = NumberFormatter()
    formatter.locale = displayLocale
    formatter.numberStyle = .currency
    formatter.currencyCode = currency
    var source = amount
    var integer = Decimal()
    NSDecimalRound(&integer, &source, 0, .plain)
    formatter.maximumFractionDigits = precision(currency)
    formatter.minimumFractionDigits = integer == amount ? 0 : formatter.maximumFractionDigits
    return formatter.string(from: NSDecimalNumber(decimal: amount)) ?? "\(amount) \(currency)"
  }

  public static func amount(_ expression: String, currency: String) throws -> Decimal {
    var parser = AmountParser(expression)
    let value = try parser.parse()
    let result = rounded(value, currency: currency)
    guard !result.isNaN, result > 0 else { throw LedgerError.invalidAmount }
    return result
  }
}

private struct AmountParser {
  let input: [Character]
  var cursor = 0

  init(_ text: String) {
    input = Array(
      text.replacingOccurrences(of: ",", with: ".")
        .replacingOccurrences(of: "−", with: "-")
        .replacingOccurrences(of: "×", with: "*")
        .replacingOccurrences(of: "÷", with: "/"))
  }

  mutating func parse() throws -> Decimal {
    var value = try product()
    while let op = takeOperator("+-") {
      let rhs = try product()
      value = try calculate(value, op, rhs)
    }
    guard cursor == input.count else { throw LedgerError.incomplete }
    return value
  }

  mutating func product() throws -> Decimal {
    var value = try number()
    while let op = takeOperator("*/") {
      let rhs = try number()
      value = try calculate(value, op, rhs)
    }
    return value
  }

  mutating func takeOperator(_ operators: String) -> Character? {
    while cursor < input.count, input[cursor].isWhitespace { cursor += 1 }
    guard cursor < input.count, operators.contains(input[cursor]) else { return nil }
    defer { cursor += 1 }
    return input[cursor]
  }

  mutating func number() throws -> Decimal {
    while cursor < input.count, input[cursor].isWhitespace { cursor += 1 }
    let start = cursor
    var decimalPoint = false
    while cursor < input.count {
      let c = input[cursor]
      if c == ".", !decimalPoint { decimalPoint = true } else if !("0"..."9").contains(c) { break }
      cursor += 1
    }
    guard cursor > start, input[cursor - 1] != ".",
      let value = Decimal(
        string: String(input[start..<cursor]), locale: Locale(identifier: "en_US_POSIX")),
      !value.isNaN
    else { throw LedgerError.incomplete }
    return value
  }

  func calculate(_ a: Decimal, _ op: Character, _ b: Decimal) throws -> Decimal {
    var lhs = a
    var rhs = b
    var result = Decimal()
    let status: Decimal.CalculationError
    switch op {
    case "+": status = NSDecimalAdd(&result, &lhs, &rhs, .plain)
    case "-": status = NSDecimalSubtract(&result, &lhs, &rhs, .plain)
    case "*": status = NSDecimalMultiply(&result, &lhs, &rhs, .plain)
    default:
      guard b != 0 else { throw LedgerError.divisionByZero }
      status = NSDecimalDivide(&result, &lhs, &rhs, .plain)
    }
    guard status == .noError || status == .lossOfPrecision else { throw LedgerError.invalidAmount }
    return result
  }
}
