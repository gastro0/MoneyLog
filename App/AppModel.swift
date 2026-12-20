import MoneyLogCore
import Network
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
  @Published var snapshot: HistorySnapshot?
  @Published var error: String?
  @Published var cloudStatus = "Данные сохраняются на iPhone"
  @Published var conflict: HistorySnapshot?
  @Published var ready = false
  let repository: LedgerRepository?
  private lazy var synchronizer: CloudHistorySync? = { () -> CloudHistorySync? in
    #if DEBUG && !ENABLE_CLOUDKIT_IN_DEBUG
      return nil
    #else
      return CloudHistorySync()
    #endif
  }()
  private let monitor = NWPathMonitor()

  init() {
    do {
      var folder = try FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask,
        appropriateFor: nil, create: true)
      #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing")
          || ProcessInfo.processInfo.arguments.contains("--launch-smoke-test")
        {
          folder = FileManager.default.temporaryDirectory.appendingPathComponent("MoneyLogUITests")
          if ProcessInfo.processInfo.arguments.contains("--reset-history"),
            FileManager.default.fileExists(atPath: folder.path)
          {
            try FileManager.default.removeItem(at: folder)
          }
        }
      #endif
      let openedRepository = try LedgerRepository(
        file: folder.appendingPathComponent("MoneyLog/history.sqlite"))
      #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--seed-chart-scroll"),
          openedRepository.local == nil
        {
          let repository = openedRepository
          try repository.create(currency: "RUB")
          if let state = repository.local?.snapshot {
            for index in 0..<10 {
              if let category = state.ledger.categories["expense.\(index)"] {
                try repository.save(
                  id: UUID().uuidString, expression: "250", category: category,
                  day: Day(), note: "Категория \(index)", generation: state.generation)
              }
            }
          }
        }
        if ProcessInfo.processInfo.arguments.contains("--seed-history"),
          openedRepository.local == nil
        {
          let repository = openedRepository
          try repository.create(currency: "RUB")
          if let state = repository.local?.snapshot,
            let category = state.ledger.categories["expense.1"]
          {
            let previousMonth = Day().adding(.month, -1)
            for index in 1...40 {
              try repository.save(
                id: UUID().uuidString, expression: "250", category: category,
                day: Day(previousMonth.year, previousMonth.month, 15),
                note: "Покупка \(index)", generation: state.generation)
            }
          }
        }
        if ProcessInfo.processInfo.arguments.contains("--seed-history-days"),
          openedRepository.local == nil
        {
          let repository = openedRepository
          try repository.create(currency: "RUB")
          if let state = repository.local?.snapshot,
            let expense = state.ledger.categories["expense.0"],
            let income = state.ledger.categories["income.0"]
          {
            for (index, category, amount, day) in [
              (1, expense, "250", Day()),
              (2, expense, "100", Day()),
              (3, income, "1000", Day()),
              (4, expense, "50", Day().adding(.day, -1)),
            ] {
              try repository.save(
                id: UUID().uuidString, expression: amount, category: category,
                day: day, note: "Запись \(index)", generation: state.generation)
            }
          }
        }
      #endif
      repository = openedRepository
      snapshot = openedRepository.local?.snapshot
    } catch {
      repository = nil
      self.error = error.localizedDescription
    }
    #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
        ready = true
        return
      }
    #endif
    monitor.pathUpdateHandler = { [weak self] path in
      if path.status == .satisfied { Task { @MainActor in await self?.sync() } }
    }
    monitor.start(queue: DispatchQueue(label: "MoneyLog.network"))
    Task {
      await sync()
      ready = true
    }
  }

  func perform(_ action: (LedgerRepository) throws -> Void) -> Bool {
    guard let repository else { return false }
    do {
      try action(repository)
      snapshot = repository.local?.snapshot
      Task { await sync() }
      return true
    } catch {
      self.error = error.localizedDescription
      return false
    }
  }

  func start(currency: String) async {
    if monitor.currentPath.status == .satisfied {
      await sync(allowInitialDownload: true)
    }
    if snapshot == nil {
      _ = perform { try $0.create(currency: currency) }
    }
  }

  func sync(allowInitialDownload: Bool = false) async {
    #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("--ui-testing") { return }
    #endif
    guard let repository, repository.local != nil || allowInitialDownload else { return }
    guard let synchronizer else {
      cloudStatus = "Данные на iPhone. Для iCloud нужна сборка с CloudKit."
      return
    }
    await synchronizer.sync(repository: repository) { [weak self] status, conflict in
      self?.cloudStatus = status
      self?.conflict = conflict
      self?.snapshot = repository.local?.snapshot
    }
    snapshot = repository.local?.snapshot
  }
}
