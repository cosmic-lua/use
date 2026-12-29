import XCTest

/// Uses the app as a person does, from its first start on. Each step leaves a picture.
final class Test: XCTestCase {
  private let app = XCUIApplication()
  override func setUp() { continueAfterFailure = false }
  private func picture(_ name: String) {
    let one = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); one.name = name; one.lifetime = .keepAlways; add(one)
  }
  private func waits(_ one: XCUIElement, _ seconds: Double = 20, _ line: UInt = #line) {
    if !one.waitForExistence(timeout: seconds) { picture("missing"); XCTFail("\(one) is not there\n\(app.debugDescription)", line: line) }
  }
  private var page: XCUIElement { app.textViews["tag page"] }

  func testWindows() {
    app.launch(); picture("0 start")
    let home = app.otherElements["window home.md"]
    waits(home, 60); sleep(1); picture("1 first page")
    // A command in the tag of the page runs in a window of its own.
    page.tap(); waits(app.keyboards.firstMatch); page.typeText("date; pwd; ls /"); picture("2 typed"); page.typeText("\n")
    let out = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS '+'")).firstMatch
    waits(out); sleep(2); picture("3 output")
    app.buttons["column 1"].tap(); sleep(1); picture("4 first column")
    app.swipeLeft(); sleep(1); picture("5 swiped")
    app.swipeRight(); sleep(1); picture("6 back")
    // A shell takes the lines at the end of its text.
    page.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.9)).tap(); page.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 15) + "Shell\n")
    let shell = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS 'Shell'")).firstMatch
    waits(shell); sleep(2); picture("7 shell")
    let text = shell.textViews.element(boundBy: 1); text.tap(); text.typeText("echo $((6 * 7))\n"); sleep(2); picture("8 answer")
    XCTAssert((text.value as? String)?.contains("42") == true, "\(text.value ?? "")")
    print(app.debugDescription)
  }
}
