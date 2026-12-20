import MoneyLogCore
import SwiftUI
import UIKit

import struct MoneyLogCore.Category

struct EntryEditor: View {
  @EnvironmentObject private var model: AppModel
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let draft: EntryDraft
  let saved: (String) -> Void

  @State private var calculator: CalculatorInput
  @State private var date: Date
  @State private var note: String
  @State private var showDate = false
  @State private var showCategories = false
  @State private var showCategoryEditor = false
  @State private var deleteConfirmation = false
  @State private var completed = false
  @State private var validation: String?
  @FocusState private var noteFocused: Bool

  private let accent = Color(hex: "006E49")
  private let keySpacing: CGFloat = 8

  private var currency: String { draft.snapshot.ledger.currency }
  private var categories: [Category] {
    let ledger = (model.snapshot ?? draft.snapshot).ledger
    let active = ledger.ranked(draft.kind)
    if let existing = draft.existing, let category = ledger.categories[existing.categoryID],
      category.isDeleted
    {
      return [category] + active
    }
    return active
  }
  private var validAmount: Decimal? { try? calculator.amount(currency: currency) }
  private var title: String {
    let kind = draft.kind == .expense ? "расход" : "доход"
    return draft.existing == nil ? "Новый \(kind)" : "Изменить \(kind)"
  }

  init(draft: EntryDraft, saved: @escaping (String) -> Void = { _ in }) {
    self.draft = draft
    self.saved = saved
    _calculator = State(
      initialValue: CalculatorInput(
        expression: draft.existing.map { NSDecimalNumber(decimal: $0.amount).stringValue } ?? ""))
    _date = State(initialValue: draft.date)
    _note = State(initialValue: draft.existing?.note ?? "")
  }

