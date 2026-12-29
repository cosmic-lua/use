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

  /// Puts the cursor at the end of the tag of the page. On a phone, a swipe first brings the end into view.
  private func end() {
    let y = page.frame.midY, at = { (x: CGFloat) in self.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }
    at(200).press(forDuration: 0.05, thenDragTo: at(20)); sleep(1); picture("tag moved")
    page.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap(); waits(app.keyboards.firstMatch)
  }

  /// One finger stays at `at` for a while, and another one beside it goes by each of `ways`. XCTest has no public way to do this.
  private func beside(_ at: CGPoint, _ ways: [CGFloat]) {
    typealias New = @convention(c) (NSObject, Selector, CGPoint, Double) -> NSObject
    typealias Move = @convention(c) (NSObject, Selector, CGPoint, Double) -> Void
    typealias Lift = @convention(c) (NSObject, Selector, Double) -> Void
    typealias Named = @convention(c) (NSObject, Selector, NSString, Int) -> NSObject
    typealias Send = @convention(c) (NSObject, Selector, UnsafeMutableRawPointer?) -> Bool
    func new(_ name: String) -> NSObject { (NSClassFromString(name) as AnyObject).perform(NSSelectorFromString("alloc")).takeUnretainedValue() as! NSObject }
    func path(_ at: CGPoint, _ time: Double) -> NSObject { let one = new("XCPointerEventPath"), does = NSSelectorFromString("initForTouchAtPoint:offset:"); return unsafeBitCast(one.method(for: does), to: New.self)(one, does, at, time) }
    func move(_ one: NSObject, _ to: CGPoint, _ time: Double) { let does = NSSelectorFromString("moveToPoint:atOffset:"); unsafeBitCast(one.method(for: does), to: Move.self)(one, does, to, time) }
    func lift(_ one: NSObject, _ time: Double) { let does = NSSelectorFromString("liftUpAtOffset:"); unsafeBitCast(one.method(for: does), to: Lift.self)(one, does, time) }
    let empty = new("XCSynthesizedEventRecord"), named = NSSelectorFromString("initWithName:interfaceOrientation:"), all = unsafeBitCast(empty.method(for: named), to: Named.self)(empty, named, "beside", 1)
    let first = path(at, 0); var time = 0.9
    for way in ways {
      let place = { (part: CGFloat) in CGPoint(x: at.x + 120, y: at.y + way * part) }, one = path(place(0), time)
      for n in 1...10 { move(one, place(CGFloat(n) / 10), time + 0.03 * Double(n)) }
      lift(one, time + 0.35); all.perform(NSSelectorFromString("addPointerEventPath:"), with: one); time += 1
    }
    lift(first, time); all.perform(NSSelectorFromString("addPointerEventPath:"), with: first)
    let send = NSSelectorFromString("synthesizeWithError:"); XCTAssert(unsafeBitCast(all.method(for: send), to: Send.self)(all, send, nil), "no fingers"); sleep(1)
  }

  /// A finger that scrolls beside one that stays still goes from window to window.
  private func goes_beside() {
    for name in ["a.txt", "b.txt"] { runs("New \(name)"); waits(app.otherElements["window \(name)"]) }
    let all = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window '")), small = app.frame.width <= 600
    let frames = { all.allElementsBoundByIndex.map { "\($0.identifier) \($0.frame)" }.sorted() }, here = { all.allElementsBoundByIndex.first { $0.isHittable }?.identifier ?? "none" }
    let at = CGPoint(x: app.otherElements["window b.txt"].frame.minX + 60, y: app.frame.midY)
    let last = here(), was = frames(); print("last:", last, was); picture("14a last window")
    beside(at, [200]); let above = here(), high = frames(); print("above:", above, high); picture("14b above")
    if small { XCTAssertNotEqual(above, last, "the scroll went to no other window") }
    beside(at, [-30]); XCTAssertEqual(frames(), high, "a short way goes back")
    beside(at, [200, -200]); print("back:", here(), frames()); picture("14c back")
    if small { XCTAssertEqual(here(), last, "the scroll did not come back \(app.staticTexts["traced"].label.suffix(6000))") } else { XCTAssertNotEqual(frames(), high, "no window grew") }
  }

  func testPassive() { tries(["-passive", "YES"]) }
  func testActive() { tries([]) }
  private func tries(_ with: [String]) {
    continueAfterFailure = true; app.launchArguments = with; app.launch(); waits(page, 60); sleep(3)
    for name in ["a.txt", "b.txt"] { runs("New \(name)"); waits(app.otherElements["window \(name)"]) }
    let all = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window '")), here = { all.allElementsBoundByIndex.first { $0.isHittable }?.identifier ?? "none" }
    let at = CGPoint(x: 60, y: app.frame.midY); var said = "SAID \(with.count) \(here())"
    for ways in [[200.0], [-30], [200], [-200], [-200, -200], [200, 200]] as [[CGFloat]] { beside(at, ways); said += " \(ways)>\(here())"; picture("t\(with.count) \(ways)") }
    let trace = app.staticTexts["traced"].label; XCTFail(said); for n in stride(from: 0, to: trace.count, by: 900) { XCTFail("T\(with.count) \(n) " + trace.dropFirst(n).prefix(900)) }
  }

  func laterWindows() {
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
    end(); page.typeText("Shell\n")
    let shell = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS 'Shell'")).firstMatch
    waits(shell); sleep(2); picture("7 shell")
    let text = shell.textViews.element(boundBy: 1); text.tap(); text.typeText("echo $((6 * 7))\n"); sleep(2); picture("8 answer")
    XCTAssert((text.value as? String)?.contains("42") == true, "\(text.value ?? "")")
    // Empty columns have a tag of their own, with the command that closes them.
    let columns = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'column '")), count = columns.count
    for n in 1...4 { app.buttons["Newcol"].tap(); waits(app.buttons["column \(count + n)"]) }
    picture("9 four new columns")
    XCTAssert(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard is over an empty column")
    for n in (1...4).reversed() {
      let close = app.buttons.matching(identifier: "Delcol").allElementsBoundByIndex.last { $0.isHittable }; if close == nil { picture("no Delcol"); XCTFail("no Delcol\n\(app.debugDescription)"); return }
      close!.tap(); if !app.buttons["column \(count + n)"].waitForNonExistence(timeout: 10) { picture("not closed"); XCTFail("not closed") }
    }
    picture("10 closed")
    // `Go` has a list, and a tap on a line goes there.
    end(); page.typeText("Go home")
    let line = app.scrollViews["choices"].buttons.matching(NSPredicate(format: "label CONTAINS 'home.md'")).firstMatch; waits(line); picture("11 go"); line.tap()
    let went = expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: home); wait(for: [went], timeout: 15); picture("12 went")
    XCUIDevice.shared.orientation = .landscapeLeft; sleep(2); picture("13 landscape")
    XCUIDevice.shared.orientation = .portrait; sleep(2); picture("14 portrait")
    goes_beside()
    print(app.debugDescription)
  }

  /// Runs `lines` in the tag of the page, one after the other.
  private func runs(_ lines: String...) { for line in lines { end(); page.typeText(line + "\n"); sleep(2) } }
  // The tests run in the order of their names, and the first one needs a new disk.
  func laterWords() {
    app.launch(); waits(page, 60); sleep(3)
    // A closed section takes no space in the rendered text, and in its source.
    runs("printf '# One\\n\\nfirst\\n\\n## Two\\n\\nhidden\\n\\n## Three\\n\\nlast\\n' > ~/heads.md", "~/heads.md")
    let guide = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS 'heads.md'")).firstMatch, signs = guide.buttons.matching(identifier: "section")
    waits(guide); waits(signs.firstMatch); sleep(1); picture("15 sections")
    let closed = guide.buttons.matching(NSPredicate(format: "label == 'Open the section'"))
    signs.element(boundBy: 1).tap(); waits(closed.firstMatch); picture("16 section closed")
    guide.buttons["Edit"].firstMatch.tap(); sleep(2); waits(closed.firstMatch); picture("17 source closed")
    closed.firstMatch.tap(); XCTAssert(closed.firstMatch.waitForNonExistence(timeout: 10), "the section did not open"); picture("18 source open")
    // A tap on a short time shows it in full.
    runs("echo 2026-12-01T10:00:00Z > ~/time.md", "~/time.md")
    let clock = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS 'time.md'")).firstMatch; waits(clock)
    let words = clock.textViews.element(boundBy: 1); words.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 30, dy: 26)).tap(); sleep(1); picture("19 time")
    XCTAssert(clock.staticTexts["full time"].exists, "no box with the full time")
    runs("Info"); sleep(2); picture("20 info")
    // The map shows all windows, and a tap opens one.
    let home = app.otherElements["window home.md"]
    app.buttons["Map"].firstMatch.tap(); let small = app.buttons["map home.md"]; waits(small); picture("21 map")
    small.tap(); XCTAssert(small.waitForNonExistence(timeout: 5), "the map is still there"); waits(home); picture("22 from map"); XCTAssert(home.isHittable, "not at the window")
    // A drag moves a window to the first column.
    app.buttons["Map"].firstMatch.tap(); waits(small); let other = app.buttons["map time.md"]; waits(other)
    other.press(forDuration: 0.1, thenDragTo: small); sleep(2); picture("23 map moved")
    XCTAssert(abs(other.frame.midX - small.frame.midX) < 5, "the window did not move")
    app.pinch(withScale: 2, velocity: 1); XCTAssert(small.waitForNonExistence(timeout: 5), "two fingers did not close the map"); picture("24 pinched open")
    app.pinch(withScale: 0.4, velocity: -1); waits(small); picture("25 pinched")
    print(app.debugDescription)
  }
}
