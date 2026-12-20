import MoneyLogCore
import SwiftUI

@main
struct MoneyLogApp: App {
  init() { AppTypography.configureUIKit() }
  @UIApplicationDelegateAdaptor(CloudNotifications.self) private var notifications
  @StateObject private var model = AppModel()
  @AppStorage("appearance") private var appearance = AppAppearance.system
  @Environment(\.scenePhase) private var phase
  var body: some Scene {
    WindowGroup {
      RootView()
        .scrollIndicators(.never)
        .onAppear { notifications.model = model }
        .task(id: model.snapshot != nil) {
          if model.snapshot != nil { UIApplication.shared.registerForRemoteNotifications() }
        }
        .environmentObject(model)
        .environment(\.font, AppTypography.font(.body))
        .tint(AppPalette.accent)
        .environment(\.locale, Money.displayLocale)
        .preferredColorScheme(appearance.colorScheme)
        .task {
          while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(30))
            if phase == .active { await model.sync() }
          }
        }
        .onChange(of: phase) { _, value in
          if value == .active { Task { await model.sync() } }
        }
        .alert(
          "Не удалось выполнить действие",
          isPresented: Binding(
            get: { model.error != nil }, set: { if !$0 { model.error = nil } }
          )
        ) {
          Button("OK") { model.error = nil }
        } message: {
          Text(model.error ?? "")
        }
    }
  }
}

final class CloudNotifications: NSObject, UIApplicationDelegate {
  weak var model: AppModel?
  func application(
    _ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
    fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
  ) {
    Task { @MainActor in
      await model?.sync()
      completionHandler(.newData)
    }
  }
}
