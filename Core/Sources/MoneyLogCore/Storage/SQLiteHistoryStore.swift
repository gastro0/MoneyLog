import CSQLite
import Foundation

enum StorageError: LocalizedError {
  case database(String)
  case unsupportedVersion
  case concurrentChange

  var errorDescription: String? {
    switch self {
    case .database(let message): return "Не удалось сохранить историю. \(message)"
    case .unsupportedVersion:
      return "Эта история создана более новой версией MoneyLog. Обновите приложение."
    case .concurrentChange:
      return "История обновилась в другом окне. Откройте приложение заново и повторите изменение."
    }
  }
}

/// One writer transaction includes metadata, categories and entries.
/// Payload columns preserve Decimal values and allow additive model migrations.
final class SQLiteHistoryStore {
  private var database: OpaquePointer?
  private var diskRevision = 0
  private let encoder = JSONEncoder()
  private let decoder = JSONDecoder()
  private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

  init(url: URL, legacyFile: URL?) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
    guard sqlite3_open_v2(url.path, &database, flags, nil) == SQLITE_OK else {
      let error = failure()
      sqlite3_close(database)
      database = nil
      throw error
    }
    do {
      sqlite3_busy_timeout(database, 5000)
      try execute("PRAGMA foreign_keys = ON")
      try execute("PRAGMA journal_mode = WAL")
      try execute("PRAGMA synchronous = FULL")
      let version = Int(try rows("PRAGMA user_version").first?.first ?? "") ?? 0
      guard version <= 1 else { throw StorageError.unsupportedVersion }
      if version == 0 { try createSchema() }
      diskRevision = try revision()
      if try load() == nil, let legacyFile,
        FileManager.default.fileExists(atPath: legacyFile.path)
      {
        let old = try decoder.decode(LocalHistory.self, from: Data(contentsOf: legacyFile))
        guard old.version == 1 else { throw LedgerError.invalidFile }
        try old.snapshot.validate()
        try save(old, previous: nil)
        // Retain the original file so an interrupted migration is recoverable.
      }
      #if os(iOS)
        try FileManager.default.setAttributes(
          [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
          ofItemAtPath: url.deletingLastPathComponent().path
        )
        for path in [url.path, url.path + "-wal", url.path + "-shm"]
        where FileManager.default.fileExists(atPath: path) {
          try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: path
          )
        }
      #endif
    } catch {
      sqlite3_close(database)
      database = nil
      throw error
    }
  }

  deinit { sqlite3_close(database) }

  private func createSchema() throws {
    try transaction {
      try execute(
        """
        CREATE TABLE metadata (
            singleton INTEGER PRIMARY KEY CHECK(singleton = 1),
            revision INTEGER NOT NULL,
            payload TEXT NOT NULL
        )
        """)
      try execute(
        """
        CREATE TABLE categories (
            id TEXT PRIMARY KEY NOT NULL,
            payload TEXT NOT NULL
        )
        """)
      try execute(
        """
        CREATE TABLE entries (
            id TEXT PRIMARY KEY NOT NULL,
            category_id TEXT NOT NULL REFERENCES categories(id),
            day INTEGER NOT NULL,
            deleted INTEGER NOT NULL CHECK(deleted IN (0, 1)),
            amount TEXT NOT NULL,
            payload TEXT NOT NULL
        )
        """)
      try execute("CREATE INDEX entries_day ON entries(deleted, day DESC, id)")
      try execute("CREATE INDEX entries_category_day ON entries(category_id, deleted, day DESC)")
      try execute(
        "CREATE TABLE sync_account (singleton INTEGER PRIMARY KEY CHECK(singleton = 1), owner TEXT NOT NULL)"
      )
      try execute("PRAGMA user_version = 1")
    }
  }

  func load() throws -> LocalHistory? {
    try execute("BEGIN DEFERRED")
    do {
      let currentRevision = try revision()
      guard let payload = try rows("SELECT payload FROM metadata WHERE singleton = 1").first?.first
      else {
        try execute("COMMIT")
        diskRevision = currentRevision
        return nil
      }
      var history = try decode(LocalHistory.self, payload)
      guard history.version == 1 else { throw LedgerError.invalidFile }
      for row in try rows("SELECT payload FROM categories") {
        let category = try decode(Category.self, row[0])
        history.snapshot.ledger.categories[category.id] = category
      }
      for row in try rows("SELECT payload FROM entries") {
        let entry = try decode(Entry.self, row[0])
        history.snapshot.ledger.entries[entry.id] = entry
      }
      try history.snapshot.validate()
      try execute("COMMIT")
      diskRevision = currentRevision
      return history
    } catch {
      try? execute("ROLLBACK")
      throw error
    }
  }

  func save(_ history: LocalHistory, previous: LocalHistory?) throws {
    try history.snapshot.validate()
    try transaction {
      guard try revision() == diskRevision else { throw StorageError.concurrentChange }
      let replace = previous?.snapshot.generation != history.snapshot.generation
      if replace {
        try execute("DELETE FROM entries")
        try execute("DELETE FROM categories")
      }
      let ledger = history.snapshot.ledger
      for category in ledger.categories.values
      where replace || previous?.snapshot.ledger.categories[category.id] != category {
        try execute(
          "INSERT INTO categories(id, payload) VALUES(?, ?) ON CONFLICT(id) DO UPDATE SET payload = excluded.payload",
          [category.id, try encode(category)])
      }
      for entry in ledger.entries.values
      where replace || previous?.snapshot.ledger.entries[entry.id] != entry {
        try execute(
          """
          INSERT INTO entries(id, category_id, day, deleted, amount, payload) VALUES(?, ?, ?, ?, ?, ?)
          ON CONFLICT(id) DO UPDATE SET category_id = excluded.category_id, day = excluded.day,
          deleted = excluded.deleted, amount = excluded.amount, payload = excluded.payload
          """,
          [
            entry.id, entry.categoryID,
            String(entry.day.year * 10000 + entry.day.month * 100 + entry.day.day),
            entry.isDeleted ? "1" : "0", NSDecimalNumber(decimal: entry.amount).stringValue,
            try encode(entry),
          ])
      }
      var metadata = history
      metadata.snapshot.ledger.entries = [:]
      metadata.snapshot.ledger.categories = [:]
      try execute(
        """
        INSERT INTO metadata(singleton, revision, payload) VALUES(1, ?, ?)
        ON CONFLICT(singleton) DO UPDATE SET revision = excluded.revision, payload = excluded.payload
        """, [String(diskRevision + 1), try encode(metadata)])
    }
    diskRevision += 1
  }

  /// Binding is persisted before uploading, including across relaunches.
  func bindCloudAccount(_ owner: String) throws -> Bool {
    var matches = false
    try transaction {
      if let existing = try rows("SELECT owner FROM sync_account WHERE singleton = 1").first?.first
      {
        matches = existing == owner
      } else {
        try execute("INSERT INTO sync_account(singleton, owner) VALUES(1, ?)", [owner])
        matches = true
      }
    }
    return matches
  }

  private func revision() throws -> Int {
    Int(try rows("SELECT revision FROM metadata WHERE singleton = 1").first?.first ?? "0") ?? 0
  }

  private func transaction(_ body: () throws -> Void) throws {
    try execute("BEGIN IMMEDIATE")
    do {
      try body()
      try execute("COMMIT")
    } catch {
      try? execute("ROLLBACK")
      throw error
    }
  }

  private func encode<T: Encodable>(_ value: T) throws -> String {
    String(decoding: try encoder.encode(value), as: UTF8.self)
  }

  private func decode<T: Decodable>(_ type: T.Type, _ value: String) throws -> T {
    try decoder.decode(type, from: Data(value.utf8))
  }

  private func execute(_ sql: String, _ parameters: [String] = []) throws {
    _ = try rows(sql, parameters)
  }

  private func rows(_ sql: String, _ parameters: [String] = []) throws -> [[String]] {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
      throw failure()
    }
    defer { sqlite3_finalize(statement) }
    for (index, value) in parameters.enumerated() {
      guard sqlite3_bind_text(statement, Int32(index + 1), value, -1, transient) == SQLITE_OK else {
        throw failure()
      }
    }
    var result: [[String]] = []
    var status = sqlite3_step(statement)
    while status == SQLITE_ROW {
      result.append(
        (0..<sqlite3_column_count(statement)).map { column in
          guard let text = sqlite3_column_text(statement, column) else { return "" }
          return String(cString: text)
        })
      status = sqlite3_step(statement)
    }
    guard status == SQLITE_DONE else { throw failure() }
    return result
  }

  private func failure() -> StorageError {
    .database(database.map { String(cString: sqlite3_errmsg($0)) } ?? "SQLite недоступна.")
  }
}
