import MoneyLogCore
import SwiftUI
import UIKit

struct RootView: View {
  @EnvironmentObject var model: AppModel
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var tapIntent = TapIntentGate()
  @Environment(\.scenePhase) private var scenePhase
  @State private var historyOverlayHeight: CGFloat = 0
  @State private var deletionUndo: DeletionUndo?
  @State private var tab = 0
  @State private var homePeriod = Period()
  @State private var historyPeriod = Period(.all)
  @State private var filter: String?
  @State private var scrollID: String?
  @State private var draft: EntryDraft?
  @State private var lastID: String?
  @State private var chartFrame: CGRect = .zero
  @State private var pageDrag: CGFloat = 0
  @State private var pageSwipeStart: Int?
  var body: some View {
    Group {
      if let snapshot = model.snapshot {
        GeometryReader { geometry in
          let pageHeight = max(0, geometry.size.height - 49)
          VStack(spacing: 0) {
            HStack(spacing: 0) {
              NavigationStack {
                Dashboard(
                  snapshot: snapshot, period: $homePeriod,
                  openCategory: { category in
                    guard tapIntent.allowsActivation else { return }
                    historyPeriod = homePeriod
                    filter = category
                    scrollID = nil
                    switchTab(to: 1)
                  }, lastID: lastID,
                  openEntry: {
                    if tapIntent.allowsActivation { draft = $0 }
                  },
                  reportChartFrame: { chartFrame = $0 })
              }
              .frame(width: geometry.size.width, height: pageHeight)
              .accessibilityHidden(tab != 0)
              .allowsHitTesting(tab == 0)
              NavigationStack {
                HistoryView(
                  snapshot: snapshot, period: $historyPeriod, filter: $filter, scrollID: $scrollID,
                  isActive: tab == 1,
                  openEntry: { if tapIntent.allowsActivation { draft = $0 } },
                  bottomOverlayInset: historyOverlayHeight > 0 ? historyOverlayHeight + 40 : 0,
                  onDeletion: { entryID, generation in
                    withAnimation(noticeAnimation) {
                      deletionUndo = DeletionUndo(entryID: entryID, generation: generation)
                    }
                  })
              }
              .frame(width: geometry.size.width, height: pageHeight)
              .accessibilityHidden(tab != 1)
              .allowsHitTesting(tab == 1)
              NavigationStack { SettingsView(snapshot: snapshot) }
                .frame(width: geometry.size.width, height: pageHeight)
                .accessibilityHidden(tab != 2)
                .allowsHitTesting(tab == 2)
            }
            .frame(width: geometry.size.width * 3, alignment: .leading)
            .offset(x: -CGFloat(tab) * geometry.size.width + pageDrag)
            .frame(width: geometry.size.width, height: pageHeight, alignment: .leading)
            .overlay(alignment: .bottom) {
              VStack(alignment: .trailing, spacing: 12) {
                if historyPeriod.unit != .all || filter != nil {
                  HistoryResetButton {
                    historyPeriod = Period(.all)
                    filter = nil
                    scrollID = nil
                  }
                }
                if let request = deletionUndo, snapshot.members.contains(request.generation) {
                  DeletionUndoNotice { undoDeletion(request) }
                    .id(request.id)
                    .transition(reduceMotion ? .opacity : .offset(y: 16).combined(with: .opacity))
                }
              }
              .frame(maxWidth: .infinity, alignment: .trailing)
              .background {
                GeometryReader { overlay in
                  Color.clear
                    .onAppear { historyOverlayHeight = overlay.size.height }
                    .onChange(of: overlay.size.height) { _, height in historyOverlayHeight = height
                    }
                }
              }
              .padding(.horizontal, 20)
              .padding(.bottom, 24)
              .offset(x: CGFloat(1 - tab) * geometry.size.width + pageDrag)
              .allowsHitTesting(tab == 1)
              .accessibilityHidden(tab != 1)
            }
            .clipped()
            .scrollFriendlySwipe(
              onWindow: true,
              shouldBegin: { canSwipeTabs($0, width: geometry.size.width) },
              onChanged: {
                tapIntent.rejectSwipe()
                if pageSwipeStart == nil { pageSwipeStart = tab }
                pageDrag = $0.translation.width
              },
              onEnded: { endTabSwipe($0, width: geometry.size.width) },
              onCancelled: {
                withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88)) {
                  pageDrag = 0
                  pageSwipeStart = nil
                }
              })
            SystemTabBar(selection: tab, select: { switchTab(to: $0) })
              .frame(height: 49)
              .background(Color(uiColor: .systemBackground).ignoresSafeArea(edges: .bottom))
          }
          .sheet(item: $draft) { EntryEditor(draft: $0) { lastID = $0 } }
        }
      } else if model.repository == nil {
        ContentUnavailableView(
          "Не удалось открыть историю", systemImage: "exclamationmark.triangle",
          description: Text("Перезапустите приложение, чтобы повторить чтение данных."))
      } else {
        FirstRunView()
      }
    }
    .environment(\.tapIntent, tapIntent)
    .background(TapIntentTracking(gate: tapIntent))
    .task(id: deletionUndo?.id) {
      guard let request = deletionUndo else { return }
      do {
        try await Task.sleep(for: .seconds(max(0, request.expiresAt.timeIntervalSinceNow)))
      } catch { return }
      guard !Task.isCancelled, deletionUndo?.id == request.id else { return }
      dismissDeletionUndo()
    }
    .onChange(of: model.snapshot?.generation) { _, _ in
      if let request = deletionUndo,
        model.snapshot?.members.contains(request.generation) != true
      {
        dismissDeletionUndo()
      }
    }
    .onChange(of: model.snapshot?.ledger.entries[deletionUndo?.entryID ?? ""]?.isDeleted) {
      _, deleted in
      if deletionUndo != nil, deleted != true { dismissDeletionUndo() }
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active, let request = deletionUndo, Date() >= request.expiresAt {
        dismissDeletionUndo()
      }
    }
  }

  private var noticeAnimation: Animation {
    reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.86)
  }

  private func dismissDeletionUndo() {
    withAnimation(noticeAnimation) { deletionUndo = nil }
  }

  private func undoDeletion(_ request: DeletionUndo) {
    guard tapIntent.allowsActivation, deletionUndo?.id == request.id else { return }
    guard let snapshot = model.snapshot,
      request.canUndo(in: snapshot.members),
      snapshot.ledger.entries[request.entryID]?.isDeleted == true
    else {
      dismissDeletionUndo()
      return
    }
    let success = withAnimation(noticeAnimation) {
      model.perform {
        try $0.setDeleted(false, id: request.entryID, generation: snapshot.generation)
      }
    }
    if success { dismissDeletionUndo() }
  }

  private func canSwipeTabs(_ value: HorizontalSwipeValue, width: CGFloat) -> Bool {
    let horizontal = value.translation.width
    guard abs(horizontal) > abs(value.translation.height) * 1.5 else { return false }
    if tab == 0 && chartFrame.contains(value.startLocation) { return false }
    if tab == 1 && value.startLocation.x >= width - 56 { return false }
    if (tab == 0 && horizontal > 0) || (tab == 2 && horizontal < 0) { return false }
    return true
  }

  private func endTabSwipe(_ value: HorizontalSwipeValue, width: CGFloat) {
    let start = pageSwipeStart ?? tab
    let candidate = start + (value.translation.width < 0 ? 1 : -1)
    let destination =
      abs(value.translation.width) > width * 0.22 && (0...2).contains(candidate)
      ? candidate : start
    withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88)) {
      tab = destination
      pageDrag = 0
      pageSwipeStart = nil
    }
  }

  private func switchTab(to index: Int) {
    guard tab != index else { return }
    withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.88)) {
      tab = index
      pageDrag = 0
      pageSwipeStart = nil
    }
  }
}
private struct SystemTabBar: UIViewRepresentable {
  @Environment(\.tapIntent) private var tapIntent
  let selection: Int
  let select: (Int) -> Void

