import Foundation

public enum MergeResult {
  case merged(HistorySnapshot)
  case currencyConflict
}
public enum HistoryMerge {
  public static func merge(_ a: HistorySnapshot, _ b: HistorySnapshot) -> MergeResult {
    if !a.retired.isDisjoint(with: b.members) { return .merged(a) }
    if !b.retired.isDisjoint(with: a.members) { return .merged(b) }
    guard a.ledger.currency == b.ledger.currency else { return .currencyConflict }
    var result = a
    result.generation =
      min(a.generation.uuidString, b.generation.uuidString) == a.generation.uuidString
      ? a.generation : b.generation
    result.members.formUnion(b.members)
    result.retired.formUnion(b.retired)
    result.members.subtract(result.retired)
    for (id, category) in b.ledger.categories {
      if let local = result.ledger.categories[id] {
        // A delayed offline rename must not resurrect a deleted category.
        if local.isDeleted != category.isDeleted {
          if category.isDeleted { result.ledger.categories[id] = category }
        } else if local.stamp < category.stamp {
          result.ledger.categories[id] = category
        }
      } else {
        result.ledger.categories[id] = category
      }
    }
    for (id, entry) in b.ledger.entries {
      if let local = result.ledger.entries[id] {
        var latest = local.stamp < entry.stamp ? entry : local
        // Keep a known stable order even if an older client omits the new field.
        // If neither side has it yet, use the earliest known revision symmetrically.
        latest.orderStamp =
          [local.orderStamp, entry.orderStamp].compactMap { $0 }.min()
          ?? min(local.stamp, entry.stamp)
        result.ledger.entries[id] = latest
      } else {
        result.ledger.entries[id] = entry
      }
    }
    return .merged(result)
  }
}
public struct Backup: Codable {
  public let version: Int
  public let ledger: Ledger
  public init(_ ledger: Ledger) {
    version = 1
    self.ledger = ledger
  }
  public static func read(_ data: Data) throws -> Backup {
    let backup = try JSONDecoder().decode(Backup.self, from: data)
    guard backup.version == 1 else { throw LedgerError.invalidFile }
    try backup.ledger.validate()
    return backup
  }
  public func data() throws -> Data { try JSONEncoder().encode(self) }
}
extension LedgerRepository {
  public func restore(_ backup: Backup, remote: HistorySnapshot? = nil) throws {
    try backup.ledger.validate()
    var retired = local?.snapshot.members ?? []
    retired.formUnion(local?.snapshot.retired ?? [])
    retired.formUnion(remote?.members ?? [])
    retired.formUnion(remote?.retired ?? [])
    try persist(
      LocalHistory(HistorySnapshot(backup.ledger, retiring: retired), pendingReplacement: true))
  }

  /// Called after fetching the latest cloud value and before a compare-and-swap upload.
  public func prepareSync(remote: HistorySnapshot?) throws -> HistorySnapshot? {
    guard var current = local else {
      if let remote {
        try remote.validate()
        try persist(LocalHistory(remote))
      }
      return local?.snapshot
    }
    guard let remote else { return current.snapshot }
    try remote.validate()
    if current.pendingReplacement {
      if remote.retired.contains(current.snapshot.generation) {
        // Our upload reached the server, then another confirmed restore superseded it.
        current = LocalHistory(remote)
        try persist(current)
        return remote
      }
      if current.pendingCurrencyChange == true, !remote.ledger.entries.isEmpty {
        // A currency choice made offline must not silently erase transactions from another device.
        return nil
      }
      // A restore made offline also supersedes histories first discovered on reconnect.
      if !remote.members.contains(current.snapshot.generation) {
        current.snapshot.retired.formUnion(remote.members)
        current.snapshot.retired.formUnion(remote.retired)
        current.snapshot.members.subtract(current.snapshot.retired)
      } else if case .merged(let merged) = HistoryMerge.merge(current.snapshot, remote) {
        current.snapshot = merged
      }
    } else {
      switch HistoryMerge.merge(current.snapshot, remote) {
      case .currencyConflict: return nil
      case .merged(let merged): current.snapshot = merged
      }
    }
    try persist(current)
    return current.snapshot
  }

  public func acknowledgeSync(_ sent: HistorySnapshot) throws {
    guard var current = local, current.snapshot.generation == sent.generation else { return }
    current.pendingReplacement = false
    current.pendingCurrencyChange = nil
    try persist(current)
  }
}
