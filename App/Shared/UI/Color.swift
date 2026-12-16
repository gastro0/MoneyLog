import MoneyLogCore
import SwiftUI
import UIKit

extension Color {
  init(hex: String) {
    let value = Int(hex, radix: 16) ?? 0x667788
    self.init(
      red: Double((value >> 16) & 255) / 255,
      green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
  }
}

enum AppPalette {
  static let brand = Color(hex: "019563")
  static let ink = Color(hex: "006E49")
  static let expense = Color(hex: "A93F34")
  static let accent = Color(
    uiColor: UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 0.44, green: 0.88, blue: 0.67, alpha: 1)
        : UIColor(red: 0, green: 110 / 255, blue: 73 / 255, alpha: 1)
    })
}
