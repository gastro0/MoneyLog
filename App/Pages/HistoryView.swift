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
  var bottomOverlayInset: CGFloat = 0
  var onDeletion: (String, UUID) -> Void = { _, _ in }

  @State private var revealedID: String?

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
          ForEach(snapshot.ledger.historyCategories.sorted { $0.name < $1.name }) { category in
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
                  rowWidth: max(1, geometry.size.width - 32),
                  first: first, last: last,
                  revealedID: $revealedID,
                  edit: { openEntry(EntryDraft(snapshot: snapshot, entry: entry)) },
                  delete: {
                    let success = model.perform {
                      try $0.setDeleted(true, id: entry.id, generation: snapshot.generation)
                    }
                    if success { onDeletion(entry.id, snapshot.generation) }
                    return success
                  })
              }
            }
          }
          .padding(.bottom, bottomOverlayInset)
          .scrollTargetLayout()
          .frame(maxWidth: .infinity)
          .scrollFriendlySwipe(
            shouldBegin: { $0.startLocation.x < geometry.size.width - 56 },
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

  }
}
struct DeletionUndoNotice: View {
  let undo: () -> Void

  private var content: some View {
    HStack(spacing: 12) {
      Image(systemName: "checkmark.circle.fill")
        .font(.title2)
        .foregroundStyle(AppPalette.accent)
        .accessibilityHidden(true)
      Text("Операция удалена")
        .font(AppTypography.font(.subheadline))
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 4)
      Button("Отменить", action: undo)
        .font(AppTypography.font(.subheadline))
        .foregroundStyle(AppPalette.accent)
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .frame(minHeight: 44)
        .accessibilityIdentifier("history.undoDelete")
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 8)
  }

  var body: some View {
    Group {
      if #available(iOS 26, *) {
        content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
      } else {
        content.background(
          .regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
      }
    }
    .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("history.undoNotice")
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
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let entry: Entry
  let category: Category?
  let currency: String
  let edgeStart: CGFloat
  let rowWidth: CGFloat
  let first: Bool
  let last: Bool
  @Binding var revealedID: String?
  let edit: () -> Void
  let delete: () -> Bool

  @State private var swipe = SwipeDeleteState()
  @State private var feedback = UIImpactFeedbackGenerator(style: .medium)

  // LazyVStack can reuse a removed row during undo. Render restored revisions closed
  // immediately, before the state synchronization callback is delivered.
  private var presentation: SwipeDeleteState { swipe.presentation(for: entry.stamp) }

  private var kind: EntryKind { category?.kind ?? .expense }
  private var kindColor: Color { HistoryKindColor.forKind(kind) }
  private var settling: Animation? {
    reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.88)
  }
  private var shape: UnevenRoundedRectangle {
    UnevenRoundedRectangle(
      topLeadingRadius: first ? 17 : 0,
      bottomLeadingRadius: last ? 17 : 0,
      bottomTrailingRadius: last ? 17 : 0,
      topTrailingRadius: first ? 17 : 0, style: .continuous)
  }

  var body: some View {
    entryButton
      .offset(x: -CGFloat(presentation.reveal))
      .frame(width: rowWidth)
      .background(alignment: .trailing) {
        if presentation.reveal > 0 {
          Button(role: .destructive) {
            guard tapIntent.allowsActivation else { return }
            commitDeletion()
          } label: {
            VStack(spacing: 5) {
              Image(systemName: "trash.fill")
                .font(.system(size: 20, weight: .semibold))
                .scaleEffect(presentation.isArmed ? 1.15 : 1)
                .animation(
                  reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.75),
                  value: presentation.isArmed)
              Text(presentation.isArmed ? "Отпустите" : "Удалить")
                .font(.caption.weight(.semibold))
            }
            .foregroundStyle(.white)
            .frame(width: 88)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.red)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .frame(width: CGFloat(presentation.reveal))
          .clipped()
          .accessibilityLabel("Удалить")
          .accessibilityIdentifier("history.delete.\(entry.id)")
          .allowsHitTesting(!presentation.isDragging && !presentation.isDeleting)
          .accessibilityHidden(presentation.isDragging || presentation.isDeleting)
        }
      }
      .clipShape(shape)
      .padding(.horizontal, 16)
      .scrollFriendlySwipe(
        locksVerticalScroll: true,
        shouldBegin: { $0.startLocation.x >= edgeStart && !presentation.isDeleting },
        onChanged: { value in
          swipe.synchronize(with: entry.stamp)
          guard !swipe.isDeleting else { return }
          tapIntent.rejectSwipe()
          if !swipe.isDragging {
            swipe.begin(rowWidth: Double(rowWidth))
            revealedID = entry.id
            feedback.prepare()
          }
          let wasArmed = swipe.isArmed
          // No animation here: movement follows the finger exactly, including reversal.
          swipe.update(translation: Double(value.translation.width))
          if swipe.isArmed != wasArmed {
            feedback.impactOccurred(intensity: presentation.isArmed ? 0.9 : 0.4)
            feedback.prepare()
          }
        },
        onEnded: { value in
          guard swipe.isDragging, !swipe.isDeleting else { return }
          tapIntent.rejectSwipe()
          var next = swipe
          let outcome = next.finish(translation: Double(value.translation.width))
          if outcome == .delete {
            swipe = next
            commitDeletion()
          } else {
            withAnimation(settling) {
              swipe = next
              revealedID = outcome == .reveal ? entry.id : nil
            }
          }
        },
        onCancelled: { close() },
        onVerticalScroll: {
          tapIntent.rejectSwipe()
          revealedID = nil
          close()
        }
      )
      .onChange(of: entry.stamp, initial: true) { _, revision in
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
          swipe.synchronize(with: revision)
          if revealedID == entry.id { revealedID = nil }
        }
      }
      .onChange(of: revealedID) { _, value in
        if value != entry.id { close() }
      }
      .onChange(of: rowWidth) { _, _ in
        if revealedID == entry.id { revealedID = nil }
        close()
      }
      .accessibilityAction(named: Text("Удалить")) { commitDeletion() }
      .transition(.opacity)
  }

  private var entryButton: some View {
    Button {
      guard tapIntent.allowsActivation else { return }
      swipe.synchronize(with: entry.stamp)
      guard !swipe.isDeleting else { return }
      if revealedID != nil {
        revealedID = nil
        close()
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
      .background(Color(uiColor: .secondarySystemGroupedBackground))
      .overlay(alignment: .bottom) {
        if !last { Divider().padding(.leading, 56).padding(.trailing, 12) }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("history.entry.\(entry.id)")
  }

  private func close() {
    guard !swipe.isDeleting else { return }
    withAnimation(settling) {
      swipe.cancel()
      if revealedID == entry.id { revealedID = nil }
    }
  }

  private func commitDeletion() {
    swipe.synchronize(with: entry.stamp)
    guard !swipe.isDeleting else { return }
    tapIntent.rejectSwipe()
    withAnimation(
      reduceMotion ? nil : .easeOut(duration: 0.18), completionCriteria: .logicallyComplete
    ) {
      swipe.remove(rowWidth: Double(rowWidth))
    } completion: {
      let success = withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { delete() }
      if success {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
      } else {
        withAnimation(settling) {
          swipe.cancel()
          revealedID = nil
        }
      }
    }
  }
}
