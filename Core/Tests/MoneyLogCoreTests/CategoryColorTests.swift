import Foundation

import XCTest

@testable import MoneyLogCore

final class CategoryColorTests: XCTestCase {
  func testAutomaticColorsAreSaturatedAndVisibleOnLightAndDarkBackgrounds() throws {
    for color in CategoryColorPalette.colors {
      let rgb = try XCTUnwrap(UInt32(color, radix: 16))
      let channels = [Double((rgb >> 16) & 255), Double((rgb >> 8) & 255), Double(rgb & 255)]
        .map { $0 / 255 }
      let maximum = try XCTUnwrap(channels.max())
      let minimum = try XCTUnwrap(channels.min())
      XCTAssertGreaterThan((maximum - minimum) / maximum, 0.5, color)
      let linear = channels.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
      let luminance = linear[0] * 0.2126 + linear[1] * 0.7152 + linear[2] * 0.0722
      XCTAssertGreaterThan(1.05 / (luminance + 0.05), 2, color)
      XCTAssertGreaterThan((luminance + 0.05) / 0.05, 3, color)
    }
  }

  func testColorsDoNotRepeatUntilBothGroupsAreExhausted() {
    XCTAssertGreaterThanOrEqual(CategoryColorPalette.colors.count, 40)
    XCTAssertEqual(Set(CategoryColorPalette.colors).count, CategoryColorPalette.colors.count)
    var used: Set<String> = []
    for index in 0..<CategoryColorPalette.colors.count {
      let color = CategoryColorPalette.random(excluding: used)
      XCTAssertFalse(used.contains(color))
      let expectedGroup =
        index < CategoryColorPalette.brightColors.count
        ? CategoryColorPalette.brightColors : CategoryColorPalette.additionalColors
      XCTAssertTrue(expectedGroup.contains(color))
      used.insert(color)
    }
    XCTAssertTrue(used.contains(CategoryColorPalette.random(excluding: used)))
  }

  func testPreviouslyUsedColorsAreExcludedRegardlessOfLetterCase() throws {
    let expected = try XCTUnwrap(CategoryColorPalette.brightColors.last)
    let used = Set(CategoryColorPalette.colors.filter { $0 != expected }.map { $0.lowercased() })
    XCTAssertEqual(CategoryColorPalette.random(excluding: used), expected)
  }

  func testBothKindsReceiveAutomaticColorsThatSurviveSavingAndEditing() throws {
    for kind in EntryKind.allCases {
      for _ in 0..<100 {
        let category = Category(kind: kind, name: "Новая", symbol: "star.fill")
        XCTAssertTrue(CategoryColorPalette.colors.contains(category.color))
        XCTAssertTrue(category.valid)
        var saved = try JSONDecoder().decode(Category.self, from: JSONEncoder().encode(category))
        saved.name = "Переименована"
        XCTAssertEqual(saved.color, category.color)
      }
    }
  }

  func testExistingColorsArePreservedWhenLoadingHistory() throws {
    for color in ["FFFFFF", "000000", "238666"] {
      let category = Category(kind: .expense, name: "Старая", symbol: "basket.fill", color: color)
      let loaded = try JSONDecoder().decode(Category.self, from: JSONEncoder().encode(category))
      XCTAssertEqual(loaded.color, color)
    }
  }
}
