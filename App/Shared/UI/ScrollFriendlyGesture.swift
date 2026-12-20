// Observe the native scroll pan; never put a SwiftUI DragGesture over scrolling content.
import SwiftUI

import UIKit

struct HorizontalSwipeValue {
  let startLocation: CGPoint
  let translation: CGSize
}
extension View {
  func scrollFriendlySwipe(
    onWindow: Bool = false,
    locksVerticalScroll: Bool = false,
    shouldBegin: @escaping (HorizontalSwipeValue) -> Bool = { _ in true },
    onTouch: @escaping () -> Void = {},
    onChanged: @escaping (HorizontalSwipeValue) -> Void = { _ in },
    onEnded: @escaping (HorizontalSwipeValue) -> Void = { _ in },
    onCancelled: @escaping () -> Void = {},
    onVerticalScroll: @escaping () -> Void = {}
  ) -> some View {
    background {
      GeometryReader { geometry in
        ScrollFriendlyGesture(
          onWindow: onWindow, locksVerticalScroll: locksVerticalScroll,
          shouldBegin: shouldBegin, onTouch: onTouch, onChanged: onChanged,
          onEnded: onEnded, onCancelled: onCancelled, onVerticalScroll: onVerticalScroll
        )
        .frame(width: geometry.size.width, height: geometry.size.height)
      }
    }
  }
}
private struct ScrollFriendlyGesture: UIViewRepresentable {
  let onWindow: Bool
  let locksVerticalScroll: Bool
  let shouldBegin: (HorizontalSwipeValue) -> Bool
  let onTouch: () -> Void
  let onChanged: (HorizontalSwipeValue) -> Void
  let onEnded: (HorizontalSwipeValue) -> Void
  let onCancelled: () -> Void
  let onVerticalScroll: () -> Void

  func makeCoordinator() -> Coordinator { Coordinator(configuration: self) }

  func makeUIView(context: Context) -> ProbeView {
    let view = ProbeView()
    view.isUserInteractionEnabled = false
    view.attach = { [weak coordinator = context.coordinator] view in
      coordinator?.attach(to: view)
    }
    return view
  }

  func updateUIView(_ view: ProbeView, context: Context) {
    context.coordinator.configuration = self
    context.coordinator.attach(to: view)
  }

  static func dismantleUIView(_ view: ProbeView, coordinator: Coordinator) {
    coordinator.detach()
  }

  final class ProbeView: UIView {
    var attach: ((ProbeView) -> Void)?
    override func didMoveToWindow() {
      super.didMoveToWindow()
      attach?(self)
    }
    override func layoutSubviews() {
      super.layoutSubviews()
      attach?(self)
    }
    override func didMoveToSuperview() {
      super.didMoveToSuperview()
      attach?(self)
    }
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    var configuration: ScrollFriendlyGesture
    private weak var probe: UIView?
    private weak var host: UIView?
    private weak var scrollPan: UIPanGestureRecognizer?
    private var previousScrollEnabled: Bool?
    private var startLocation: CGPoint = .zero
    private lazy var pan: UIPanGestureRecognizer = {
      let gesture = UIPanGestureRecognizer(target: self, action: #selector(horizontalPan(_:)))
      gesture.delegate = self
      gesture.maximumNumberOfTouches = 1
      gesture.cancelsTouchesInView = true
      return gesture
    }()

    init(configuration: ScrollFriendlyGesture) { self.configuration = configuration }

    func attach(to view: UIView) {
      probe = view
      guard view.window != nil else {
        detach()
        return
      }
      if configuration.onWindow, let window = view.window {
        if host !== window {
          detach()
          host = window
          window.addGestureRecognizer(pan)
        }
        return
      }
      // The background is not a touch surface. Attach to its enclosing scroll view
      // (or hosting view for the tab pager), so buttons and empty areas also work.
      var ancestor = view.superview
      while let candidate = ancestor {
        if candidate is UIScrollView || candidate.next is UIViewController {
          if host !== candidate {
            detach()
            host = candidate
            candidate.addGestureRecognizer(pan)
            if let scrollView = candidate as? UIScrollView {
              scrollPan = scrollView.panGestureRecognizer
              scrollPan?.addTarget(self, action: #selector(verticalPan(_:)))
            }
          }
          return
        }
        ancestor = candidate.superview
      }
    }

    private func restoreScrolling() {
      if let previousScrollEnabled, let scrollView = host as? UIScrollView {
        scrollView.isScrollEnabled = previousScrollEnabled
      }
      previousScrollEnabled = nil
    }

    func detach() {
      restoreScrolling()
      host?.removeGestureRecognizer(pan)
      scrollPan?.removeTarget(self, action: #selector(verticalPan(_:)))
      host = nil
      scrollPan = nil
    }

    private func containsStart(of gesture: UIPanGestureRecognizer) -> Bool {
      guard let probe, let window = probe.window else { return false }
      let location = gesture.location(in: window)
      let translation = gesture.translation(in: window)
      let start = CGPoint(x: location.x - translation.x, y: location.y - translation.y)
      return probe.convert(probe.bounds, to: window).contains(start)
    }

    private func value(_ gesture: UIPanGestureRecognizer) -> HorizontalSwipeValue {
      let location = gesture.location(in: probe?.window)
      return HorizontalSwipeValue(
        startLocation: startLocation,
        translation: CGSize(
          width: location.x - startLocation.x, height: location.y - startLocation.y))
    }

    func gestureRecognizer(
      _ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch
    ) -> Bool {
      guard let probe, let window = probe.window,
        probe.convert(probe.bounds, to: window).contains(touch.location(in: window))
      else { return false }
      if configuration.onWindow {
        // A sheet has its own interactions; do not page the tabs underneath it.
        var ancestor = touch.view
        while let view = ancestor {
          if let controller = view.next as? UIViewController,
            controller.presentingViewController != nil
          {
            return false
          }
          ancestor = view.superview
        }
      }
      startLocation = touch.location(in: window)
      configuration.onTouch()
      return true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
      if let scrollView = host as? UIScrollView, !scrollView.isScrollEnabled { return false }
      let velocity = pan.velocity(in: host)
      let current = value(pan)
      // UIKit may report zero translation at the recognition boundary.
      let direction =
        abs(current.translation.width) + abs(current.translation.height) < 1
        ? CGSize(width: velocity.x, height: velocity.y) : current.translation
      let decision = HorizontalSwipeValue(startLocation: startLocation, translation: direction)
      return abs(direction.width) > abs(direction.height) * 1.5
        && configuration.shouldBegin(decision)
    }

    func gestureRecognizer(
      _ gestureRecognizer: UIGestureRecognizer,
      shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool { true }

    @objc private func horizontalPan(_ gesture: UIPanGestureRecognizer) {
      switch gesture.state {
      case .began:
        if configuration.locksVerticalScroll, let scrollView = host as? UIScrollView {
          previousScrollEnabled = scrollView.isScrollEnabled
          scrollView.isScrollEnabled = false
        }
        configuration.onChanged(value(gesture))
      case .changed: configuration.onChanged(value(gesture))
      case .ended:
        defer { restoreScrolling() }
        configuration.onEnded(value(gesture))
      case .cancelled, .failed:
        defer { restoreScrolling() }
        configuration.onCancelled()
      default: break
      }
    }

    @objc private func verticalPan(_ gesture: UIPanGestureRecognizer) {
      guard containsStart(of: gesture) else { return }
      let translation = gesture.translation(in: host)
      guard abs(translation.y) > abs(translation.x) else { return }
      configuration.onVerticalScroll()
    }
  }
}
