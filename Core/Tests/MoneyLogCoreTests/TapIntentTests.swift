import XCTest

@testable import MoneyLogCore

final class TapIntentTests: XCTestCase {
  func testHorizontalVerticalAndDiagonalDragsCannotActivateButtons() {
    for (x, y) in [(100.0, 0.0), (0.0, 100.0), (70.0, 70.0)] {
      var intent = TapIntent()
      intent.begin(x: 0, y: 0)
      intent.move(x: x, y: y)
      intent.end(x: x, y: y)
      XCTAssertFalse(intent.allowsActivation)
    }
  }

  func testReturningToOriginDoesNotTurnSwipeIntoTap() {
    var intent = TapIntent()
    intent.begin(x: 100, y: 100)
    intent.move(x: 200, y: 100)
    intent.move(x: 100, y: 100)
    intent.end(x: 100, y: 100)
    XCTAssertFalse(intent.allowsActivation)
  }

  func testNextSeparateTapWorksImmediatelyAfterSwipe() {
    var intent = TapIntent()
    intent.begin(x: 0, y: 0)
    intent.move(x: 100, y: 0)
    intent.end(x: 100, y: 0)
    XCTAssertFalse(intent.allowsActivation)
    intent.begin(x: 100, y: 0)
    intent.end(x: 100, y: 0)
    XCTAssertTrue(intent.allowsActivation)
  }

  func testSmallFingerJitterIsAllowedButCancelledTouchIsNot() {
    var intent = TapIntent()
    intent.begin(x: 100, y: 100)
    intent.move(x: 103, y: 104)
    intent.end(x: 102, y: 101)
    XCTAssertTrue(intent.allowsActivation)
    intent.begin(x: 100, y: 100)
    intent.cancel()
    intent.end(x: 100, y: 100)
    XCTAssertFalse(intent.allowsActivation)
  }

  func testFinalLocationRejectsMovementEvenWithoutIntermediateEvents() {
    var intent = TapIntent()
    intent.begin(x: 0, y: 0)
    intent.end(x: 0, y: 100)
    XCTAssertFalse(intent.allowsActivation)
  }
}
