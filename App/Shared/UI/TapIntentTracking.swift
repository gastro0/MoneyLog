import MoneyLogCore

import SwiftUI

import UIKit

final class TapIntentGate {
  var intent = TapIntent()
  var allowsActivation: Bool {
    UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
      || intent.allowsActivation
  }
  func rejectSwipe() { intent.cancel() }
}
private struct TapIntentKey: EnvironmentKey {
  static let defaultValue = TapIntentGate()
}
extension EnvironmentValues {
  var tapIntent: TapIntentGate {
    get { self[TapIntentKey.self] }
    set { self[TapIntentKey.self] = newValue }
  }
}
struct TapIntentTracking: UIViewRepresentable {
  let gate: TapIntentGate

  func makeUIView(context: Context) -> TrackingView { TrackingView(gate: gate) }
  func updateUIView(_ view: TrackingView, context: Context) { view.tracker.gate = gate }
  static func dismantleUIView(_ view: TrackingView, coordinator: ()) { view.detach() }

  final class TrackingView: UIView {
    let tracker: IntentRecognizer
    private weak var attachedWindow: UIWindow?

    init(gate: TapIntentGate) {
      tracker = IntentRecognizer(gate: gate)
      super.init(frame: .zero)
      isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      detach()
      attachedWindow = window
      window?.addGestureRecognizer(tracker)
    }

    func detach() {
      attachedWindow?.removeGestureRecognizer(tracker)
      attachedWindow = nil
    }
  }

  // Observe raw movement without recognizing, delaying, or preventing another gesture.
  // Rejection stays latched after finger-up, until the next separate touch begins.
  final class IntentRecognizer: UIGestureRecognizer {
    var gate: TapIntentGate
    private var primaryTouch: UITouch?

    init(gate: TapIntentGate) {
      self.gate = gate
      super.init(target: nil, action: nil)
      cancelsTouchesInView = false
      delaysTouchesBegan = false
      delaysTouchesEnded = false
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool {
      false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
      guard primaryTouch == nil, touches.count == 1, let touch = touches.first else {
        gate.intent.cancel()
        return
      }
      primaryTouch = touch
      let point = touch.location(in: view)
      gate.intent.begin(x: Double(point.x), y: Double(point.y))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
      guard let touch = primaryTouch else { return }
      let point = touch.location(in: view)
      gate.intent.move(x: Double(point.x), y: Double(point.y))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
      if let touch = primaryTouch, touches.contains(touch) {
        let point = touch.location(in: view)
        gate.intent.end(x: Double(point.x), y: Double(point.y))
        state = .failed
      }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
      gate.intent.cancel()
      state = .failed
    }

    override func reset() {
      super.reset()
      primaryTouch = nil
    }
  }
}
