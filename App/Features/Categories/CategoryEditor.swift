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
  @State private var name: String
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
    _name = State(initialValue: existing?.name ?? "")
    _symbol = State(
      initialValue: existing?.symbol ?? (kind == .expense ? "basket.fill" : "creditcard.fill"))
  }

  var body: some View {
    NavigationStack {
      Form {
        TextField("Название", text: $name)
          .accessibilityIdentifier("category.name")
        NavigationLink {
          CategoryIconPicker(selection: $symbol)
        } label: {
          LabeledContent("Иконка") {
            Image(systemName: symbol)
              .symbolRenderingMode(.monochrome)
              .foregroundStyle(AppPalette.accent)
              .accessibilityHidden(true)
          }
        }
        .accessibilityValue(
          CategoryIconPicker.catalog.first { $0.symbol == symbol }?.name ?? symbol
        )
        .accessibilityIdentifier("category.icon")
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

private struct CategoryIconPicker: View {
  @Environment(\.dismiss) private var dismiss
  @Binding var selection: String

  static let catalog: [(symbol: String, name: String)] = [
    ("basket.fill", "Продукты"),
    ("cart.fill", "Покупки"),
    ("cup.and.saucer.fill", "Кафе"),
    ("fork.knife", "Ресторан"),
    ("birthday.cake.fill", "Торт"),
    ("wineglass.fill", "Напитки"),
    ("carrot.fill", "Овощи"),
    ("takeoutbag.and.cup.and.straw.fill", "Еда навынос"),
    ("tram.fill", "Трамвай"),
    ("car.side.fill", "Такси"),
    ("car.fill", "Автомобиль"),
    ("bus.fill", "Автобус"),
    ("bicycle", "Велосипед"),
    ("airplane", "Перелёт"),
    ("fuelpump.fill", "Топливо"),
    ("parkingsign.circle.fill", "Парковка"),
    ("house.fill", "Жильё"),
    ("bed.double.fill", "Отель"),
    ("lightbulb.fill", "Электричество"),
    ("drop.fill", "Вода"),
    ("flame.fill", "Отопление"),
    ("hammer.fill", "Ремонт"),
    ("wrench.and.screwdriver.fill", "Инструменты"),
    ("heart.fill", "Здоровье"),
    ("cross.case.fill", "Медицина"),
    ("pills.fill", "Лекарства"),
    ("bandage.fill", "Аптечка"),
    ("eye.fill", "Зрение"),
    ("figure.run", "Бег"),
    ("dumbbell.fill", "Тренировка"),
    ("sportscourt.fill", "Спортплощадка"),
    ("ticket.fill", "Билеты"),
    ("film.fill", "Кино"),
    ("music.note", "Музыка"),
    ("gamecontroller.fill", "Игры"),
    ("book.fill", "Книги"),
    ("graduationcap.fill", "Образование"),
    ("tshirt.fill", "Одежда"),
    ("shoe.fill", "Обувь"),
    ("gift.fill", "Подарки"),
    ("pawprint.fill", "Питомцы"),
    ("camera.fill", "Фото"),
    ("iphone", "Телефон"),
    ("laptopcomputer", "Ноутбук"),
    ("antenna.radiowaves.left.and.right", "Связь"),
    ("repeat.circle.fill", "Подписки"),
    ("shippingbox.fill", "Посылки"),
    ("briefcase.fill", "Работа"),
    ("creditcard.fill", "Карта"),
    ("banknote.fill", "Наличные"),
  ]

  var body: some View {
    ScrollView {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 54), spacing: 10)], spacing: 10) {
        ForEach(Self.catalog, id: \.symbol) { item in
          let selected = item.symbol == selection
          Button {
            selection = item.symbol
            dismiss()
          } label: {
            Image(systemName: item.symbol)
              .symbolRenderingMode(.monochrome)
              .font(.system(size: 21, weight: .medium))
              .foregroundStyle(selected ? AppPalette.accent : .primary)
              .frame(maxWidth: .infinity, minHeight: 52)
              .background(
                selected
                  ? AppPalette.accent.opacity(0.16)
                  : Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 14))
          }
          .buttonStyle(.plain)
          .accessibilityLabel(item.name)
          .accessibilityAddTraits(selected ? .isSelected : [])
          .accessibilityIdentifier("category.icon.\(item.symbol)")
        }
      }
      .padding(16)
    }
    .background(Color(uiColor: .systemGroupedBackground))
    .navigationTitle("Выберите иконку")
    .navigationBarTitleDisplayMode(.inline)
  }
}
