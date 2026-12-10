import MoneyLogCore
import SwiftUI
import UniformTypeIdentifiers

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

struct SettingsView: View {
  @EnvironmentObject var model: AppModel
  let snapshot: HistorySnapshot
  @AppStorage("appearance") private var appearance = "Системная"
  @State private var importing = false
  @State private var exporting = false
  @State private var document: BackupDocument?
  @State private var pendingBackup: Backup?
  @State private var confirming = false
  @State private var editing: Category?
  @State private var chosenCloud = true
  @State private var exportOther = true
  @State private var resolving = false
  var body: some View {
    Form {
      Section("Оформление") {
        Picker("Тема", selection: $appearance) {
          ForEach(["Системная", "Светлая", "Тёмная"], id: \.self) { Text($0) }
        }
      }
      Section("История") {
        LabeledContent("Валюта", value: snapshot.ledger.currency)
        Text(model.cloudStatus).font(.footnote)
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
      Section("Категории") {
        ForEach(
          snapshot.ledger.categories.values.sorted {
            ($0.kind.rawValue, $0.order, $0.id) < ($1.kind.rawValue, $1.order, $1.id)
          }
        ) { category in
          Button {
            editing = category
          } label: {
            Label(category.name, systemImage: category.symbol).foregroundStyle(
              Color(hex: category.color))
          }
        }
      }
    }.navigationTitle("Настройки")
      .sheet(item: $editing) { category in
        CategoryEditor(kind: category.kind, existing: category) { changed in
          if model.perform({ try $0.saveCategory(changed, generation: snapshot.generation) }) {
            editing = nil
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
