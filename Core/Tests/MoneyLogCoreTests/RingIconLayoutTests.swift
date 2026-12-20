import Foundation
import XCTest

@testable import MoneyLogCore

final class RingIconLayoutTests: XCTestCase {
  private let plot = CGRect(x: 10, y: 30, width: 244, height: 244)

  func testPositionsAtCentersOfSectorsClockwiseFromTop() throws {
    let slices = [slice("first", percent: 25), slice("second", percent: 75)]
    let icons = RingIconLayout.placements(for: slices, in: plot)
    XCTAssertEqual(icons.map(\.id), ["first", "second"])
    let first = try XCTUnwrap(icons.first)
    let second = try XCTUnwrap(icons.last)
    let outerRadius = plot.width / 2 * 0.96
    let innerRadius = outerRadius * 0.72
    let middleRadius = (innerRadius + outerRadius) / 2
    let diagonal = middleRadius / CGFloat(2).squareRoot()
    XCTAssertEqual(first.center.x, plot.midX + diagonal, accuracy: 0.01)
    XCTAssertEqual(first.center.y, plot.midY - diagonal, accuracy: 0.01)
    XCTAssertEqual(second.center.x, plot.midX - diagonal, accuracy: 0.01)
    XCTAssertEqual(second.center.y, plot.midY + diagonal, accuracy: 0.01)
  }

  func testSkipsNarrowAndCombinedSectorsAndAnUndersizedRing() {
    let slices = [
      slice("small", percent: 1), slice("large", percent: 74),
      slice("other", percent: 25, isCategory: false),
    ]
    XCTAssertEqual(RingIconLayout.placements(for: slices, in: plot).map(\.id), ["large"])
    XCTAssertEqual(
      RingIconLayout.placements(for: slices, in: plot, selectedID: "small").map(\.id),
      ["large"])
    let smallPlot = CGRect(x: 0, y: 0, width: 120, height: 120)
    XCTAssertTrue(RingIconLayout.placements(for: slices, in: smallPlot).isEmpty)
    XCTAssertTrue(RingIconLayout.placements(for: [], in: plot).isEmpty)
  }

  func testFitUsesTheWidthOfTheRenderedRing() {
    let plot = CGRect(x: 0, y: 0, width: 210, height: 210)
    let slices = [slice("category", percent: 100)]
    XCTAssertEqual(RingIconLayout.placements(for: slices, in: plot).map(\.id), ["category"])
  }

  func testSelectionKeepsEqualClearanceFromBothEdges() throws {
    let slices = [slice("category", percent: 100)]
    let normal = try XCTUnwrap(RingIconLayout.placements(for: slices, in: plot).first)
    let selected = try XCTUnwrap(
      RingIconLayout.placements(for: slices, in: plot, selectedID: "category").first)
    XCTAssertEqual(selected.center.x, normal.center.x, accuracy: 0.01)
    let normalOuterRadius = plot.width / 2 * 0.96
    let expandedOuterRadius = plot.width / 2
    for (icon, outerRadius) in [(normal, normalOuterRadius), (selected, expandedOuterRadius)] {
      let radius = icon.center.y - plot.midY
      let innerRadius = outerRadius * 0.72
      XCTAssertEqual(radius - innerRadius, outerRadius - radius, accuracy: 0.01)
    }
  }

  private func slice(_ id: String, percent: Int, isCategory: Bool = true) -> RingSlice {
    RingSlice(
      id: id, name: id, amount: Decimal(percent), fraction: Decimal(percent) / 100,
      color: "019563", categoryID: isCategory ? id : nil)
  }
}
