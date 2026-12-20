import Foundation

public struct HistorySnapshot: Codable, Equatable, Sendable {
  public internal(set) var generation: UUID
  /// Independent offline histories absorbed into this generation, including its own ID.
  public internal(set) var members: Set<UUID>
  /// Generations displaced by an explicit replacement. Delayed edits from them lose.
  public internal(set) var retired: Set<UUID>
  public internal(set) var ledger: Ledger

  init(_ ledger: Ledger, retiring old: Set<UUID> = []) {
    generation = UUID()
    members = [generation]
    retired = old
    self.ledger = ledger
  }

  public func validate() throws {
    guard members.contains(generation), members.isDisjoint(with: retired) else {
      throw LedgerError.invalidFile
    }
    try ledger.validate()
  }
}
public struct LocalHistory: Codable, Equatable, Sendable {
  public var snapshot: HistorySnapshot
  var pendingReplacement: Bool
  /// Older saved histories have no value for this optional field.
  var pendingCurrencyChange: Bool?
  let version: Int

  init(
    _ snapshot: HistorySnapshot, pendingReplacement: Bool = false,
    pendingCurrencyChange: Bool = false
  ) {
    self.snapshot = snapshot
    self.pendingReplacement = pendingReplacement
    self.pendingCurrencyChange = pendingCurrencyChange ? true : nil
    version = 1
  }
}
@MainActor
public final class LedgerRepository {
  public private(set) var local: LocalHistory?
  public private(set) var revision: UInt64 = 0
  private let storage: SQLiteHistoryStore

  public init(file: URL) throws {
    let databaseURL =
      file.pathExtension == "json"
      ? file.deletingPathExtension().appendingPathExtension("sqlite") : file
    let legacy =
      file.pathExtension == "json"
      ? file : file.deletingPathExtension().appendingPathExtension("json")
    storage = try SQLiteHistoryStore(url: databaseURL, legacyFile: legacy)
    local = try storage.load()
  }

  func persist(_ candidate: LocalHistory) throws {
    guard candidate != local else { return }
    try storage.save(candidate, previous: local)
    local = candidate
    revision += 1
  }

  public func bindCloudAccount(_ owner: String) throws -> Bool {
    try storage.bindCloudAccount(owner)
  }

  public func create(currency: String) throws {
    guard local == nil else { throw LedgerError.changedHistory }
    try persist(LocalHistory(HistorySnapshot(try Ledger(currency: currency))))
  }

  public func changeCurrency(to currency: String, generation: UUID) throws {
    guard let current = local, current.snapshot.generation == generation else {
      throw LedgerError.changedHistory
    }
    guard current.snapshot.ledger.entries.isEmpty else { throw LedgerError.currencyLocked }
    guard Money.currencyCodes.contains(currency) else { throw LedgerError.invalidFile }
    guard current.snapshot.ledger.currency != currency else { return }
    var ledger = current.snapshot.ledger
    ledger.currency = currency
    let retired = current.snapshot.members.union(current.snapshot.retired)
    try persist(
      LocalHistory(
        HistorySnapshot(ledger, retiring: retired), pendingReplacement: true,
        pendingCurrencyChange: true))
  }

  private func change(_ generation: UUID, _ action: (inout Ledger) throws -> Void) throws {
    guard var candidate = local, candidate.snapshot.generation == generation else {
      throw LedgerError.changedHistory
    }
    try action(&candidate.snapshot.ledger)
    try persist(candidate)
  }

  public func save(
    id: String, expression: String, category: Category, day: Day, note: String,
    generation: UUID, creatingCategory: Bool = false, editing: Bool = false, now: Date = Date()
  ) throws {
    try change(generation) { ledger in
      let amount = try Money.amount(expression, currency: ledger.currency)
      guard day.isValid, UUID(uuidString: id) != nil else { throw LedgerError.invalidFile }
      let previous = ledger.entries[id]
      if editing {
        guard let previous, !previous.isDeleted else { throw LedgerError.missingEntry }
      } else if previous != nil {
        return  // A repeated confirmation carries the original form's operation ID.
      }
      if creatingCategory, ledger.categories[category.id] == nil {
        guard category.valid else { throw LedgerError.unknownCategory }
        var created = category
        created.stamp = .next(now)
        ledger.categories[created.id] = created
      }
      guard let selected = ledger.categories[category.id], selected.kind == category.kind,
        !selected.isDeleted || (editing && previous?.categoryID == selected.id)
      else {
        throw LedgerError.unknownCategory
      }
      let stamp = EditStamp.next(now, after: previous?.stamp)
      ledger.entries[id] = Entry(
        id: id, categoryID: selected.id, amount: amount, day: day, note: note,
        stamp: stamp, isDeleted: false, orderStamp: previous?.historyOrder ?? stamp)
    }
  }

  public func setDeleted(_ deleted: Bool, id: String, generation: UUID, now: Date = Date()) throws {
    try change(generation) { ledger in
      guard var entry = ledger.entries[id], entry.isDeleted != deleted else { return }
      entry.orderStamp = entry.historyOrder
      entry.isDeleted = deleted
      entry.stamp = .next(now, after: entry.stamp)
      ledger.entries[id] = entry
    }
  }

  public func saveCategory(_ category: Category, generation: UUID, now: Date = Date()) throws {
    try change(generation) { ledger in
      guard category.valid, !category.isDeleted,
        ledger.categories[category.id]?.isDeleted != true
      else { throw LedgerError.unknownCategory }
      var updated = category
      updated.name = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
      updated.stamp = .next(now, after: ledger.categories[updated.id]?.stamp)
      ledger.categories[updated.id] = updated
    }
  }

  public func deleteCategory(id: String, generation: UUID, now: Date = Date()) throws {
    try change(generation) { ledger in
      guard var category = ledger.categories[id] else { throw LedgerError.unknownCategory }
      guard !category.isDeleted else { return }
      category.isDeleted = true
      category.stamp = .next(now, after: category.stamp)
      ledger.categories[id] = category
    }
  }

}
