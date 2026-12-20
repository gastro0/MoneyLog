import Foundation

public enum RingIconLayout {
  public static let innerRadiusRatio: CGFloat = 0.72
  public static let angularInset: CGFloat = 3
  public static let iconSize: CGFloat = 16

  public static func outerRadiusRatio(selected: Bool) -> CGFloat {
    selected ? 1 : 0.96
  }

  public struct Placement: Identifiable {
    public let slice: RingSlice
    public let center: CGPoint
    public var id: String { slice.id }
  }

  public static func placements(
    for slices: [RingSlice], in plot: CGRect, selectedID: String? = nil
  ) -> [Placement] {
    let plotRadius = min(plot.size.width, plot.size.height) / 2
    let midX = plot.origin.x + plot.size.width / 2
    let midY = plot.origin.y + plot.size.height / 2
    // SectorMark measures the inner ratio from the sector's outer radius.
    let middleRadiusRatio = (1 + innerRadiusRatio) / 2
    let normalOuterRadius = plotRadius * outerRadiusRatio(selected: false)
    let normalMiddleRadius = normalOuterRadius * middleRadiusRatio
    // Fit the icon's enclosing circle, including padding, at any rotation of the sector.
    let requiredRadius = iconSize / CGFloat(2).squareRoot() + 2
    guard normalOuterRadius - normalMiddleRadius >= requiredRadius else { return [] }

    var start: CGFloat = 0
    return slices.compactMap { slice in
      let fraction = CGFloat(NSDecimalNumber(decimal: slice.fraction).doubleValue)
      defer { start += fraction }
      guard slice.categoryID != nil, fraction > 0 else { return nil }
      let distanceToEdge = normalMiddleRadius * sin(min(.pi / 2, fraction * .pi))
      guard distanceToEdge >= requiredRadius + angularInset else { return nil }

      let angle = (start + fraction / 2) * 2 * .pi
      let outerRadius = plotRadius * outerRadiusRatio(selected: slice.id == selectedID)
      let radius = outerRadius * middleRadiusRatio
      return Placement(
        slice: slice,
        center: CGPoint(x: midX + radius * sin(angle), y: midY - radius * cos(angle)))
    }
  }
}
