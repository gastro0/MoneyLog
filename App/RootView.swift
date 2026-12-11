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
  @State private var ringFrame: CGRect = .zero
  var body: some View {
    Group {
      if let snapshot = model.snapshot {
        GeometryReader { geometry in
          TabView(selection: $tab) {
            NavigationStack {
              Dashboard(
                snapshot: snapshot, period: $homePeriod,
                openCategory: { category in
                  historyPeriod = homePeriod
                  filter = category
                  scrollID = nil
                  tab = 1
                }, lastID: lastID, openEntry: { draft = $0 },
                reportRingFrame: { ringFrame = $0 })
            }.tabItem { Label("Обзор", systemImage: "dollarsign.circle.fill") }.tag(0)
            NavigationStack {
              HistoryView(
                snapshot: snapshot, period: $historyPeriod, filter: $filter, scrollID: $scrollID,
                openEntry: { draft = $0 })
            }.tabItem { Label("История", systemImage: "list.bullet") }.tag(1)
            NavigationStack { SettingsView(snapshot: snapshot) }
              .tabItem { Label("Настройки", systemImage: "gearshape") }.tag(2)
          }
          .sheet(item: $draft) { EntryEditor(draft: $0) { lastID = $0 } }
          .simultaneousGesture(
            DragGesture(minimumDistance: 45, coordinateSpace: .global).onEnded { value in
              swipeTabs(value, width: geometry.size.width)
            })
        }
      } else if model.repository == nil {
        ContentUnavailableView(
          "Не удалось открыть историю", systemImage: "exclamationmark.triangle",
          description: Text("Перезапустите приложение, чтобы повторить чтение данных."))
      } else {
        CurrencySelectionView(search: $search) { code in
          _ = model.perform { try $0.create(currency: code) }
        }
      }
    }
  }

  private func swipeTabs(_ value: DragGesture.Value, width: CGFloat) {
    let horizontal = value.translation.width
    guard abs(horizontal) > 85,
      abs(horizontal) > abs(value.translation.height) * 1.5
    else { return }
    if tab == 0 && ringFrame.contains(value.startLocation) { return }
    if tab == 1 && value.startLocation.x >= width - 56 { return }
    let next = tab + (horizontal < 0 ? 1 : -1)
    guard (0...2).contains(next) else { return }
    tab = next
  }
}

struct CurrencySelectionView: View {
  @Binding var search: String
  var cancel: (() -> Void)? = nil
  let select: (String) -> Void

  private let quickCodes = ["RUB", "USD", "EUR"]
  private let green = Color(hex: "019563")
  private let greenInk = Color(hex: "006E49")
  private let card = Color.white

  private var matches: [String] {
    let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
    return Money.currencyCodes.filter { code in
      if query.isEmpty { return !quickCodes.contains(code) }
      return code.localizedCaseInsensitiveContains(query)
        || name(for: code).localizedCaseInsensitiveContains(query)
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 8) {
        HStack(alignment: .top) {
          Text("Выберите валюту")
            .font(.system(size: 34, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .accessibilityAddTraits(.isHeader)
          Spacer(minLength: 8)
          if let cancel {
            Button(action: cancel) {
              Image(systemName: "xmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(.white.opacity(0.18), in: Circle())
            }
            .accessibilityLabel("Закрыть")
          }
        }
        Text("Все операции будут проходить в ней")
          .font(.subheadline)
          .foregroundStyle(.white)
      }
      .padding(.horizontal, 24)
      .padding(.top, 24)
      .padding(.bottom, 24)

      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          if search.isEmpty {
            Text("Быстрый выбор")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.white)
              .padding(.bottom, 12)

            HStack(spacing: 10) {
              quickCurrency("RUB", symbol: "₽", title: "Рубль")
              quickCurrency("USD", symbol: "$", title: "Доллар")
              quickCurrency("EUR", symbol: "€", title: "Евро")
            }
            .padding(.bottom, 28)
          }

          Text(search.isEmpty ? "Все валюты" : "Результаты поиска")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.bottom, 12)

          if matches.isEmpty {
            VStack(spacing: 10) {
              Image(systemName: "magnifyingglass")
                .font(.title2)
              Text("Ничего не найдено")
                .font(.headline)
              Text("Попробуйте другое название или код")
                .font(.subheadline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.top, 30)
          } else {
            ForEach(matches, id: \.self) { code in
              Button {
                select(code)
              } label: {
                HStack(spacing: 14) {
                  Text(code)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(greenInk)
                    .frame(width: 62, height: 48)
                    .background(green.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                  Text(name(for: code))
                    .font(.body.weight(.medium))
                    .foregroundStyle(greenInk)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                  Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(green)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(card, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
              }
              .buttonStyle(CurrencyPressStyle())
              .accessibilityIdentifier("currency.\(code)")
              .padding(.bottom, 9)
            }
          }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
      }
      .scrollDismissesKeyboard(.interactively)
    }
    .background(green.ignoresSafeArea())
    .tint(greenInk)
    .safeAreaInset(edge: .bottom, spacing: 0) {
      searchField
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }
  }

  private var searchField: some View {
    HStack(spacing: 12) {
      Image(systemName: "magnifyingglass")
        .foregroundStyle(greenInk)
      TextField(
        "", text: $search,
        prompt: Text("Название или код валюты").foregroundColor(greenInk)
      )
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
      .foregroundStyle(greenInk)
      .accessibilityIdentifier("currency.search")
      if !search.isEmpty {
        Button {
          search = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(greenInk)
        }
        .accessibilityLabel("Очистить поиск")
      }
    }
    .font(.body)
    .padding(.horizontal, 20)
    .frame(height: 58)
    .modifier(CurrencySearchGlass())
  }

  private func quickCurrency(_ code: String, symbol: String, title: String) -> some View {
    Button {
      select(code)
    } label: {
      VStack(alignment: .leading, spacing: 4) {
        Text(symbol)
          .font(.system(size: 27, weight: .medium, design: .rounded))
          .foregroundStyle(green)
        Spacer(minLength: 4)
        Text(code)
          .font(.system(.subheadline, design: .rounded, weight: .bold))
          .foregroundStyle(greenInk)
        Text(title)
          .font(.caption)
          .foregroundStyle(greenInk)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .frame(height: 104)
      .padding(15)
      .background(card, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
    }
    .buttonStyle(CurrencyPressStyle())
    .accessibilityIdentifier("currency.\(code)")
  }

  private func name(for code: String) -> String {
    Money.displayLocale.localizedString(forCurrencyCode: code) ?? code
  }
}

private struct CurrencySearchGlass: ViewModifier {
  @ViewBuilder func body(content: Content) -> some View {
    if #available(iOS 26, *) {
      content.glassEffect(.regular.tint(.white.opacity(0.35)), in: Capsule())
    } else {
      content.background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.5)))
    }
  }
}

private struct CurrencyPressStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
      .opacity(configuration.isPressed ? 0.88 : 1)
      .animation(
        reduceMotion ? .easeOut(duration: 0.1) : .spring(response: 0.32, dampingFraction: 0.78),
        value: configuration.isPressed)
  }
}
