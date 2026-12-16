import MoneyLogCore

import SwiftUI

import struct MoneyLogCore.Category

struct CategoryEditor: View {
  let kind: EntryKind
  var existing: Category?
  var recordTitle: String?
  var record: ((Category) -> Void)?
  let save: (Category) -> Void
  @EnvironmentObject private var model: AppModel
  @Environment(\.dismiss) var dismiss
  @State private var name = ""
  @State private var symbol: String

  init(
    kind: EntryKind, existing: Category? = nil, recordTitle: String? = nil,
    record: ((Category) -> Void)? = nil, save: @escaping (Category) -> Void
  ) {
    self.kind = kind
    self.existing = existing
    self.recordTitle = recordTitle
    self.record = record
    self.save = save
    _symbol = State(initialValue: kind == .expense ? "basket.fill" : "creditcard.fill")
  }

  var body: some View {
    NavigationStack {
      Form {
        TextField("Название", text: $name)
          .accessibilityIdentifier("category.name")
        Picker("Иконка", selection: $symbol) {
          ForEach(Array(Set(Category.defaults.map(\.symbol))).sorted(), id: \.self) { icon in
            Image(systemName: icon).tag(icon)
          }
        }
        if let recordTitle, let record {
          Button(recordTitle) {
            record(category())
          }
          .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          .accessibilityIdentifier("category.record")
        } else {
          Button("Сохранить категорию") {
            save(category())
          }
          .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          .accessibilityIdentifier("category.save")
        }
      }.navigationTitle("Категория")
        .toolbar { Button("Отмена") { dismiss() } }
        .onAppear {
          if let existing {
            name = existing.name
            symbol = existing.symbol
          }
        }
    }
  }

  private func category() -> Category {
    let usedColors = Set(model.snapshot?.ledger.categories.values.map(\.color) ?? [])
    return Category(
      id: existing?.id ?? UUID().uuidString, kind: kind, name: name,
      symbol: symbol,
      color: existing?.color ?? CategoryColorPalette.random(excluding: usedColors),
      order: existing?.order ?? 100)
  }
}
