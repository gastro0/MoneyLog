import Foundation

public struct DeletionUndo: Identifiable, Equatable, Sendable {
  public static let lifetime: TimeInterval = 10
  public let id: UUID
  public let entryID: String
  public let generation: UUID
  public let expiresAt: Date

  public init(entryID: String, generation: UUID, now: Date = Date()) {
    id = UUID()
    self.entryID = entryID
    self.generation = generation
    expiresAt = now.addingTimeInterval(Self.lifetime)
  }

  public func canUndo(in generation: UUID, at now: Date = Date()) -> Bool {
    canUndo(in: Set([generation]), at: now)
  }

  public func canUndo(in generations: Set<UUID>, at now: Date = Date()) -> Bool {
    generations.contains(generation) && now < expiresAt
  }
}
