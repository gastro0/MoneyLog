import MoneyLogCore
import SwiftUI

struct PeriodControl: View {
  @Binding var period: Period
  let latestDay: Day
  var body: some View {
    VStack {
      HStack {
        Button {
          period = period.shifted(-1)
        } label: {
          Image(systemName: "chevron.left")
        }
        .accessibilityLabel("Предыдущий период")
        Spacer()
        Menu {
          ForEach(PeriodUnit.allCases) { unit in
            Button(unit.rawValue) { period.unit = unit }
          }
        } label: {
          Text(period.title).font(AppTypography.font(.headline))
        }
        Spacer()
        Button {
          period = period.shifted(1)
        } label: {
          Image(systemName: "chevron.right")
        }
        .accessibilityLabel("Следующий период")
        .disabled(!period.canAdvance(through: latestDay))
      }
      if period.unit == .custom {
        DatePicker(
          "С", selection: Binding(get: { period.anchor.date }, set: { period.anchor = Day($0) }),
          in: ...latestDay.date,
          displayedComponents: .date)
        DatePicker(
          "По", selection: Binding(get: { period.end.date }, set: { period.end = Day($0) }),
          in: ...latestDay.date,
          displayedComponents: .date)
      }
    }
    .padding()
    .onChange(of: latestDay) { _, value in period = period.clamped(through: value) }
  }
}
