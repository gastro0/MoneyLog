public enum SwipeDeleteOutcome: Equatable {
  case close, reveal, delete
}
public struct SwipeDeleteState {
  public private(set) var reveal: Double = 0
  public private(set) var isDragging = false
  public private(set) var isArmed = false
  public private(set) var isDeleting = false
  private var entryRevision: EditStamp?
  private var width: Double = 1
  private var initialReveal: Double = 0
  private let actionWidth: Double

  public init(actionWidth: Double = 88) { self.actionWidth = actionWidth }

  public mutating func begin(rowWidth: Double) {
    guard !isDeleting else { return }
    width = max(1, rowWidth)
    initialReveal = min(reveal, width)
    isDragging = true
    isArmed = false
  }

  public mutating func update(translation: Double) {
    guard isDragging else { return }
    reveal = min(width, max(0, initialReveal - translation))
    isArmed = reveal >= width * 0.66
  }

  public mutating func finish(translation: Double) -> SwipeDeleteOutcome {
    guard isDragging else { return .close }
    update(translation: translation)
    isDragging = false
    if isArmed {
      isArmed = false
      return .delete
    }
    let target = min(actionWidth, width)
    if reveal >= target * 0.4 {
      reveal = target
      return .reveal
    }
    reveal = 0
    return .close
  }

  public mutating func synchronize(with revision: EditStamp) {
    guard entryRevision != revision else { return }
    entryRevision = revision
    cancel()
  }

  public func presentation(for revision: EditStamp) -> Self {
    var current = self
    current.synchronize(with: revision)
    return current
  }

  public mutating func cancel() {
    isDeleting = false
    reveal = 0
    isDragging = false
    isArmed = false
    initialReveal = 0
  }

  public mutating func remove(rowWidth: Double) {
    isDeleting = true
    reveal = max(1, rowWidth)
    isDragging = false
    isArmed = false
  }
}
