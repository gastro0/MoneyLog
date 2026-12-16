import Foundation

/// A purchase belongs to a civil day even if the device later changes time zone.

extension Calendar {
  public static var ledger: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Money.displayLocale
    calendar.timeZone = .autoupdatingCurrent
    calendar.firstWeekday = 2
    calendar.minimumDaysInFirstWeek = 4
    return calendar
  }
}
public struct Day: Hashable, Codable, Comparable, Sendable {
  public let year: Int
  public let month: Int
  public let day: Int

  public init(_ date: Date = Date(), calendar: Calendar = .ledger) {
    year = calendar.component(.year, from: date)
    month = calendar.component(.month, from: date)
    day = calendar.component(.day, from: date)
  }

  public init(_ year: Int, _ month: Int, _ day: Int) {
    self.year = year
    self.month = month
    self.day = day
  }

  public static func < (lhs: Day, rhs: Day) -> Bool {
    (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
  }

  public var date: Date {
    Calendar.ledger.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
      ?? .distantPast
  }

  var isValid: Bool {
    (1...9999).contains(year) && (1...12).contains(month) && (1...31).contains(day)
      && Day(date) == self
  }

  public func adding(_ component: Calendar.Component, _ count: Int) -> Day {
    Day(Calendar.ledger.date(byAdding: component, value: count, to: date) ?? date)
  }

  public func formatted(_ pattern: String = "d MMMM yyyy") -> String {
    let formatter = DateFormatter()
    formatter.locale = Money.displayLocale
    formatter.calendar = .ledger
    formatter.timeZone = .autoupdatingCurrent
    formatter.dateFormat = pattern
    return formatter.string(from: date)
  }
}
public enum PeriodUnit: String, CaseIterable, Identifiable, Sendable {
  case day = "День"
  case week = "Неделя"
  case month = "Месяц"
  case year = "Год"
  case all = "Всё время"
  case custom = "Интервал"
  public var id: Self { self }
}
public struct Period: Equatable, Sendable {
  public var unit: PeriodUnit
  public var anchor: Day
  public var end: Day

  public init(_ unit: PeriodUnit = .month, anchor: Day = Day(), end: Day? = nil) {
    self.unit = unit
    self.anchor = anchor
    self.end = end ?? anchor
  }

  public var bounds: ClosedRange<Day>? {
    let start: Day
    let last: Day
    switch unit {
    case .all: return nil
    case .day: return anchor...anchor
    case .custom: return min(anchor, end)...max(anchor, end)
    case .week:
      let weekday = Calendar.ledger.component(.weekday, from: anchor.date)
      start = anchor.adding(.day, -((weekday + 5) % 7))
      last = start.adding(.day, 6)
    case .month:
      start = Day(anchor.year, anchor.month, 1)
      last = start.adding(.month, 1).adding(.day, -1)
    case .year:
      start = Day(anchor.year, 1, 1)
      last = Day(anchor.year, 12, 31)
    }
    return start...last
  }

  public func contains(_ day: Day) -> Bool { bounds?.contains(day) ?? true }

  public func shifted(_ count: Int) -> Period {
    let component: Calendar.Component
    switch unit {
    case .day: component = .day
    case .week: component = .weekOfYear
    case .month: component = .month
    case .year: component = .year
    case .all, .custom: return self
    }
    return Period(unit, anchor: (bounds?.lowerBound ?? anchor).adding(component, count))
  }

  public func shifted(_ count: Int, through latestDay: Day) -> Period {
    let next = shifted(count)
    guard count > 0 else { return next }
    guard let start = next.bounds?.lowerBound, start <= latestDay else { return self }
    return next
  }

  public func canAdvance(through latestDay: Day) -> Bool {
    guard let nextStart = shifted(1).bounds?.lowerBound else { return false }
    return nextStart <= latestDay && shifted(1) != self
  }

  public func clamped(through latestDay: Day) -> Period {
    if unit == .custom {
      return Period(.custom, anchor: min(anchor, latestDay), end: min(end, latestDay))
    }
    guard anchor > latestDay else { return self }
    return Period(unit, anchor: latestDay)
  }

  public var title: String {
    switch unit {
    case .all: return unit.rawValue
    case .year: return String(anchor.year)
    case .month: return anchor.formatted("LLLL yyyy").capitalized
    case .day: return anchor.formatted()
    case .week, .custom:
      guard let bounds else { return unit.rawValue }
      return
        "\(bounds.lowerBound.formatted("dd.MM.yy")) – \(bounds.upperBound.formatted("dd.MM.yy"))"
    }
  }

  public func emptyMessage(for kind: EntryKind) -> String {
    let period = unit == .month ? anchor.formatted("LLLL") : title.lowercased()
    return "За \(period) \(kind == .expense ? "расходов" : "доходов") пока нет"
  }
}
