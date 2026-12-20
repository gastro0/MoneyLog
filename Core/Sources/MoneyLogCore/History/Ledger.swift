import Foundation

public enum EntryKind: String, Codable, CaseIterable, Identifiable, Sendable {
  case expense, income
  public var id: Self { self }
  public var singular: String { self == .expense ? "Расход" : "Доход" }
  public var plural: String { self == .expense ? "Расходы" : "Доходы" }
}
public struct EditStamp: Codable, Hashable, Comparable, Sendable {
  public let time: Date
  public let nonce: UUID

  static let seed = EditStamp(
    time: .distantPast, nonce: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)))

  static func next(_ now: Date, after old: EditStamp? = nil) -> EditStamp {
    var time = now
    if let old, time <= old.time {
      time = Date(timeIntervalSinceReferenceDate: old.time.timeIntervalSinceReferenceDate.nextUp)
    }
    return EditStamp(time: time, nonce: UUID())
  }

  public static func < (lhs: Self, rhs: Self) -> Bool {
    if lhs.time != rhs.time { return lhs.time < rhs.time }
    return lhs.nonce.uuidString < rhs.nonce.uuidString
  }
}
public struct Category: Codable, Hashable, Identifiable, Sendable {
  public let id: String
  public let kind: EntryKind
  public var name: String
  public var symbol: String
  public var color: String
  public let order: Int
  public internal(set) var stamp: EditStamp
  // Optional storage keeps older database payloads and version-1 backups readable.
  private var deletionState: Bool?
  public internal(set) var isDeleted: Bool {
    get { deletionState ?? false }
    set { deletionState = newValue ? true : nil }
  }

  public init(
    id: String = UUID().uuidString, kind: EntryKind, name: String, symbol: String,
    color: String = CategoryColorPalette.random(), order: Int = 100
  ) {
    self.id = id
    self.kind = kind
    self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    self.symbol = symbol
    self.color = color
    self.order = order
    self.stamp = .seed
    self.deletionState = nil
  }

  var valid: Bool {
    !id.isEmpty && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !symbol.isEmpty
      && color.utf8.count == 6
      && color.utf8.allSatisfy {
        (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
      }
  }

  public static let defaults: [Category] = {
    let expenses = [
      ("Продукты", "basket.fill", "238666"), ("Кафе и рестораны", "cup.and.saucer.fill", "B66F41"),
      ("Транспорт", "tram.fill", "4077B5"), ("Жильё", "house.fill", "8A6CB4"),
      ("Здоровье", "heart.fill", "C55469"), ("Развлечения", "ticket.fill", "A7649C"),
      ("Подписки", "repeat.circle.fill", "4D80A2"), ("Такси", "car.side.fill", "A57B1F"),
      ("Машина", "car.fill", "627692"), ("Одежда", "tshirt.fill", "B2637B"),
      ("Подарки", "gift.fill", "C46243"), ("Связь", "antenna.radiowaves.left.and.right", "42808D"),
      ("Спорт", "figure.run", "57803D"),
    ]
    let incomes = [
      ("Зарплата", "briefcase.fill", "238666"), ("Другое", "creditcard.fill", "577BB0"),
    ]
    return [(EntryKind.expense, expenses), (.income, incomes)].flatMap { kind, items in
      items.enumerated().map { index, item in
        Category(
          id: "\(kind.rawValue).\(index)", kind: kind, name: item.0,
          symbol: item.1, color: item.2, order: index)
      }
    }
  }()
}
public struct Entry: Identifiable, Codable, Hashable, Sendable {
  public let id: String
  public let categoryID: String
  public let amount: Decimal
  public let day: Day
  public let note: String
  public internal(set) var stamp: EditStamp
  public internal(set) var isDeleted: Bool
  // Independent of the mutable sync revision. Nil preserves legacy display order
  // until the first edit/deletion freezes that order before changing the revision.
  public internal(set) var orderStamp: EditStamp? = nil
  public var historyOrder: EditStamp { orderStamp ?? stamp }
}
public struct Ledger: Codable, Equatable, Sendable {
  public internal(set) var currency: String
  public internal(set) var categories: [String: Category]
  public internal(set) var entries: [String: Entry]

  public init(currency: String) throws {
    guard Money.currencyCodes.contains(currency) else { throw LedgerError.invalidFile }
    self.currency = currency
    categories = Dictionary(uniqueKeysWithValues: Category.defaults.map { ($0.id, $0) })
    entries = [:]
  }

  public func validate() throws {
    guard Money.currencyCodes.contains(currency),
      categories.allSatisfy({ $0.key == $0.value.id && $0.value.valid }),
      entries.allSatisfy({ key, item in
        key == item.id && UUID(uuidString: key) != nil && categories[item.categoryID] != nil
          && item.day.isValid && !item.amount.isNaN && item.amount > 0
          && Money.rounded(item.amount, currency: currency) == item.amount
      })
    else { throw LedgerError.invalidFile }
  }

