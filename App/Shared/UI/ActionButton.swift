import MoneyLogCore
import SwiftUI

struct ActionButton: View {
  let kind: EntryKind
  let action: () -> Void

  private var color: Color {
    kind == .expense ? Color(hex: "D66152") : Color(hex: "019563")
  }

  var body: some View {
    Button(action: action) {
      Image(systemName: kind == .expense ? "minus" : "plus")
        .font(.system(size: 25, weight: .semibold, design: .rounded))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 68)
        .background(
          LinearGradient(
            colors: [color, color.opacity(0.82)],
            startPoint: .topLeading, endPoint: .bottomTrailing),
          in: Capsule()
        )
        .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1))
        .shadow(color: color.opacity(0.22), radius: 10, y: 5)
    }
    .buttonStyle(AddActionButtonStyle())
    .accessibilityLabel(kind == .expense ? "Добавить расход" : "Добавить доход")
    .accessibilityIdentifier("entry.add.\(kind.rawValue)")
  }
}

private struct AddActionButtonStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
      .opacity(configuration.isPressed ? 0.9 : 1)
      .animation(
        reduceMotion ? .easeOut(duration: 0.1) : .spring(response: 0.3, dampingFraction: 0.75),
        value: configuration.isPressed)
  }
}
