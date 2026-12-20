import Charts
import MoneyLogCore
import SwiftUI
import UIKit

struct Dashboard: View {
  @Environment(\.tapIntent) private var tapIntent
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: HistorySnapshot
  @Binding var period: Period
  let openCategory: (String) -> Void
  @State private var kind = EntryKind.expense
  @State private var selectedAngle: Double?
  let lastID: String?
  let openEntry: (EntryDraft) -> Void
  let reportChartFrame: (CGRect) -> Void

  private let categoryIconSize: CGFloat = 42
  private let categoryCardPadding: CGFloat = 12

  var body: some View {
    let totals = Totals(snapshot.ledger, period: period)
    let rows = totals.categories(kind)
    let slices = totals.ringSlices(kind)
    let selected = selectedSlice(in: slices)

    ScrollView {
      VStack(spacing: 18) {
        PeriodControl(period: $period, latestDay: snapshot.ledger.latestNavigableDay())
        VStack(alignment: .leading, spacing: 16) {
          Text("\(kind.plural) по категориям")
            .font(AppTypography.font(.headline))
          ring(
            slices: slices, selected: selected,
            total: kind == .expense ? totals.expense : totals.income)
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
        .scrollFriendlySwipe(
          onChanged: { _ in tapIntent.rejectSwipe() },
          onEnded: { value in
            tapIntent.rejectSwipe()
            guard abs(value.translation.width) > 75 else { return }
            moveChartPeriod(value.translation.width < 0 ? 1 : -1)
          },
          onVerticalScroll: {
            tapIntent.rejectSwipe()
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
                if tapIntent.allowsActivation { openCategory(row.id) }
              } label: {
                HStack(spacing: 12) {
                  Image(systemName: row.category.symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color(hex: row.category.color))
                    .frame(width: categoryIconSize, height: categoryIconSize)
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
                .padding(categoryCardPadding)
                .background(
                  Color(uiColor: .secondarySystemGroupedBackground),
                  in: RoundedRectangle(cornerRadius: 19, style: .continuous))
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("dashboard.category.\(row.id)")
            }
          }
          .padding(.horizontal, 16)
          .scrollFriendlySwipe(
            shouldBegin: { _ in false },
            onVerticalScroll: { tapIntent.rejectSwipe() })
        }
        if let lastID, let entry = snapshot.ledger.entries[lastID], !entry.isDeleted {
          Button("Изменить последнюю запись") {
            guard tapIntent.allowsActivation else { return }
            openEntry(EntryDraft(snapshot: snapshot, entry: entry))
          }
          .padding()
        }
      }
      .padding(.bottom, 12)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .accessibilityIdentifier("dashboard.scroll")
    .background(Color(uiColor: .systemGroupedBackground))
    .navigationTitle("MoneyLog")
    .onChange(of: kind) { _, _ in selectedAngle = nil }
    .onChange(of: period) { _, _ in selectedAngle = nil }
    .onChange(of: snapshot) { _, _ in selectedAngle = nil }
    .safeAreaInset(edge: .bottom) {
      HStack {
        ForEach(EntryKind.allCases) { type in
          ActionButton(kind: type, height: categoryIconSize + 2 * categoryCardPadding) {
            openEntry(EntryDraft(snapshot: snapshot, kind: type))
          }
        }
      }
      .padding()
      .padding(.bottom, 12)
    }
  }

  private func ring(slices: [RingSlice], selected: RingSlice?, total: Decimal) -> some View {
    ZStack {
      if slices.isEmpty {
        Circle()
          .stroke(AppPalette.accent.opacity(0.13), lineWidth: 32)
          .padding(14)
      } else {
        Chart(slices) { slice in
          SectorMark(
            angle: .value("Сумма", NSDecimalNumber(decimal: slice.amount).doubleValue),
            innerRadius: .ratio(RingIconLayout.innerRadiusRatio),
            outerRadius: .ratio(
              RingIconLayout.outerRadiusRatio(selected: selected?.id == slice.id)),
            angularInset: RingIconLayout.angularInset
          )
          .cornerRadius(7)
          .foregroundStyle(Color(hex: slice.color))
        }
        .chartLegend(.hidden)
        .chartOverlay { proxy in
          GeometryReader { geometry in
            if let plotAnchor = proxy.plotFrame {
              let plot = geometry[plotAnchor]
              ZStack {
                if kind == .expense {
                  ringIcons(slices: slices, in: plot, selectedID: selected?.id)
                }
                ChartSelectionSurface(
                  plotFrame: plot,
                  select: { location in
                    guard plot.contains(location) else { return }
                    let point = CGPoint(x: location.x - plot.minX, y: location.y - plot.minY)
                    selectedAngle = proxy.value(atAngle: proxy.angle(at: point), as: Double.self)
                  },
                  clear: { selectedAngle = nil }
                )
              }
            }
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
            .foregroundStyle(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
          }
          Image(systemName: "arrow.left.arrow.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(AppPalette.accent)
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

  private func ringIcons(slices: [RingSlice], in plot: CGRect, selectedID: String?) -> some View {
    ForEach(RingIconLayout.placements(for: slices, in: plot, selectedID: selectedID)) { icon in
      if let id = icon.slice.categoryID, let category = snapshot.ledger.categories[id],
        let image = UIImage(systemName: category.symbol)
      {
        Image(uiImage: image)
          .renderingMode(.template)
          .resizable()
          .scaledToFit()
          .frame(width: RingIconLayout.iconSize, height: RingIconLayout.iconSize)
          .foregroundStyle(ringIconColor(on: icon.slice.color))
          .position(icon.center)
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private func ringIconColor(on hex: String) -> Color {
    let fill = UIColor(Color(hex: hex))
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    guard fill.getRed(&red, green: &green, blue: &blue, alpha: nil) else { return .white }
    func linear(_ channel: CGFloat) -> CGFloat {
      channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
    let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    return luminance > 0.179 ? .black : .white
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
    guard tapIntent.allowsActivation else { return }
    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
      kind = kind == .expense ? .income : .expense
    }
  }

  private func moveChartPeriod(_ step: Int) {
    let next = period.shifted(step, through: snapshot.ledger.latestNavigableDay())
    guard next != period else { return }
    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
      period = next
    }
  }
}
private struct ChartSelectionSurface: UIViewRepresentable {
  let plotFrame: CGRect
  let select: (CGPoint) -> Void
  let clear: () -> Void

  func makeCoordinator() -> Coordinator { Coordinator(select: select, clear: clear) }

  func makeUIView(context: Context) -> UIView {
    let view = RingHitView()
    view.backgroundColor = .clear
    let hold = ChartHoldGestureRecognizer(
      target: context.coordinator, action: #selector(Coordinator.hold(_:)))
    hold.minimumPressDuration = 0.3
    hold.allowableMovement = .greatestFiniteMagnitude
    hold.cancelsTouchesInView = false
    hold.delegate = context.coordinator
    view.addGestureRecognizer(hold)
    return view
  }

  func updateUIView(_ view: UIView, context: Context) {
    (view as? RingHitView)?.plotFrame = plotFrame
    context.coordinator.select = select
    context.coordinator.clear = clear
  }

  static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
    coordinator.finishInspection()
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    private weak var lockedScrollView: UIScrollView?
    private var scrollWasEnabled = true
    var select: (CGPoint) -> Void
    var clear: () -> Void

    init(select: @escaping (CGPoint) -> Void, clear: @escaping () -> Void) {
      self.select = select
      self.clear = clear
    }

    @objc func hold(_ gesture: UILongPressGestureRecognizer) {
      switch gesture.state {
      case .began:
        var ancestor = gesture.view?.superview
        while let view = ancestor {
          if let scrollView = view as? UIScrollView {
            scrollWasEnabled = scrollView.isScrollEnabled
            lockedScrollView = scrollView
            scrollView.isScrollEnabled = false
            break
          }
          ancestor = view.superview
        }
        select(gesture.location(in: gesture.view))
      case .changed:
        select(gesture.location(in: gesture.view))
      case .ended, .cancelled, .failed:
        finishInspection()
      default:
        break
      }
    }

    func finishInspection() {
      lockedScrollView?.isScrollEnabled = scrollWasEnabled
      lockedScrollView = nil
      clear()
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
      var ancestor = gestureRecognizer.view?.superview
      while let view = ancestor {
        if let scrollView = view as? UIScrollView {
          let state = scrollView.panGestureRecognizer.state
          return state != .began && state != .changed
        }
        ancestor = view.superview
      }
      return true
    }

    func gestureRecognizer(
      _ gestureRecognizer: UIGestureRecognizer,
      shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool { true }
  }
}
private final class RingHitView: UIView {
  var plotFrame: CGRect = .zero

  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
    guard plotFrame.width > 0, plotFrame.height > 0 else { return false }
    let radius = min(plotFrame.width, plotFrame.height) / 2
    let distance = hypot(point.x - plotFrame.midX, point.y - plotFrame.midY)
    return distance >= radius * 0.58 && distance <= radius
  }
}
private final class ChartHoldGestureRecognizer: UILongPressGestureRecognizer {
  private var start: CGPoint = .zero

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    if let touch = touches.first, let view { start = touch.location(in: view) }
    super.touchesBegan(touches, with: event)
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    if let touch = touches.first, let view {
      let point = touch.location(in: view)
      // Movement before recognition belongs to scrolling. Once holding starts,
      // allow inspection in every direction until the finger is released.
      if state == .possible && hypot(point.x - start.x, point.y - start.y) > 10 {
        state = .failed
        return
      }
    }
    super.touchesMoved(touches, with: event)
  }
}