  public var activeCategories: [Category] {
    categories.values.filter { !$0.isDeleted }
  }

  public var historyCategories: [Category] {
    let used = Set(entries.values.filter { !$0.isDeleted }.map(\.categoryID))
    return categories.values.filter { !$0.isDeleted || used.contains($0.id) }
  }

  public func history(in period: Period, categoryID: String? = nil) -> [Entry] {
    let range = period.bounds
    return entries.values.filter {
      !$0.isDeleted && (range?.contains($0.day) ?? true)
        && (categoryID == nil || $0.categoryID == categoryID)
    }.sorted {
      if $0.day != $1.day { return $0.day > $1.day }
      if $0.historyOrder != $1.historyOrder { return $0.historyOrder > $1.historyOrder }
      return $0.id < $1.id
    }
  }

  public func historyDays(in period: Period, categoryID: String? = nil) -> [HistoryDay] {
    let entriesByDay = Dictionary(grouping: history(in: period, categoryID: categoryID), by: \.day)
    return entriesByDay.keys.sorted(by: >).map { day in
      let entries = entriesByDay[day] ?? []
      var expense: Decimal = 0
      var income: Decimal = 0
      for entry in entries {
        switch categories[entry.categoryID]?.kind {
        case .expense: expense += entry.amount
        case .income: income += entry.amount
        case nil: break
        }
      }
      return HistoryDay(day: day, entries: entries, expense: expense, income: income)
    }
  }

  public func latestNavigableDay(today: Day = Day()) -> Day {
    max(today, entries.values.filter { !$0.isDeleted }.map(\.day).max() ?? today)
  }

  public func ranked(_ kind: EntryKind, today: Day = Day()) -> [Category] {
    let window = today.adding(.day, -29)...today
    var counts = [String: Int]()
    for entry in entries.values where !entry.isDeleted && window.contains(entry.day) {
      counts[entry.categoryID, default: 0] += 1
    }
    return activeCategories.filter { $0.kind == kind }.sorted {
      let a = counts[$0.id, default: 0]
      let b = counts[$1.id, default: 0]
      if a != b { return a > b }
      return ($0.order, $0.id) < ($1.order, $1.id)
    }
  }
}
public struct HistoryDay: Identifiable, Equatable {
  public let day: Day
  public let entries: [Entry]
  public let expense: Decimal
  public let income: Decimal
  public var balance: Decimal { income - expense }
  public var id: Day { day }
}
public struct CategoryTotal: Identifiable, Equatable {
  public let category: Category
  public let amount: Decimal
  public let fraction: Decimal
  public var id: String { category.id }
}
public struct RingSlice: Identifiable, Equatable {
  public let id: String
  public let name: String
  public let amount: Decimal
  public let fraction: Decimal
  public let color: String
  public let categoryID: String?
}
public struct Totals {
  public let expense: Decimal
  public let income: Decimal
  private let rows: [CategoryTotal]

  public init(_ ledger: Ledger, period: Period) {
    let range = period.bounds
    var grouped = [String: Decimal]()
    for entry in ledger.entries.values
    where !entry.isDeleted && (range?.contains(entry.day) ?? true) {
      grouped[entry.categoryID, default: 0] += entry.amount
    }
    var amounts = [EntryKind: Decimal]()
    for (id, value) in grouped {
      if let kind = ledger.categories[id]?.kind { amounts[kind, default: 0] += value }
    }
    expense = amounts[.expense, default: 0]
    income = amounts[.income, default: 0]
    rows = grouped.compactMap { id, value in
      guard let category = ledger.categories[id], let total = amounts[category.kind], total > 0
      else { return nil }
      return CategoryTotal(category: category, amount: value, fraction: value / total)
    }.sorted {
      if $0.amount != $1.amount { return $0.amount > $1.amount }
      return ($0.category.order, $0.id) < ($1.category.order, $1.id)
    }
  }

  public func categories(_ kind: EntryKind) -> [CategoryTotal] {
    rows.filter { $0.category.kind == kind }
  }

  public func ringSlices(_ kind: EntryKind, maximum: Int = 6) -> [RingSlice] {
    let ranked = categories(kind)
    let limit = max(2, maximum)
    let visible = ranked.count > limit ? Array(ranked.prefix(limit - 1)) : ranked
    var slices = visible.map {
      RingSlice(
        id: $0.id, name: $0.category.name, amount: $0.amount, fraction: $0.fraction,
        color: $0.category.color, categoryID: $0.id)
    }
    if ranked.count > limit {
      let remaining = ranked.dropFirst(limit - 1)
      slices.append(
        RingSlice(
          id: "__other__", name: "Остальное",
          amount: remaining.reduce(0) { $0 + $1.amount },
          fraction: remaining.reduce(0) { $0 + $1.fraction },
          color: "A7B3AC", categoryID: nil))
    }
    return slices
  }
}
