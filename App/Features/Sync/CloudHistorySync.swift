import CloudKit

import MoneyLogCore

@MainActor
final class CloudHistorySync {
  private let container = CKContainer.default()
  private var cloud: CKDatabase { container.privateCloudDatabase }
  private let recordID = CKRecord.ID(recordName: "MoneyLogHistory")
  private var syncing = false
  private var subscribed = false
  private var cachedRemote: HistorySnapshot?
  private var cachedTag: String?
  private var retryAfter = Date.distantPast

  func sync(repository: LedgerRepository, update: (String, HistorySnapshot?) -> Void) async {
    guard !syncing, Date() >= retryAfter else { return }
    syncing = true
    defer { syncing = false }
    do {
      let account = try await container.userRecordID().recordName
      guard try repository.bindCloudAccount(account) else {
        update(
          "Apple ID изменился. Для этой истории синхронизация приостановлена. Можно сохранить её в файл.",
          nil)
        return
      }
      await subscribe()
      for _ in 0..<4 {
        let (record, remote) = try await fetch()
        guard let outgoing = try repository.prepareSync(remote: remote) else {
          update(remote == nil ? "Выберите валюту" : "Выберите общую историю в настройках", remote)
          return
        }
        if remote == outgoing {
          try repository.acknowledgeSync(outgoing)
          update("Синхронизировано с iCloud", nil)
          return
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try JSONEncoder().encode(outgoing).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        record["history"] = CKAsset(fileURL: file)
        do {
          let result = try await cloud.modifyRecords(
            saving: [record], deleting: [],
            savePolicy: .ifServerRecordUnchanged, atomically: true)
          guard let saved = result.saveResults[recordID] else { throw LedgerError.invalidFile }
          let savedRecord = try saved.get()
          cachedTag = savedRecord.recordChangeTag
          cachedRemote = outgoing
          try repository.acknowledgeSync(outgoing)
          update("Синхронизировано с iCloud", nil)
          if repository.local?.snapshot == outgoing { return }
        } catch let error as CKError where error.code == .serverRecordChanged { continue }
      }
      update("Изменения ожидают синхронизации", nil)
    } catch {
      if let cloudError = error as? CKError {
        let delay = cloudError.userInfo[CKErrorRetryAfterKey] as? TimeInterval ?? 30
        retryAfter = Date().addingTimeInterval(delay)
        if cloudError.code == .quotaExceeded {
          update("Хранилище iCloud заполнено. Изменения сохранены на iPhone.", nil)
          return
        }
      }
      update("Данные на iPhone. iCloud временно недоступен.", nil)
    }
  }

  private func fetch() async throws -> (CKRecord, HistorySnapshot?) {
    do {
      let results = try await cloud.records(for: [recordID], desiredKeys: [])
      guard let result = results[recordID] else { throw LedgerError.invalidFile }
      let header = try result.get()
      if let cachedRemote, let cachedTag, header.recordChangeTag == cachedTag {
        return (header, cachedRemote)
      }
      let record = try await cloud.record(for: recordID)
      guard let asset = record["history"] as? CKAsset, let url = asset.fileURL else {
        throw LedgerError.invalidFile
      }
      let remote = try JSONDecoder().decode(HistorySnapshot.self, from: Data(contentsOf: url))
      try remote.validate()
      cachedTag = record.recordChangeTag
      cachedRemote = remote
      return (record, remote)
    } catch let error as CKError where error.code == .unknownItem {
      cachedRemote = nil
      cachedTag = nil
      return (CKRecord(recordType: "MoneyLogHistory", recordID: recordID), nil)
    }
  }

  private func subscribe() async {
    guard !subscribed else { return }
    let subscription = CKQuerySubscription(
      recordType: "MoneyLogHistory", predicate: NSPredicate(value: true),
      subscriptionID: "MoneyLogChanges", options: [.firesOnRecordCreation, .firesOnRecordUpdate])
    let notification = CKSubscription.NotificationInfo()
    notification.shouldSendContentAvailable = true
    subscription.notificationInfo = notification
    do {
      _ = try await cloud.save(subscription)
      subscribed = true
    } catch {
      // Foreground polling remains available and registration is retried.
    }
  }
}
