import MoneyLogCore
import SwiftUI

struct CategoryEditor: View {
  let kind: EntryKind
  var amountTitle = "Сохранить"
  var existing: Category?
  let save: (Category) -> Void
  @Environment(\.dismiss) var dismiss
  @State private var name = ""
  @State private var symbol = "basket.fill"
  @State private var color = Color.green
  var body: some View {
    NavigationStack {
      Form {
        TextField("Название", text: $name)
        Picker("Иконка", selection: $symbol) {
          ForEach(Array(Set(Category.defaults.map(\.symbol))).sorted(), id: \.self) { icon in
            Image(systemName: icon).tag(icon)
          }
        }
        ColorPicker("Цвет", selection: $color, supportsOpacity: false)
        Button(amountTitle) {
          var red: CGFloat = 0
          var green: CGFloat = 0
          var blue: CGFloat = 0
          var alpha: CGFloat = 0
          UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
          let hex = String(
            format: "%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
          save(
            Category(
              id: existing?.id ?? UUID().uuidString, kind: kind, name: name,
              symbol: symbol, color: hex, order: existing?.order ?? 100))
        }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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
}
