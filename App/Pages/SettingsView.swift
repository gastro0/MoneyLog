import MoneyLogCore
import SwiftUI
import UniformTypeIdentifiers

import struct MoneyLogCore.Category

struct BackupDocument: FileDocument {
  static var readableContentTypes: [UTType] { [.json] }
  var data: Data
  init(_ backup: Backup) throws { data = try backup.data() }
  init(configuration: ReadConfiguration) throws {
    guard let data = configuration.file.regularFileContents else { throw LedgerError.invalidFile }
    _ = try Backup.read(data)
    self.data = data
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}
private enum CategoryEditorRoute: Identifiable {
  case add(EntryKind)
  case edit(Category)

  var id: String {
    switch self {
    case .add(let kind): return "add.\(kind.rawValue)"
    case .edit(let category): return "edit.\(category.id)"
    }
  }
}
struct SettingsView: View {
  @Environment(\.tapIntent) private var tapIntent
  @EnvironmentObject var model: AppModel
  let snapshot: HistorySnapshot
  @AppStorage("appearance") private var appearance = AppAppearance.system
  @State private var importing = false
  @State private var exporting = false
  @State private var document: BackupDocument?
  @State private var pendingBackup: Backup?
  @State private var confirming = false
  @State private var categoryEditor: CategoryEditorRoute?
  @State private var categoryToDelete: Category?
  @State private var categoryDeletionGeneration: UUID?
  @State private var confirmingCategoryDeletion = false
  @State private var changingCurrency = false
  @State private var currencySearch = ""
  @State private var chosenCloud = true
  @State private var exportOther = true
  @State private var resolving = false
  @State private var legalDocument: LegalDocument?
  var body: some View {
    Form {
      Section("Оформление") {
        Picker("Тема", selection: $appearance) {
          ForEach(AppAppearance.allCases, id: \.self) { option in
            Text(option.rawValue).tag(option)
          }
        }
      }
      Section("История") {
        LabeledContent("Валюта", value: snapshot.ledger.currency)
        if snapshot.ledger.entries.isEmpty {
          Button("Сменить валюту") {
            currencySearch = ""
            changingCurrency = true
          }
          .accessibilityIdentifier("currency.change")
        }
        Text(model.cloudStatus).font(AppTypography.font(.footnote))
        Button("Синхронизировать") { Task { await model.sync() } }
        Button("Сохранить копию в файл") { export(Backup(snapshot.ledger)) }
        Button("Восстановить из файла") { importing = true }
      }
      if let remote = model.conflict {
        Section("Обнаружена другая история") {
          Picker("Продолжить с историей", selection: $chosenCloud) {
            Text("iCloud · \(remote.ledger.currency)").tag(true)
            Text("Этот iPhone · \(snapshot.ledger.currency)").tag(false)
          }
          Toggle("Сохранить вторую историю в файл", isOn: $exportOther)
          Button("Продолжить") {
            pendingBackup = Backup(chosenCloud ? remote.ledger : snapshot.ledger)
            if exportOther {
              resolving = true
              export(Backup(chosenCloud ? snapshot.ledger : remote.ledger))
            } else {
              confirming = true
            }
          }
        }
      }
      Section("Документы") {
        ForEach(LegalDocument.allCases) { document in
          Button {
            guard tapIntent.allowsActivation else { return }
            legalDocument = document
          } label: {
            Label(document.title, systemImage: document.symbol)
          }
          .accessibilityIdentifier(document.buttonID)
        }
      }
      Section("Категории") {
        Button {
          guard tapIntent.allowsActivation else { return }
          categoryEditor = .add(.expense)
        } label: {
          Label("Добавить категорию расхода", systemImage: "minus.circle.fill")
        }
        .accessibilityIdentifier("category.add.expense")
        Button {
          guard tapIntent.allowsActivation else { return }
          categoryEditor = .add(.income)
        } label: {
          Label("Добавить категорию дохода", systemImage: "plus.circle.fill")
        }
        .accessibilityIdentifier("category.add.income")
        ForEach(
          snapshot.ledger.activeCategories.sorted {
            ($0.kind.rawValue, $0.order, $0.id) < ($1.kind.rawValue, $1.order, $1.id)
          }
        ) { category in
          HStack(spacing: 12) {
            Button {
              guard tapIntent.allowsActivation else { return }
              categoryEditor = .edit(category)
            } label: {
              Label(category.name, systemImage: category.symbol)
                .foregroundStyle(Color(hex: category.color))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.category.\(category.id)")
            Button(role: .destructive) {
              guard tapIntent.allowsActivation else { return }
              categoryToDelete = category
              categoryDeletionGeneration = snapshot.generation
              confirmingCategoryDeletion = true
            } label: {
              Image(systemName: "trash")
                .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Удалить категорию \(category.name)")
            .accessibilityIdentifier("settings.category.delete.\(category.id)")
          }
        }
      }
    }.navigationTitle("Настройки")
      .alert(
        "Удалить категорию?", isPresented: $confirmingCategoryDeletion,
        presenting: categoryToDelete
      ) { category in
        Button("Удалить категорию", role: .destructive) {
          guard let generation = categoryDeletionGeneration else { return }
          _ = model.perform { try $0.deleteCategory(id: category.id, generation: generation) }
          categoryToDelete = nil
        }
        Button("Отмена", role: .cancel) { categoryToDelete = nil }
      } message: { category in
        Text(
          "Категория «\(category.name)» исчезнет из списка для новых операций. Существующие операции и их суммы сохранятся."
        )
      }
      .sheet(item: $legalDocument) { LegalDocumentView(document: $0) }
      .sheet(item: $categoryEditor) { route in
        switch route {
        case .add(let kind):
          CategoryEditor(kind: kind) { changed in
            let generation = model.snapshot?.generation ?? snapshot.generation
            if model.perform({ try $0.saveCategory(changed, generation: generation) }) {
              categoryEditor = nil
            }
          }
        case .edit(let category):
          CategoryEditor(kind: category.kind, existing: category) { changed in
            let generation = model.snapshot?.generation ?? snapshot.generation
            if model.perform({ try $0.saveCategory(changed, generation: generation) }) {
              categoryEditor = nil
            }
          }
        }
      }
      .sheet(isPresented: $changingCurrency) {
        CurrencySelectionView(search: $currencySearch, cancel: { changingCurrency = false }) {
          code in
          let generation = model.snapshot?.generation ?? snapshot.generation
          if model.perform({ try $0.changeCurrency(to: code, generation: generation) }) {
            changingCurrency = false
          }
        }
      }
      .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
        do {
          let url = try result.get()
          let access = url.startAccessingSecurityScopedResource()
          defer { if access { url.stopAccessingSecurityScopedResource() } }
          pendingBackup = try Backup.read(Data(contentsOf: url))
          confirming = true
        } catch { model.error = error.localizedDescription }
      }
      .fileExporter(
        isPresented: $exporting, document: document, contentType: .json,
        defaultFilename: "MoneyLog-backup"
      ) { result in
        switch result {
        case .success:
          if resolving { confirming = true }
        case .failure(let error):
          model.error = error.localizedDescription
          if resolving { pendingBackup = nil }
        }
        resolving = false
      }
      .confirmationDialog(
        "История будет заменена на всех ваших устройствах", isPresented: $confirming,
        titleVisibility: .visible
      ) {
        if let pendingBackup {
          Button("Заменить на историю в \(pendingBackup.ledger.currency)", role: .destructive) {
            _ = model.perform { try $0.restore(pendingBackup, remote: model.conflict) }
            self.pendingBackup = nil
          }
        }
        Button("Отмена", role: .cancel) { pendingBackup = nil }
      }
  }
  func export(_ backup: Backup) {
    do {
      document = try BackupDocument(backup)
      exporting = true
    } catch { model.error = error.localizedDescription }
  }
}
