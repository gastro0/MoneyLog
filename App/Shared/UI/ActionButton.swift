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
      VStack(spacing: 4) {
        Image(systemName: kind == .expense ? "minus" : "plus")
          .font(.system(size: 17, weight: .bold))
          .frame(width: 34, height: 34)
          .background(.white.opacity(0.2), in: Circle())
        Text(kind.singular)
          .font(.headline)
        Text(kind == .expense ? "Записать трату" : "Добавить деньги")
          .font(.caption2.weight(.medium))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
          .opacity(0.9)
      }
      .foregroundStyle(.white)
      .frame(maxWidth: .infinity, minHeight: 76)
      .padding(.horizontal, 12)
      .padding(.vertical, 12)
      .background(
        LinearGradient(
          colors: [color, color.opacity(0.85)],
          startPoint: .topLeading, endPoint: .bottomTrailing),
        in: RoundedRectangle(cornerRadius: 22, style: .continuous)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
          .strokeBorder(.white.opacity(0.24), lineWidth: 1)
      }
      .shadow(color: color.opacity(0.23), radius: 12, y: 6)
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
