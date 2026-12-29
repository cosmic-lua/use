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
    let first = path(at, 0); var time = 0.3
    for way in ways {
      let place = { (part: CGFloat) in CGPoint(x: at.x + 120, y: at.y + way * part) }, one = path(place(0), time)
      for n in 1...10 { move(one, place(CGFloat(n) / 10), time + 0.03 * Double(n)) }
      lift(one, time + 0.35); all.perform(NSSelectorFromString("addPointerEventPath:"), with: one); time += 1
    }
    lift(first, time); all.perform(NSSelectorFromString("addPointerEventPath:"), with: first)
    let send = NSSelectorFromString("synthesizeWithError:"); XCTAssert(unsafeBitCast(all.method(for: send), to: Send.self)(all, send, nil), "no fingers"); sleep(1)
  }

  /// A finger that scrolls beside one that stays still goes from window to window.
  func testBeside() {
    app.launch(); let home = app.otherElements["window home.md"]; waits(home, 60); sleep(1)
    // Both windows are in one column.
    for name in ["a.txt", "b.txt"] {
      page.tap(); waits(app.keyboards.firstMatch); page.typeText("New \(name)\n"); waits(app.otherElements["window \(name)"]); sleep(1)
    }
    let small = app.frame.width <= 600, b = app.otherElements["window b.txt"]
    let names = { self.app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window '")).allElementsBoundByIndex.filter { $0.frame.minX == b.frame.minX }.sorted { $0.frame.minY < $1.frame.minY } }
    let all = names().map(\.identifier); print("the windows of the column:", all, names().map(\.frame)); XCTAssert(all.count >= 2, "\(all)")
    let top = { self.app.otherElements[$0].frame }, at = CGPoint(x: b.frame.minX + 60, y: app.frame.midY)
    picture("b1 before"); let was = names().map(\.frame)
    beside(at, [200, 200, 200]); picture("b2 at the first window")
    if small { XCTAssert(abs(top(all[0]).minY - was.map(\.minY).filter { $0 > 0 }.min()!) < 2, "\(names().map(\.frame))") } else { XCTAssert(names().map(\.frame) != was, "\(was)") }
    let first = names().map(\.frame)
    beside(at, [-30]); XCTAssertEqual(names().map(\.frame), first, "a short way goes back")
    beside(at, [-200]); picture("b3 at the second window")
    if small { XCTAssert(abs(top(all[1]).minY - first[0].minY) < 2, "\(names().map(\.frame))") } else { XCTAssert(names()[1].frame.height > first[1].height, "\(names().map(\.frame))") }
  }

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
    print(app.debugDescription)
  }

  /// Runs `lines` in the tag of the page, one after the other.
  private func runs(_ lines: String...) { for line in lines { end(); page.typeText(line + "\n"); sleep(2) } }
  // The tests run in the order of their names, and the first one needs a new disk.
  func testWords() {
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
    print(app.debugDescription)
  }
}