  func makeCoordinator() -> Coordinator {
    Coordinator(selection: selection, gate: tapIntent, select: select)
  }

  func makeUIView(context: Context) -> UITabBar {
    let bar = UITabBar()
    bar.delegate = context.coordinator
    bar.items = [
      UITabBarItem(title: "Обзор", image: UIImage(systemName: "dollarsign.circle.fill"), tag: 0),
      UITabBarItem(title: "История", image: UIImage(systemName: "list.bullet"), tag: 1),
      UITabBarItem(title: "Настройки", image: UIImage(systemName: "gearshape"), tag: 2),
    ]
    bar.selectedItem = bar.items?.first
    return bar
  }

  func updateUIView(_ bar: UITabBar, context: Context) {
    context.coordinator.select = select
    context.coordinator.selection = selection
    context.coordinator.gate = tapIntent
    bar.selectedItem = bar.items?.first { $0.tag == selection }
  }

  final class Coordinator: NSObject, UITabBarDelegate {
    var select: (Int) -> Void
    var selection: Int
    var gate: TapIntentGate
    init(selection: Int, gate: TapIntentGate, select: @escaping (Int) -> Void) {
      self.selection = selection
      self.gate = gate
      self.select = select
    }
    func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
      guard gate.allowsActivation else {
        tabBar.selectedItem = tabBar.items?.first { $0.tag == selection }
        return
      }
      select(item.tag)
    }
  }
}
struct CurrencySelectionView: View {
  @Binding var search: String
  var cancel: (() -> Void)? = nil
  let select: (String) -> Void

  private let quickCodes = ["RUB", "USD", "EUR"]
  private let green = AppPalette.brand
  private let greenInk = AppPalette.ink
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
            .font(AppTypography.size(34, relativeTo: .largeTitle))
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
          .font(AppTypography.font(.subheadline))
          .foregroundStyle(.white)
      }
      .padding(.horizontal, 24)
      .padding(.top, 24)
      .padding(.bottom, 24)

      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          if search.isEmpty {
            Text("Быстрый выбор")
              .font(AppTypography.font(.caption))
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
            .font(AppTypography.font(.caption))
            .foregroundStyle(.white)
            .padding(.bottom, 12)

          if matches.isEmpty {
            VStack(spacing: 10) {
              Image(systemName: "magnifyingglass")
                .font(.title2)
              Text("Ничего не найдено")
                .font(AppTypography.font(.headline))
              Text("Попробуйте другое название или код")
                .font(AppTypography.font(.subheadline))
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
                    .font(AppTypography.font(.subheadline))
                    .foregroundStyle(greenInk)
                    .frame(width: 62, height: 48)
                    .background(green.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                  Text(name(for: code))
                    .font(AppTypography.font(.body))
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
    .background(greenInk.ignoresSafeArea())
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
    .font(AppTypography.font(.body))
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
          .font(AppTypography.size(27, relativeTo: .title))
          .foregroundStyle(green)
        Spacer(minLength: 4)
        Text(code)
          .font(AppTypography.font(.subheadline))
          .foregroundStyle(greenInk)
        Text(title)
          .font(AppTypography.font(.caption))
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
