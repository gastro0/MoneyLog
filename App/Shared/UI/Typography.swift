import SwiftUI
import UIKit

enum AppTypography {
  static let bodyFamily = "Manrope-Medium"
  static let emphasisFamily = "Manrope-SemiBold"
  static let displayFamily = "Manrope-ExtraBold"

  static func font(_ style: Font.TextStyle) -> Font {
    let size: CGFloat
    switch style {
    case .largeTitle: size = 34
    case .title: size = 28
    case .title2: size = 22
    case .title3: size = 20
    case .headline, .body: size = 17
    case .subheadline: size = 15
    case .callout: size = 16
    case .footnote: size = 13
    case .caption: size = 12
    case .caption2: size = 11
    default: size = 17
    }
    let family: String
    switch style {
    case .largeTitle, .title, .title2, .title3: family = displayFamily
    case .headline: family = emphasisFamily
    default: family = bodyFamily
    }
    return .custom(family, size: size, relativeTo: style)
  }

  static func size(_ size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
    .custom(displayFamily, size: size, relativeTo: style)
  }

  static func configureUIKit() {
    guard let body = UIFont(name: bodyFamily, size: 17),
      let largeTitle = UIFont(name: displayFamily, size: 34),
      let tab = UIFont(name: bodyFamily, size: 10)
    else { return }
    UINavigationBar.appearance().titleTextAttributes = [.font: body]
    UINavigationBar.appearance().largeTitleTextAttributes = [.font: largeTitle]
    UIBarButtonItem.appearance().setTitleTextAttributes([.font: body], for: .normal)
    UITabBarItem.appearance().setTitleTextAttributes([.font: tab], for: .normal)
    UITabBarItem.appearance().setTitleTextAttributes([.font: tab], for: .selected)
  }
}
