import SwiftUI

enum AppAppearance: String, CaseIterable {
  case system = "Системная"
  case light = "Светлая"
  case dark = "Тёмная"

  var colorScheme: ColorScheme? {
    switch self {
    case .system: return nil
    case .light: return .light
    case .dark: return .dark
    }
  }
}

struct FirstRunView: View {
  @EnvironmentObject private var model: AppModel
  @AppStorage("appearance") private var appearance = AppAppearance.system
  @State private var currency: String?
  @State private var search = ""
  @State private var choosingCurrency = false
  @State private var legalDocument: LegalDocument?
  @State private var starting = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        header
        preferences.disabled(starting)
        startSection
      }
      .padding(.horizontal, 22)
      .padding(.vertical, 28)
      .frame(maxWidth: 480)
      .frame(maxWidth: .infinity)
    }
    .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
    .sheet(isPresented: $choosingCurrency) {
      CurrencySelectionView(search: $search, cancel: { choosingCurrency = false }) {
        currency = $0
        choosingCurrency = false
      }
    }
    .sheet(item: $legalDocument) { LegalDocumentView(document: $0) }
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 10) {
      Image(systemName: "wallet.bifold.fill")
        .font(.system(size: 28, weight: .semibold))
        .foregroundStyle(AppPalette.accent)
        .frame(width: 60, height: 60)
        .background(AppPalette.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 19))
        .accessibilityHidden(true)
      Text("Настройте MoneyLog")
        .font(AppTypography.font(.largeTitle))
        .accessibilityAddTraits(.isHeader)
      Text("Выберите валюту для операций и удобную тему.")
        .font(AppTypography.font(.body))
        .foregroundStyle(.secondary)
    }
  }

  private var preferences: some View {
    VStack(alignment: .leading, spacing: 10) {
      VStack(spacing: 0) {
        settingRow("Язык", icon: "globe", value: "Русский")
          .accessibilityElement(children: .combine)
        Divider().padding(.leading, 54)
        Button {
          search = ""
          choosingCurrency = true
        } label: {
          settingRow("Валюта", icon: "banknote", value: currency ?? "Выбрать", selectable: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Валюта")
        .accessibilityValue(currency ?? "Выбрать")
        .accessibilityIdentifier("setup.currency")
        Divider().padding(.leading, 54)
        Menu {
          Picker("Тема", selection: $appearance) {
            ForEach(AppAppearance.allCases, id: \.self) { option in
              Text(option.rawValue).tag(option)
            }
          }
        } label: {
          settingRow(
            "Тема", icon: "circle.lefthalf.filled", value: appearance.rawValue, selectable: true)
        }
        .accessibilityLabel("Тема")
        .accessibilityValue(appearance.rawValue)
        .accessibilityIdentifier("setup.theme")
      }
      .background(
        Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
      Text(
        "Валюту можно изменить до первой операции. Если при настройке загрузится история из iCloud, сохранится её валюта."
      )
      .font(AppTypography.font(.footnote))
      .foregroundStyle(.secondary)
      .padding(.horizontal, 4)
    }
  }

  private func settingRow(
    _ title: String, icon: String, value: String, selectable: Bool = false
  ) -> some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .frame(width: 26)
        .foregroundStyle(AppPalette.accent)
        .accessibilityHidden(true)
      Text(title).foregroundStyle(.primary)
      Spacer(minLength: 4)
      Text(value)
        .foregroundStyle(selectable ? AppPalette.accent : .secondary)
        .multilineTextAlignment(.trailing)
      if selectable {
        Image(systemName: "chevron.right")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
      }
    }
    .font(AppTypography.font(.body))
    .padding(.horizontal, 16)
    .padding(.vertical, 16)
    .contentShape(Rectangle())
  }

  private var startSection: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(
        "Нажимая «Начать», вы принимаете условия использования. Политика конфиденциальности объясняет, как MoneyLog работает с данными."
      )
      .font(AppTypography.font(.footnote))
      .foregroundStyle(.secondary)
      ForEach(LegalDocument.allCases) { document in
        Button {
          legalDocument = document
        } label: {
          Label(document.title, systemImage: document.symbol)
            .font(AppTypography.font(.subheadline))
            .frame(minHeight: 44, alignment: .leading)
        }
        .accessibilityIdentifier(document.buttonID)
      }
      Button {
        guard let currency, !starting else { return }
        starting = true
        Task {
          await model.start(currency: currency)
          starting = false
        }
      } label: {
        HStack(spacing: 10) {
          if starting {
            ProgressView().tint(.white)
          }
          Text(starting ? "Открываем историю…" : "Начать")
          if !starting {
            Image(systemName: "arrow.right").accessibilityHidden(true)
          }
        }
        .font(AppTypography.font(.headline))
        .frame(maxWidth: .infinity, minHeight: 48)
      }
      .buttonStyle(.borderedProminent)
      .buttonBorderShape(.capsule)
      .tint(AppPalette.ink)
      .foregroundStyle(.white)
      .disabled(currency == nil || starting)
      .accessibilityIdentifier("setup.start")
    }
  }
}

enum LegalDocument: String, CaseIterable, Identifiable {
  case terms, privacy

  var id: String { rawValue }
  var buttonID: String { "legal.\(id)" }
  var title: String {
    switch self {
    case .terms: return "Условия использования"
    case .privacy: return "Политика конфиденциальности"
    }
  }
  var symbol: String {
    switch self {
    case .terms: return "doc.text"
    case .privacy: return "lock.shield"
    }
  }
  var resourceName: String {
    switch self {
    case .terms: return "MoneyLog-Terms"
    case .privacy: return "MoneyLog-Privacy"
    }
  }
}

struct LegalDocumentView: View {
  @Environment(\.dismiss) private var dismiss
  let document: LegalDocument

  private var sections: [String] {
    guard let url = Bundle.main.url(forResource: document.resourceName, withExtension: "md"),
      let contents = try? String(contentsOf: url, encoding: .utf8)
    else { return [] }
    return contents.components(separatedBy: "\n\n").filter { !$0.isEmpty }
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          let sections = sections
          if sections.isEmpty {
            Text("Не удалось открыть документ.")
          }
          ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
            if section.hasPrefix("#") {
              Text(section.drop(while: { $0 == "#" || $0 == " " }))
                .font(AppTypography.font(section.hasPrefix("##") ? .headline : .title2))
                .accessibilityAddTraits(.isHeader)
            } else {
              let paragraph =
                (try? AttributedString(
                  markdown: section,
                  options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
                ?? AttributedString(section)
              Text(paragraph)
                .font(AppTypography.font(.body))
                .textSelection(.enabled)
            }
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
      }
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Закрыть") { dismiss() }
            .accessibilityIdentifier("legal.close")
        }
      }
    }
  }
}
