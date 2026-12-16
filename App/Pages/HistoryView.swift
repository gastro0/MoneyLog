import MoneyLogCore

import SwiftUI

import UIKit

import struct MoneyLogCore.Category

struct HistoryView: View {
  @EnvironmentObject private var model: AppModel
  let snapshot: HistorySnapshot
  @Binding var period: Period
  @Binding var filter: String?
  @Binding var scrollID: String?
  let isActive: Bool
  let openEntry: (EntryDraft) -> Void
  var reportNoticeHeight: (CGFloat) -> Void = { _ in }

  @State private var revealedID: String?
  @State private var undoID: String?

  var body: some View {
    let days = snapshot.ledger.historyDays(in: period, categoryID: filter)
    let items = days.flatMap { day in
      [HistoryItem.day(day)]
        + day.entries.enumerated().map { index, entry in
          HistoryItem.entry(
            entry, first: index == 0, last: index == day.entries.count - 1)
        }
    }
    GeometryReader { geometry in
      VStack(spacing: 0) {
        PeriodControl(period: $period, latestDay: snapshot.ledger.latestNavigableDay())
          .simultaneousGesture(TapGesture().onEnded { revealedID = nil })
        Menu {
          Button("Все категории") {
            revealedID = nil
            filter = nil
          }
          ForEach(snapshot.ledger.categories.values.sorted { $0.name < $1.name }) { category in
            Button(category.name) {
              revealedID = nil
              filter = category.id
            }
          }
        } label: {
          Label(
            filter.flatMap { snapshot.ledger.categories[$0]?.name } ?? "Все категории",
            systemImage: "line.3.horizontal.decrease")
        }
        .simultaneousGesture(TapGesture().onEnded { revealedID = nil })
        .padding(.horizontal, 16)
        .padding(.bottom, 8)

        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(items) { item in
              switch item {
              case .day(let day):
                HistoryDayHeader(summary: day, currency: snapshot.ledger.currency)
                  .onTapGesture { revealedID = nil }
              case .entry(let entry, let first, let last):
                HistoryRow(
                  entry: entry, category: snapshot.ledger.categories[entry.categoryID],
                  currency: snapshot.ledger.currency,
                  edgeStart: geometry.size.width - 56,
                  first: first, last: last,
                  revealedID: $revealedID,
                  edit: { openEntry(EntryDraft(snapshot: snapshot, entry: entry)) },
                  delete: {
                    if model.perform({
                      try $0.setDeleted(true, id: entry.id, generation: snapshot.generation)
                    }) {
                      undoID = entry.id
                    }
                  })
              }
            }
          }
          .padding(.bottom, period.unit != .all || filter != nil ? 88 : 0)
          .scrollTargetLayout()
          .frame(maxWidth: .infinity)
          .scrollFriendlySwipe(
            onChanged: { _ in revealedID = nil },
            onVerticalScroll: { revealedID = nil })
          if days.isEmpty {
            ContentUnavailableView("Записей пока нет", systemImage: "list.bullet")
          }
        }
        .scrollPosition(id: $scrollID, anchor: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("history.scroll")
        .background(
          Color(uiColor: .systemGroupedBackground)
            .contentShape(Rectangle())
            .onTapGesture { revealedID = nil })
      }
    }
    .navigationTitle("История")
    .onChange(of: period) { _, _ in
      revealedID = nil
      scrollID = nil
    }
    .onChange(of: filter) { _, _ in
      revealedID = nil
      scrollID = nil
    }
    .onChange(of: isActive) { _, active in
      if !active { revealedID = nil }
    }
    .onChange(of: snapshot) { _, _ in revealedID = nil }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if let undoID {
        HStack {
          Text("Операция удалена")
          Spacer()
          Button("Отменить") {
            revealedID = nil
            if model.perform({
              try $0.setDeleted(false, id: undoID, generation: snapshot.generation)
            }) {
              self.undoID = nil
            }
          }
        }
        .padding()
        .background(.regularMaterial)
        .background {
          GeometryReader { geometry in
            Color.clear
              .onAppear { reportNoticeHeight(geometry.size.height) }
              .onChange(of: geometry.size.height) { _, value in reportNoticeHeight(value) }
              .onDisappear { reportNoticeHeight(0) }
          }
        }
      }
    }
  }
}
struct HistoryResetButton: View {
  @Environment(\.tapIntent) private var tapIntent
  let reset: () -> Void

  private var button: some View {
    Button("Сбросить") {
      guard tapIntent.allowsActivation else { return }
      reset()
    }
    .font(AppTypography.font(.body))
    .controlSize(.large)
    .buttonBorderShape(.capsule)
    .tint(AppPalette.accent)
    .accessibilityLabel("Сбросить фильтры")
    .accessibilityIdentifier("history.resetFilters")
  }

  var body: some View {
    if #available(iOS 26, *) {
      button.buttonStyle(.glass)
    } else {
      button
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .frame(minHeight: 48)
        .background(.regularMaterial, in: Capsule())
    }
  }
}
private enum HistoryItem: Identifiable {
  case day(HistoryDay)
  case entry(Entry, first: Bool, last: Bool)

