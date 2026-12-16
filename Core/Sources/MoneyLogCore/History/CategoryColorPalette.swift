public enum CategoryColorPalette {
  public static let brightColors = [
    "F02424", "F05724", "F08A24", "D9AB21", "B5B51B", "94BC1C",
    "71C41D", "48C81E", "1FCC1F", "1FCC4A", "1EC873", "1EC89D",
    "1DC4C4", "24BDF0", "248AF0", "2457F0", "4141F2", "6131F1",
    "8A24F0", "BD24F0", "F024F0", "F024BD", "F0248A", "F02457",
  ]
  public static let additionalColors = [
    "C75A5A", "C7755A", "C7905A", "C7AC5A", "B4B451", "A1BB54",
    "8ABF56", "73C358", "5AC75A", "58C373", "58C38D", "58C3A8",
    "56BFBF", "5AACC7", "5A90C7", "5A75C7", "5A5AC7", "755AC7",
    "905AC7", "AC5AC7", "C75AC7", "C75AAC", "C75A90", "C75A75",
  ]
  public static let colors = brightColors + additionalColors

  public static func random(excluding usedColors: Set<String> = []) -> String {
    let used = Set(usedColors.map { $0.uppercased() })
    for group in [brightColors, additionalColors] {
      let available = group.filter { !used.contains($0) }
      if let color = available.randomElement() { return color }
    }
    // Repeat only after every available color has been assigned.
    return colors.randomElement()!
  }
}
