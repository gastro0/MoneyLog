import Foundation
import MoneyLogCore

struct EntryDraft: Identifiable {
  let id: String
  let snapshot: HistorySnapshot
  let kind: EntryKind
  let existing: Entry?
  let date: Date
  init(
    snapshot: HistorySnapshot, kind: EntryKind = .expense, entry: Entry? = nil
  ) {
    self.snapshot = snapshot
    existing = entry
    id = entry?.id ?? UUID().uuidString
    self.kind = entry.flatMap { snapshot.ledger.categories[$0.categoryID]?.kind } ?? kind
    date = entry?.day.date ?? Date()
  }
}
