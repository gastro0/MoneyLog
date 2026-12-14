import Charts
import MoneyLogCore
import SwiftUI
import UIKit

struct Dashboard: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: HistorySnapshot
  @Binding var period: Period
  let openCategory: (String) -> Void
  @State private var kind = EntryKind.expense
  @State private var bars = false
  @State private var selectedAngle: Double?
  @State private var suppressTapUntil = Date.distantPast
  let lastID: String?
  let openEntry: (EntryDraft) -> Void
  let reportChartFrame: (CGRect) -> Void

  var body: some View {
    let totals = Totals(snapshot.ledger, period: period)
    let rows = totals.categories(kind)
    let slices = totals.ringSlices(kind)
    let selected = selectedSlice(in: slices)

    ScrollView {
      VStack(spacing: 18) {
        PeriodControl(period: $period, latestDay: snapshot.ledger.latestNavigableDay())
        VStack(alignment: .leading, spacing: 16) {
          HStack {
            if bars {
              Button("\(kind.plural) по категориям") { switchKind() }
                .font(AppTypography.font(.headline))
                .accessibilityIdentifier("dashboard.bars.toggle")
            } else {
              Text("\(kind.plural) по категориям")
                .font(AppTypography.font(.headline))
            }
            Spacer()
            Image(systemName: bars ? "chart.bar.xaxis" : "chart.donut.fill")
              .foregroundStyle(Color(hex: "019563"))
          }
          if bars {
            Chart(rows) { row in
              BarMark(
                x: .value("Сумма", NSDecimalNumber(decimal: row.amount).doubleValue),
                y: .value("Категория", row.category.name)
              )
              .foregroundStyle(Color(hex: row.category.color))
            }
            .frame(height: max(100, CGFloat(rows.count) * 44))
            .accessibilityIdentifier("dashboard.bars")
          } else {
            ring(
              slices: slices, selected: selected,
              total: kind == .expense ? totals.expense : totals.income)
          }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(
          Color(uiColor: .secondarySystemGroupedBackground),
          in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .padding(.horizontal, 16)
        .background {
          GeometryReader { geometry in
            Color.clear
              .onAppear { reportChartFrame(geometry.frame(in: .global)) }
              .onChange(of: geometry.frame(in: .global)) { _, frame in
                reportChartFrame(frame)
              }
          }
        }
        .simultaneousGesture(
          DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { value in
              if isHorizontal(value) { suppressTapUntil = Date().addingTimeInterval(0.3) }
            }
            .onEnded { value in
              guard isHorizontal(value), abs(value.translation.width) > 75 else { return }
              moveChartMonth(value.translation.width < 0 ? 1 : -1)
            })

        if rows.isEmpty {
          Text(period.emptyMessage(for: kind))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
        } else {
          VStack(spacing: 8) {
            ForEach(rows) { row in
              Button {
                if Date() >= suppressTapUntil { openCategory(row.id) }
              } label: {
                HStack(spacing: 12) {
                  Image(systemName: row.category.symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color(hex: row.category.color))
                    .frame(width: 42, height: 42)
                    .background(
                      Color(hex: row.category.color).opacity(0.12),
                      in: RoundedRectangle(cornerRadius: 14))
                  Text(row.category.name)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                  VStack(alignment: .trailing, spacing: 2) {
                    Text(Money.text(row.amount, currency: snapshot.ledger.currency))
                      .font(AppTypography.font(.subheadline))
                      .foregroundStyle(.primary)
                    Text(row.fraction.formatted(.percent.precision(.fractionLength(0))))
                      .font(AppTypography.font(.caption))
                      .foregroundStyle(.secondary)
                  }
                }
                .padding(12)
                .background(
                  Color(uiColor: .secondarySystemGroupedBackground),
                  in: RoundedRectangle(cornerRadius: 19, style: .continuous))
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("dashboard.category.\(row.id)")
            }
          }
          .padding(.horizontal, 16)
          .simultaneousGesture(
            DragGesture(minimumDistance: 12).onChanged { value in
              if isHorizontal(value) { suppressTapUntil = Date().addingTimeInterval(0.3) }
            })
        }
        if let lastID, let entry = snapshot.ledger.entries[lastID], !entry.isDeleted {
          Button("Изменить последнюю запись") {
            openEntry(EntryDraft(snapshot: snapshot, entry: entry))
          }
          .padding()
        }
      }
      .padding(.bottom, 12)
    }
    .background(Color(uiColor: .systemGroupedBackground))
    .navigationTitle("MoneyLog")
    .toolbar {
      Button {
        bars.toggle()
        selectedAngle = nil
      } label: {
        Image(systemName: bars ? "chart.donut" : "chart.bar.xaxis")
      }
      .accessibilityLabel(bars ? "Показать кольцо" : "Показать полосы")
    }
    .onChange(of: kind) { _, _ in selectedAngle = nil }
    .onChange(of: period) { _, _ in selectedAngle = nil }
    .onChange(of: snapshot) { _, _ in selectedAngle = nil }
    .safeAreaInset(edge: .bottom) {
      HStack {
        ForEach(EntryKind.allCases) { type in
          ActionButton(kind: type) {
            openEntry(EntryDraft(snapshot: snapshot, kind: type, period: period))
          }
        }
      }.padding()
    }
  }

  private func ring(slices: [RingSlice], selected: RingSlice?, total: Decimal) -> some View {
    ZStack {
      if slices.isEmpty {
        Circle()
          .stroke(Color(hex: "019563").opacity(0.13), lineWidth: 32)
          .padding(14)
      } else {
        Chart(slices) { slice in
          SectorMark(
            angle: .value("Сумма", NSDecimalNumber(decimal: slice.amount).doubleValue),
            innerRadius: .ratio(0.72),
            outerRadius: .ratio(selected?.id == slice.id ? 1 : 0.96),
            angularInset: 3
          )
          .cornerRadius(7)
          .foregroundStyle(Color(hex: slice.color))
        }
        .chartLegend(.hidden)
        .chartOverlay { proxy in
          GeometryReader { geometry in
            ChartSelectionSurface(
              select: { location in
                guard let plotAnchor = proxy.plotFrame else { return }
                let plot = geometry[plotAnchor]
                guard plot.contains(location) else { return }
                let point = CGPoint(x: location.x - plot.minX, y: location.y - plot.minY)
                selectedAngle = proxy.value(atAngle: proxy.angle(at: point), as: Double.self)
              },
              clear: { selectedAngle = nil }
            )
          }
        }
        .animation(
          reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82),
          value: selected?.id
        )
        .sensoryFeedback(.selection, trigger: selected?.id)
        .accessibilityIdentifier("dashboard.ring")
      }
      Button(action: switchKind) {
        VStack(spacing: 5) {
          Text(kind.plural)
            .font(AppTypography.font(.caption))
            .foregroundStyle(.secondary)
          Text(Money.text(selected?.amount ?? total, currency: snapshot.ledger.currency))
            .font(AppTypography.font(.title2))
            .foregroundStyle(.primary)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .contentTransition(.numericText())
          if let selected {
            Text(
              "\(selected.name) · \(selected.fraction.formatted(.percent.precision(.fractionLength(0))))"
            )
            .font(AppTypography.font(.caption2))
            .foregroundStyle(Color(hex: selected.color))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
          }
          Image(systemName: "arrow.left.arrow.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color(hex: "019563"))
        }
        .frame(width: 145, height: 145)
        .contentShape(Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Показать \(kind == .expense ? "доходы" : "расходы")")
      .accessibilityValue(Money.text(selected?.amount ?? total, currency: snapshot.ledger.currency))
      .accessibilityIdentifier("dashboard.ring.toggle")
    }
    .frame(width: 244, height: 244)
    .frame(maxWidth: .infinity)
  }

  private func selectedSlice(in slices: [RingSlice]) -> RingSlice? {
    guard let selectedAngle else { return nil }
    var upperBound = 0.0
    for slice in slices {
      upperBound += NSDecimalNumber(decimal: slice.amount).doubleValue
      if selectedAngle <= upperBound { return slice }
    }
    return nil
  }

  private func switchKind() {
    guard Date() >= suppressTapUntil else { return }
    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
      kind = kind == .expense ? .income : .expense
    }
  }

  private func isHorizontal(_ value: DragGesture.Value) -> Bool {
    abs(value.translation.width) > abs(value.translation.height) * 1.5
  }

  private func moveChartMonth(_ step: Int) {
    let month = Period(.month, anchor: period.anchor)
    if step > 0 && !month.canAdvance(through: snapshot.ledger.latestNavigableDay()) { return }
    let next = month.shifted(step)
    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
      period = next
    }
  }
}

private struct ChartSelectionSurface: UIViewRepresentable {
  let select: (CGPoint) -> Void
  let clear: () -> Void

  func makeCoordinator() -> Coordinator { Coordinator(select: select, clear: clear) }

  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    view.backgroundColor = .clear
    let hold = UILongPressGestureRecognizer(
      target: context.coordinator, action: #selector(Coordinator.hold(_:)))
    hold.minimumPressDuration = 0.3
    hold.cancelsTouchesInView = false
    hold.delegate = context.coordinator
    view.addGestureRecognizer(hold)
    return view
  }

  func updateUIView(_ view: UIView, context: Context) {
    context.coordinator.select = select
    context.coordinator.clear = clear
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    var select: (CGPoint) -> Void
    var clear: () -> Void

    init(select: @escaping (CGPoint) -> Void, clear: @escaping () -> Void) {
      self.select = select
      self.clear = clear
    }

    @objc func hold(_ gesture: UILongPressGestureRecognizer) {
      switch gesture.state {
      case .began, .changed:
        select(gesture.location(in: gesture.view))
      case .ended, .cancelled, .failed:
        clear()
      default:
        break
      }
    }

    func gestureRecognizer(
      _ gestureRecognizer: UIGestureRecognizer,
      shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool { true }
  }
}