  var id: String {
    switch self {
    case .day(let summary):
      let day = summary.day
      return "day.\(day.year).\(day.month).\(day.day)"
    case .entry(let entry, _, _): return entry.id
    }
  }
}
private enum HistoryKindColor {
  static let expense = Color(
    uiColor: UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 0.96, green: 0.57, blue: 0.52, alpha: 1)
        : UIColor(red: 0.66, green: 0.25, blue: 0.20, alpha: 1)
    })
  static let income = Color(
    uiColor: UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(red: 0.44, green: 0.86, blue: 0.65, alpha: 1)
        : UIColor(red: 0, green: 0.43, blue: 0.29, alpha: 1)
    })

  static func forKind(_ kind: EntryKind) -> Color {
    kind == .expense ? expense : income
  }
}
private struct HistoryDayHeader: View {
  let summary: HistoryDay
  let currency: String

  private var countText: String {
    let count = summary.entries.count
    let ending: String
    if (11...14).contains(count % 100) {
      ending = "операций"
    } else {
      switch count % 10 {
      case 1: ending = "операция"
      case 2...4: ending = "операции"
      default: ending = "операций"
      }
    }
    return "\(count) \(ending)"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(summary.day.formatted("EEEE, d MMMM yyyy").capitalized)
        .font(.system(.headline, design: .rounded))
        .accessibilityAddTraits(.isHeader)
      Text(countText)
        .font(.footnote)
        .foregroundStyle(.secondary)
      Text(balanceText)
        .font(.system(.subheadline, design: .rounded))
        .foregroundStyle(balanceColor)
        .accessibilityLabel("Итог дня \(balanceText)")
        .accessibilityIdentifier(
          "history.balance.\(summary.day.year).\(summary.day.month).\(summary.day.day)")
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 20)
    .padding(.top, 20)
    .padding(.bottom, 8)
    .contentShape(Rectangle())
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(
      "history.day.\(summary.day.year).\(summary.day.month).\(summary.day.day)")
  }

  private var balanceText: String {
    let balance = summary.balance
    let sign = balance > 0 ? "+ " : balance < 0 ? "− " : ""
    let magnitude = balance < 0 ? -balance : balance
    return "\(sign)\(Money.text(magnitude, currency: currency))"
  }

  private var balanceColor: Color {
    if summary.balance > 0 { return HistoryKindColor.income }
    if summary.balance < 0 { return HistoryKindColor.expense }
    return .secondary
  }
}
private struct HistoryRow: View {
  @Environment(\.tapIntent) private var tapIntent
  let entry: Entry
  let category: Category?
  let currency: String
  let edgeStart: CGFloat
  let first: Bool
  let last: Bool
  @Binding var revealedID: String?
  let edit: () -> Void
  let delete: () -> Void

  @State private var wasOpenAtDragStart = false

  private var kind: EntryKind { category?.kind ?? .expense }
  private var kindColor: Color { HistoryKindColor.forKind(kind) }

  var body: some View {
    HStack(spacing: 8) {
      Button {
        guard tapIntent.allowsActivation else { return }
        if revealedID != nil {
          revealedID = nil
        } else {
          edit()
        }
      } label: {
        HStack(spacing: 12) {
          RoundedRectangle(cornerRadius: 2)
            .fill(kindColor)
            .frame(width: 3, height: 40)
          Image(systemName: category?.symbol ?? "circle")
            .foregroundStyle(Color(hex: category?.color ?? "888888"))
            .frame(width: 34)
          VStack(alignment: .leading, spacing: 3) {
            Text(category?.name ?? "Операция")
              .font(.system(.body, design: .rounded))
              .foregroundStyle(.primary)
            if !entry.note.isEmpty {
              Text(entry.note)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
          }
          Spacer(minLength: 4)
          VStack(alignment: .trailing, spacing: 3) {
            Text("\(kind == .expense ? "−" : "+")\(Money.text(entry.amount, currency: currency))")
              .font(.system(.subheadline, design: .rounded))
              .monospacedDigit()
              .foregroundStyle(kindColor)
              .lineLimit(1)
              .minimumScaleFactor(0.75)
            Text(kind.singular)
              .font(.caption)
              .foregroundStyle(kindColor)
          }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(
          Color(uiColor: .secondarySystemGroupedBackground),
          in: UnevenRoundedRectangle(
            topLeadingRadius: first ? 17 : 0,
            bottomLeadingRadius: last ? 17 : 0,
            bottomTrailingRadius: last ? 17 : 0,
            topTrailingRadius: first ? 17 : 0,
            style: .continuous)
        )
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("history.entry.\(entry.id)")
      if revealedID == entry.id {
        Button("Удалить", role: .destructive) {
          guard tapIntent.allowsActivation else { return }
          revealedID = nil
          delete()
        }
        .frame(minWidth: 68, minHeight: 44)
        .accessibilityIdentifier("history.delete.\(entry.id)")
      }
    }
    .padding(.horizontal, 16)
    .overlay(alignment: .bottom) {
      if !last {
        Divider().padding(.leading, 72).padding(.trailing, 28)
      }
    }
    .scrollFriendlySwipe(
      shouldBegin: { $0.startLocation.x >= edgeStart },
      onTouch: { wasOpenAtDragStart = revealedID != nil },
      onChanged: { _ in
        revealedID = nil
        tapIntent.rejectSwipe()
      },
      onEnded: { value in
        tapIntent.rejectSwipe()
        let opensDelete = !wasOpenAtDragStart && value.translation.width < -30
        revealedID = opensDelete ? entry.id : nil
        wasOpenAtDragStart = false
      },
      onCancelled: { wasOpenAtDragStart = false },
      onVerticalScroll: {
        revealedID = nil
        tapIntent.rejectSwipe()
      }
    )
    .accessibilityAction(named: Text("Удалить")) {
      revealedID = nil
      delete()
    }
  }
}
