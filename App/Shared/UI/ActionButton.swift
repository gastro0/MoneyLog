import MoneyLogCore

import SwiftUI

struct ActionButton: View {
  @Environment(\.tapIntent) private var tapIntent
  let kind: EntryKind
  let height: CGFloat
  let action: () -> Void

  private var color: Color {
    kind == .expense ? AppPalette.expense : AppPalette.ink
  }

  var body: some View {
    Button {
      if tapIntent.allowsActivation { action() }
    } label: {
      Image(systemName: kind == .expense ? "minus" : "plus")
        .font(.system(size: 25, weight: .semibold, design: .rounded))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background(
          LinearGradient(
            colors: [color, color.opacity(0.94)],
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
