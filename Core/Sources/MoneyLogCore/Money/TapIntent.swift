public struct TapIntent {
  public private(set) var allowsActivation = true
  private var origin: (x: Double, y: Double)?
  private let toleranceSquared: Double

  public init(tolerance: Double = 8) { toleranceSquared = tolerance * tolerance }

  public mutating func begin(x: Double, y: Double) {
    origin = (x, y)
    allowsActivation = true
  }

  public mutating func move(x: Double, y: Double) {
    guard let origin else { return }
    let dx = x - origin.x
    let dy = y - origin.y
    if dx * dx + dy * dy > toleranceSquared { allowsActivation = false }
  }

  public mutating func end(x: Double, y: Double) {
    move(x: x, y: y)
    origin = nil
  }

  public mutating func cancel() {
    allowsActivation = false
    origin = nil
  }
}
