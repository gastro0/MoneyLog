import Charts
import MoneyLogCore
import SwiftUI

struct Dashboard: View {
  let snapshot: HistorySnapshot
  @Binding var period: Period
  let openCategory: (String) -> Void
  @State private var kind = EntryKind.expense
  @State private var bars = false
  let lastID: String?
  let openEntry: (EntryDraft) -> Void
  var body: some View {
    let totals = Totals(snapshot.ledger, period: period)
    let rows = totals.categories(kind)
    ScrollView {
      PeriodControl(period: $period)
      if bars {
        HStack {
          total(.expense, totals.expense)
          total(.income, totals.income)
        }.padding()
        Picker("Тип операций", selection: $kind) {
          ForEach(EntryKind.allCases) { Text($0.plural).tag($0) }
        }.pickerStyle(.segmented).padding(.horizontal)
        Chart(rows) { row in
          BarMark(
            x: .value("Сумма", NSDecimalNumber(decimal: row.amount).doubleValue),
            y: .value("Категория", row.category.name)
          )
          .foregroundStyle(Color(hex: row.category.color))
        }.frame(height: max(80, CGFloat(rows.count) * 44)).padding()
      } else {
        ZStack {
          if rows.isEmpty {
            Circle().stroke(Color.secondary.opacity(0.15), lineWidth: 24).padding(18)
          } else {
            Chart(rows) { row in
              SectorMark(
                angle: .value("Доля", NSDecimalNumber(decimal: row.fraction).doubleValue),
                innerRadius: .ratio(0.82), angularInset: 2
              )
              .foregroundStyle(Color(hex: row.category.color))
            }.padding(6).accessibilityHidden(true)
          }
          VStack(spacing: 20) {
            total(.expense, totals.expense)
            total(.income, totals.income)
          }.padding(45)
        }.frame(height: 310).padding()
      }
      if rows.isEmpty { Text(period.emptyMessage(for: kind)).foregroundStyle(.secondary).padding() }
      ForEach(rows) { row in
        Button {
          openCategory(row.id)
        } label: {
          HStack {
            Image(systemName: row.category.symbol).foregroundStyle(Color(hex: row.category.color))
              .frame(width: 32)
            Text(row.category.name)
            Spacer()
            VStack(alignment: .trailing) {
              Text(Money.text(row.amount, currency: snapshot.ledger.currency))
              Text(
                NSDecimalNumber(decimal: row.fraction * 100).doubleValue.formatted(
                  .number.precision(.fractionLength(0))) + "%"
              )
              .font(.caption).foregroundStyle(.secondary)
            }
          }.padding()
        }.buttonStyle(.plain)
      }
      if let lastID, let entry = snapshot.ledger.entries[lastID], !entry.isDeleted {
        Button("Изменить последнюю запись") {
          openEntry(EntryDraft(snapshot: snapshot, entry: entry))
        }.padding()
      }
    }
    .background(Color(uiColor: .systemGroupedBackground))
    .navigationTitle("MoneyLog")
    .toolbar {
      Button {
        bars.toggle()
      } label: {
        Image(systemName: bars ? "chart.donut" : "chart.bar.xaxis")
      }
      .accessibilityLabel(bars ? "Показать кольцо" : "Показать полосы")
    }
    .safeAreaInset(edge: .bottom) {
      HStack {
        ForEach(EntryKind.allCases) { type in
          ActionButton(title: type.singular, symbol: type == .expense ? "minus" : "plus") {
            openEntry(EntryDraft(snapshot: snapshot, kind: type, period: period))
          }
        }
      }.padding()
    }
  }
  func total(_ type: EntryKind, _ amount: Decimal) -> some View {
    Button {
      if !bars { kind = type }
    } label: {
      VStack(spacing: 3) {
        Text(type.plural).font(.subheadline).foregroundStyle(.secondary)
        Text(Money.text(amount, currency: snapshot.ledger.currency))
          .font(.title2.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
      }.frame(maxWidth: .infinity)
    }.buttonStyle(.plain).accessibilityIdentifier("total.\(type.rawValue)")
  }
}