  var body: some View {
    NavigationStack {
      GeometryReader { geometry in
        let displayHeight = min(136, max(90, geometry.size.height * 0.18))
        let keyHeight = min(66, max(44, (geometry.size.height - displayHeight - 278) / 5))
        VStack(spacing: 12) {
          amountDisplay.frame(height: displayHeight)
          detailsRow
          Text(validation ?? " ")
            .font(.caption)
            .foregroundStyle(.red)
            .frame(height: 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("calculator.error")
          Spacer(minLength: 0)
          if !noteFocused {
            keypad(width: geometry.size.width - 32, keyHeight: keyHeight)
              .accessibilityIdentifier("calculator.keypad")
          }
          Button("Выбрать категорию") {
            noteFocused = false
            showCategories = true
          }
          .font(.system(.headline, design: .rounded))
          .foregroundStyle(validAmount == nil ? Color.secondary : Color.white)
          .frame(maxWidth: .infinity)
          .frame(height: 56)
          .background(
            validAmount == nil ? Color(uiColor: .tertiarySystemFill) : accent,
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
          )
          .disabled(validAmount == nil)
          .accessibilityIdentifier("entry.chooseCategory")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .background(Color(uiColor: .systemBackground))
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
        if draft.existing != nil {
          ToolbarItem(placement: .bottomBar) {
            Button("Удалить", role: .destructive) { deleteConfirmation = true }
          }
        }
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button("Готово") { noteFocused = false }
        }
      }
      .navigationDestination(isPresented: $showCategories) { categorySelection }
      .sheet(isPresented: $showDate) {
        NavigationStack {
          DatePicker("Дата операции", selection: $date, displayedComponents: .date)
            .datePickerStyle(.graphical)
            .padding()
            .navigationTitle("Дата операции")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Готово") { showDate = false } }
        }
        .presentationDetents([.medium, .large])
      }
      .sheet(isPresented: $showCategoryEditor) {
        CategoryEditor(
          kind: draft.kind, recordTitle: recordTitle,
          record: { save($0, creating: true) }
        ) { category in
          let generation = model.snapshot?.generation ?? draft.snapshot.generation
          if model.perform({ try $0.saveCategory(category, generation: generation) }) {
            showCategoryEditor = false
          }
        }
      }
      .confirmationDialog(
        "Удалить операцию?", isPresented: $deleteConfirmation, titleVisibility: .visible
      ) {
        Button("Удалить", role: .destructive) {
          if model.perform({
            try $0.setDeleted(true, id: draft.id, generation: draft.snapshot.generation)
          }) {
            dismiss()
          }
        }
      }
    }
  }

  private var amountDisplay: some View {
    VStack(alignment: .trailing, spacing: 8) {
      Spacer(minLength: 0)
      Text(calculator.expressionLabel ?? " ")
        .font(.system(.callout, design: .rounded))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityIdentifier("calculator.expression")
      Text(calculator.preview(currency: currency))
        .font(.system(size: 42, weight: .semibold, design: .rounded))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .contentTransition(.numericText())
        .accessibilityIdentifier("calculator.amount")
    }
    .frame(maxWidth: .infinity, alignment: .trailing)
  }

  private var detailsRow: some View {
    HStack(spacing: 14) {
      Button {
        noteFocused = false
        showDate = true
      } label: {
        Label(Day(date).formatted(), systemImage: "calendar")
          .font(.subheadline)
          .lineLimit(1)
          .padding(.horizontal, 12)
          .frame(height: 44)
          .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      }
      .foregroundStyle(.primary)
      .accessibilityIdentifier("entry.date")
      HStack(spacing: 7) {
        Image(systemName: "text.alignleft").foregroundStyle(.secondary)
        TextField("Заметка", text: $note)
          .font(.subheadline)
          .focused($noteFocused)
          .submitLabel(.done)
          .onSubmit { noteFocused = false }
          .accessibilityIdentifier("entry.note")
      }
      .padding(.horizontal, 12)
      .frame(height: 44)
      .background(
        Color(uiColor: .secondarySystemBackground),
        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
  }

  private func keypad(width: CGFloat, keyHeight: CGFloat) -> some View {
    let keyWidth = (width - keySpacing * 3) / 4
    return VStack(spacing: keySpacing) {
      HStack(spacing: keySpacing) {
        Spacer(minLength: 0)
        keyButton("C", width: keyWidth, height: keyHeight)
        keyButton("⌫", width: keyWidth, height: keyHeight)
      }
      .frame(width: width)
      ForEach([["7", "8", "9", "+"], ["4", "5", "6", "−"], ["1", "2", "3", "÷"]], id: \.self) {
        row in
        HStack(spacing: keySpacing) {
          ForEach(row, id: \.self) { key in
            keyButton(key, width: keyWidth, height: keyHeight)
          }
        }
      }
      HStack(spacing: keySpacing) {
        keyButton("0", width: keyWidth * 2 + keySpacing, height: keyHeight)
        keyButton(",", width: keyWidth, height: keyHeight)
        keyButton("×", width: keyWidth, height: keyHeight)
      }
    }
  }

  private func keyButton(_ key: String, width: CGFloat, height: CGFloat) -> some View {
    let fill: Color
    let label: String
    switch key {
    case "C":
      fill = AppPalette.expense
      label = "Очистить"
    case "⌫":
      fill = Color(uiColor: .secondarySystemBackground)
      label = "Удалить символ"
    case "÷", "×", "−", "+":
      fill = Color(hex: colorScheme == .dark ? "3B3B40" : "F1F1F4")
      label = key
    default:
      fill = Color(uiColor: .secondarySystemBackground)
      label = key
    }
    return Button {
      UISelectionFeedbackGenerator().selectionChanged()
      do {
        try withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
          try calculator.press(key, currency: currency)
        }
        validation = nil
      } catch {
        validation = error.localizedDescription
      }
    } label: {
      Group {
        if key == "⌫" { Image(systemName: "delete.left") } else { Text(key) }
      }
      .font(.system(size: 25, weight: .medium, design: .rounded))
      .foregroundStyle(key == "C" ? Color.white : .primary)
      .frame(width: width, height: height)
      .background(fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    .buttonStyle(CalculatorKeyStyle())
    .accessibilityLabel(label)
    .accessibilityIdentifier("calculator.key.\(key)")
  }

  private var categorySelection: some View {
    ScrollView {
      LazyVGrid(
        columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10
      ) {
        ForEach(categories) { category in
          Button {
            save(category)
          } label: {
            categoryTile(
              symbol: category.symbol,
              name: category.name + (category.isDeleted ? " (удалена)" : ""),
              color: Color(hex: category.color))
          }
          .accessibilityIdentifier("category.\(category.id)")
        }
        Button {
          showCategoryEditor = true
        } label: {
          categoryTile(symbol: "plus", name: "Новая категория", color: accent)
        }
        .accessibilityIdentifier("category.add")
      }
      .padding(16)
    }
    .background(Color(uiColor: .systemBackground))
    .navigationTitle("Выберите категорию")
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityIdentifier("entry.categorySelection")
  }

  private func categoryTile(symbol: String, name: String, color: Color) -> some View {
    VStack(spacing: 9) {
      Image(systemName: symbol)
        .font(.system(size: 25, weight: .medium))
        .foregroundStyle(color)
        .frame(height: 32)
      Text(name)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.primary)
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .frame(maxWidth: .infinity)
    }
    .frame(maxWidth: .infinity)
    .frame(height: 104)
    .background(
      Color(uiColor: .secondarySystemBackground),
      in: RoundedRectangle(cornerRadius: 17, style: .continuous)
    )
    .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
  }

  private var recordTitle: String? {
    guard let amount = validAmount else { return nil }
    return "Создать и записать " + Money.text(amount, currency: currency)
  }

  private func save(_ category: Category, creating: Bool = false) {
    guard !completed else { return }
    guard validAmount != nil else {
      validation = LedgerError.invalidAmount.localizedDescription
      showCategories = false
      return
    }
    if model.perform({
      try $0.save(
        id: draft.id, expression: calculator.expression, category: category, day: Day(date),
        note: note, generation: draft.snapshot.generation, creatingCategory: creating,
        editing: draft.existing != nil)
    }) {
      completed = true
      showCategoryEditor = false
      saved(draft.id)
      dismiss()
    }
  }
}
private struct CalculatorKeyStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .opacity(configuration.isPressed ? 0.7 : 1)
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
      .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
  }
}
