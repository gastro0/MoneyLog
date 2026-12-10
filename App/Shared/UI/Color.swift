import MoneyLogCore
import SwiftUI

extension Color {
  init(hex: String) {
    let value = Int(hex, radix: 16) ?? 0x667788
    self.init(
      red: Double((value >> 16) & 255) / 255,
      green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
  }
}
