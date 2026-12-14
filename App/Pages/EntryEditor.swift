import MoneyLogCore
import SwiftUI

import struct MoneyLogCore.Category

struct EntryEditor: View {
  @EnvironmentObject var model: AppModel
  @Environment(\.dismiss) var dismiss
  let draft: EntryDraft
  let saved: (String) -> Void
  @State private var expression: String
  @State private var date: Date
  @State private var note: String
  @State private var showDate: Bool
  @State private var showCategory = false
  @State private var deleteConfirmation = false
  @State private var completed = false
  @State private var validation: String?
  @FocusState private var focused: Bool
  private var categories: [Category] {
    (model.snapshot ?? draft.snapshot).ledger.ranked(draft.kind)
  }
  init(draft: EntryDraft, saved: @escaping (String) -> Void = { _ in }) {
    self.draft = draft
    self.saved = saved
    _expression = State(
      initialValue: draft.existing.map { NSDecimalNumber(decimal: $0.amount).stringValue } ?? "")
    _date = State(initialValue: draft.date)
    _note = State(initialValue: draft.existing?.note ?? "")
    _showDate = State(initialValue: draft.askDate)
  }
  var body: some View {
    NavigationStack {
      VStack(spacing: 8) {
        TextField("Сумма", text: $expression).keyboardType(.decimalPad)
          .font(AppTypography.font(.largeTitle)).padding(.horizontal).focused($focused)
          .accessibilityIdentifier("amount")
        if let amount = try? Money.amount(expression, currency: draft.snapshot.ledger.currency) {
          Text(Money.text(amount, currency: draft.snapshot.ledger.currency)).foregroundStyle(
            .secondary)
        }
        if let validation {
          Text(validation).foregroundStyle(.red).font(AppTypography.font(.caption))
        }
        HStack {
          ForEach(["+", "−", "×", "÷"], id: \.self) { op in
            Button(op) { expression += " \(op) " }.frame(maxWidth: .infinity).buttonStyle(.bordered)
          }
        }.padding(.horizontal)
        HStack {
          Button(Day(date).formatted()) {
            focused = false
            showDate = true
          }
          TextField("Заметка", text: $note).textFieldStyle(.roundedBorder)
        }.padding(.horizontal)
        ScrollView {
          LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
            ForEach(categories) { category in
              Button {
                save(category)
              } label: {
                VStack {
                  Image(systemName: category.symbol).font(.title).foregroundStyle(
                    Color(hex: category.color))
                  Text(category.name).font(AppTypography.font(.caption))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)
                }.frame(maxWidth: .infinity, minHeight: 76).padding(4)
                  .background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 16))
              }.accessibilityIdentifier("category.\(category.id)")
            }
            Button {
              showCategory = true
            } label: {
              Label("Своя категория", systemImage: "plus.circle")
                .font(AppTypography.font(.caption)).frame(
                  minHeight: 76)
            }
            .accessibilityIdentifier("category.add")
          }.padding()
        }.scrollDismissesKeyboard(.never)
      }
      .background(Color(uiColor: .systemGroupedBackground))
      .navigationTitle(draft.kind.singular).navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
        if let existing = draft.existing,
          let category = draft.snapshot.ledger.categories[existing.categoryID]
        {
          ToolbarItem(placement: .confirmationAction) { Button("Готово") { save(category) } }
          ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Готово") { save(category) }
          }
          ToolbarItem(placement: .bottomBar) {
            Button("Удалить", role: .destructive) { deleteConfirmation = true }
          }
        }
      }
      .onAppear { focused = !draft.askDate }
      .sheet(isPresented: $showDate, onDismiss: { focused = true }) {
        NavigationStack {
          DatePicker("Дата операции", selection: $date, displayedComponents: .date)
            .datePickerStyle(.graphical).padding()
            .toolbar { Button("Продолжить") { showDate = false } }
        }.presentationDetents([.medium, .large])
      }
      .sheet(isPresented: $showCategory) {
        CategoryEditor(
          kind: draft.kind,
          recordTitle: recordTitle,
          record: recordTitle == nil ? nil : { save($0, creating: true) }
        ) { category in
          let generation = model.snapshot?.generation ?? draft.snapshot.generation
          if model.perform({ try $0.saveCategory(category, generation: generation) }) {
            showCategory = false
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
  private var recordTitle: String? {
    guard let amount = try? Money.amount(expression, currency: draft.snapshot.ledger.currency)
    else { return nil }
    return "Создать и записать " + Money.text(amount, currency: draft.snapshot.ledger.currency)
  }

  func save(_ category: Category, creating: Bool = false) {
    guard !completed else { return }
    do { _ = try Money.amount(expression, currency: draft.snapshot.ledger.currency) } catch {
      validation = error.localizedDescription
      return
    }
    if model.perform({
      try $0.save(
        id: draft.id, expression: expression, category: category, day: Day(date), note: note,
        generation: draft.snapshot.generation, creatingCategory: creating,
        editing: draft.existing != nil)
    }) {
      completed = true
      showCategory = false
      saved(draft.id)
      dismiss()
    }
  }
}
