import MoneyLogCore
import SwiftUI

struct ActionButton: View {
  let title: String
  let symbol: String
  let action: () -> Void
  var body: some View {
    if #available(iOS 26, *) {
      Button(action: action) {
        Label(title, systemImage: symbol).frame(maxWidth: .infinity).padding(8)
      }
      .buttonStyle(.glassProminent)
    } else {
      Button(action: action) {
        Label(title, systemImage: symbol).frame(maxWidth: .infinity).padding(8)
      }
      .buttonStyle(.borderedProminent)
    }
  }
}
