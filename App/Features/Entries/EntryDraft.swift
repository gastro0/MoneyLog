import Foundation
import MoneyLogCore

struct EntryDraft: Identifiable {
  let id: String
  let snapshot: HistorySnapshot
  let kind: EntryKind
  let existing: Entry?
  let date: Date
  let askDate: Bool
  init(
    snapshot: HistorySnapshot, kind: EntryKind = .expense, period: Period = Period(),
    entry: Entry? = nil
  ) {
    self.snapshot = snapshot
    existing = entry
    id = entry?.id ?? UUID().uuidString
    self.kind = entry.flatMap { snapshot.ledger.categories[$0.categoryID]?.kind } ?? kind
    askDate = entry == nil && (period.bounds?.upperBound ?? Day()) < Day()
    date = entry?.day.date ?? (askDate ? period.bounds!.upperBound.date : Date())
  }
}
