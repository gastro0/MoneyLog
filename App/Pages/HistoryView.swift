import MoneyLogCore
import SwiftUI

import struct MoneyLogCore.Category

struct HistoryView: View {
  @EnvironmentObject var model: AppModel
  let snapshot: HistorySnapshot
  @Binding var period: Period
  @Binding var filter: String?
  @Binding var scrollID: String?
  let openEntry: (EntryDraft) -> Void
  @State private var undoID: String?
  var body: some View {
    GeometryReader { geometry in
      VStack(spacing: 0) {
        PeriodControl(period: $period, latestDay: snapshot.ledger.latestNavigableDay())
        Menu {
          Button("Все категории") { filter = nil }
          ForEach(snapshot.ledger.categories.values.sorted { $0.name < $1.name }) { category in
            Button(category.name) { filter = category.id }
          }
        } label: {
          Label(
            filter.flatMap { snapshot.ledger.categories[$0]?.name } ?? "Все категории",
            systemImage: "line.3.horizontal.decrease")
        }
        let entries = snapshot.ledger.history(in: period, categoryID: filter)
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(entries) { entry in
              HistoryRow(
                entry: entry, category: snapshot.ledger.categories[entry.categoryID],
                currency: snapshot.ledger.currency,
                edgeStart: geometry.size.width - 56,
                edit: { openEntry(EntryDraft(snapshot: snapshot, entry: entry)) },
                delete: {
                  if model.perform({
                    try $0.setDeleted(true, id: entry.id, generation: snapshot.generation)
                  }) {
                    undoID = entry.id
                  }
                }
              ).id(entry.id)
            }
          }.scrollTargetLayout()
          if entries.isEmpty {
            ContentUnavailableView("Записей пока нет", systemImage: "list.bullet")
          }
        }.scrollPosition(id: $scrollID, anchor: .top)
      }
    }
    .navigationTitle("История")
    .toolbar {
      Button("Сбросить") {
        period = Period(.all)
        filter = nil
        scrollID = nil
      }
    }
    .onChange(of: period) { _, _ in scrollID = nil }
    .onChange(of: filter) { _, _ in scrollID = nil }
    .safeAreaInset(edge: .bottom) {
      if let undoID {
        HStack {
          Text("Операция удалена")
          Spacer()
          Button("Отменить") {
            if model.perform({
              try $0.setDeleted(false, id: undoID, generation: snapshot.generation)
            }) {
              self.undoID = nil
            }
          }
        }.padding().background(.regularMaterial)
      }
    }
  }
}
private struct HistoryRow: View {
  let entry: Entry
  let category: Category?
  let currency: String
  let edgeStart: CGFloat
  let edit: () -> Void
  let delete: () -> Void
  @State private var revealDelete = false
  @State private var suppressEditUntil = Date.distantPast
  var body: some View {
    HStack {
      Button {
        if Date() >= suppressEditUntil { edit() }
      } label: {
        HStack {
          Image(systemName: category?.symbol ?? "circle").foregroundStyle(
            Color(hex: category?.color ?? "888888"))
          VStack(alignment: .leading) {
            Text(category?.name ?? "")
            Text(entry.day.formatted()).font(AppTypography.font(.caption)).foregroundStyle(
              .secondary)
            if !entry.note.isEmpty { Text(entry.note).font(AppTypography.font(.caption)) }
          }
          Spacer()
          VStack(alignment: .trailing) {
            Text(Money.text(entry.amount, currency: currency)).monospacedDigit()
            Text(category?.kind.singular ?? "").font(AppTypography.font(.caption))
              .foregroundStyle(.secondary)
          }
        }.padding().contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("history.entry.\(entry.id)")
      if revealDelete { Button("Удалить", role: .destructive, action: delete).padding(.trailing) }
    }
    .simultaneousGesture(
      DragGesture(minimumDistance: 8, coordinateSpace: .global)
        .onChanged { _ in suppressEditUntil = Date().addingTimeInterval(0.35) }
        .onEnded { value in
          suppressEditUntil = Date().addingTimeInterval(0.35)
          if value.startLocation.x >= edgeStart,
            abs(value.translation.width) > 30,
            abs(value.translation.width) > abs(value.translation.height)
          {
            revealDelete = value.translation.width < 0
          }
        }
    )
    .accessibilityAction(named: Text("Удалить"), delete)
    Divider()
  }
}
