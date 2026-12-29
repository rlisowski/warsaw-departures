import XCTest
final class Walk: XCTestCase {
  @MainActor func snap(_ n: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a) }
  @MainActor func testSeeded() throws {
    let app = XCUIApplication(); app.launch(); sleep(3); snap("a-board"); app.swipeUp(); sleep(1); snap("b-scrolled")
    print("LABELS", app.descendants(matching: .any).allElementsBoundByIndex.map(\.label).filter { $0.contains(" to ") || $0.contains("pdated") || $0.contains("load") })
    app.terminate()
    app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    app.launch(); sleep(3); snap("c-large"); app.swipeUp(); sleep(1); snap("d-large2")
    app.terminate(); app.launchArguments = []; app.launch(); sleep(2)
    app.buttons["Change stop"].firstMatch.tap(); sleep(1); snap("e-change")
    app.buttons.firstMatch.tap(); sleep(1); snap("f-cancelled-change")
  }
}
