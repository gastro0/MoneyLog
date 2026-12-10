import MoneyLogCore
import SwiftUI

struct RootView: View {
  @EnvironmentObject var model: AppModel
  @State private var tab = 0
  @State private var homePeriod = Period()
  @State private var historyPeriod = Period()
  @State private var filter: String?
  @State private var scrollID: String?
  @State private var search = ""
  @State private var draft: EntryDraft?
  @State private var lastID: String?
  var body: some View {
    Group {
      if let snapshot = model.snapshot {
        TabView(selection: $tab) {
          NavigationStack {
            Dashboard(
              snapshot: snapshot, period: $homePeriod,
              openCategory: { category in
                historyPeriod = homePeriod
                filter = category
                scrollID = nil
                tab = 1
              }, lastID: lastID, openEntry: { draft = $0 })
          }.tabItem { Label("Обзор", systemImage: "chart.donut") }.tag(0)
          NavigationStack {
            HistoryView(
              snapshot: snapshot, period: $historyPeriod, filter: $filter, scrollID: $scrollID,
              openEntry: { draft = $0 })
          }.tabItem { Label("История", systemImage: "list.bullet") }.tag(1)
          NavigationStack { SettingsView(snapshot: snapshot) }
            .tabItem { Label("Настройки", systemImage: "gearshape") }.tag(2)
        }
        .sheet(item: $draft) { EntryEditor(draft: $0) { lastID = $0 } }
      } else if model.repository == nil {
        ContentUnavailableView(
          "Не удалось открыть историю", systemImage: "exclamationmark.triangle",
          description: Text("Перезапустите приложение, чтобы повторить чтение данных."))
      } else {
        NavigationStack {
          List(
            Money.currencyCodes.filter {
              search.isEmpty || $0.localizedCaseInsensitiveContains(search)
                || (Money.displayLocale.localizedString(forCurrencyCode: $0) ?? "")
                  .localizedCaseInsensitiveContains(search)
            }, id: \.self
          ) { code in
            Button {
              _ = model.perform { try $0.create(currency: code) }
            } label: {
              VStack(alignment: .leading) {
                Text(code).font(.headline)
                Text(Money.displayLocale.localizedString(forCurrencyCode: code) ?? code)
                  .foregroundStyle(.secondary)
              }
            }.accessibilityIdentifier("currency.\(code)")
          }
          .navigationTitle("Валюта истории")
          .searchable(text: $search, prompt: "Название или код валюты")
          .safeAreaInset(edge: .bottom) {
            Text(
              model.ready
                ? "Все операции будут в выбранной валюте."
                : "Проверяем историю iCloud. Можно начать офлайн."
            )
            .font(.footnote).padding().background(.regularMaterial)
          }
        }
      }
    }
  }
}
