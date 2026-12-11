import MoneyLogCore
import SwiftUI
import struct MoneyLogCore.Category

struct CategoryEditor: View {
  let kind: EntryKind
  var existing: Category?
  var recordTitle: String?
  var record: ((Category) -> Void)?
  let save: (Category) -> Void
  @Environment(\.dismiss) var dismiss
  @State private var name = ""
  @State private var symbol: String
  @State private var color: Color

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
    _color = State(initialValue: Color(hex: kind == .expense ? "D66152" : "019563"))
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
        ColorPicker("Цвет", selection: $color, supportsOpacity: false)
        Button("Сохранить категорию") {
          save(category())
        }
        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .accessibilityIdentifier("category.save")
        if let recordTitle, let record {
          Button(recordTitle) {
            record(category())
          }
          .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          .accessibilityIdentifier("category.record")
        }
      }.navigationTitle("Категория")
        .toolbar { Button("Отмена") { dismiss() } }
        .onAppear {
          if let existing {
            name = existing.name
            symbol = existing.symbol
            color = Color(hex: existing.color)
          }
        }
    }
  }

  private func category() -> Category {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0
    UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
    let hex = String(
      format: "%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
    return Category(
      id: existing?.id ?? UUID().uuidString, kind: kind, name: name,
      symbol: symbol, color: hex, order: existing?.order ?? 100)
  }
}
