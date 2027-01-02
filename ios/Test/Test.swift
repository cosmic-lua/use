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
  /// Waits until the screen stands still: two pictures, a quarter of a second apart, are the same. A cursor that blinks never does, so it goes on
  /// after 3 seconds. The first half second keeps two taps from being one double tap.
  private func stands() {
    usleep(500_000); let ends = Date().addingTimeInterval(2.5); var last = Data()
    while Date() < ends { let now = XCUIScreen.main.screenshot().pngRepresentation; if now == last { return }; last = now; usleep(250_000) }
  }
  /// Waits until `text` has `words`.
  private func says(_ text: XCUIElement, _ words: String, _ line: UInt = #line) {
    let there = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in (text.value as? String)?.contains(words) == true }, object: nil)
    if XCTWaiter().wait(for: [there], timeout: 20) != .completed { picture("no words"); XCTFail("no \(words) in \(text.value ?? "")", line: line) }
  }
  private var page: XCUIElement { app.textViews["tag page"] }

  /// Taps a command in the tag of a window, or of the page. A tag at rest hides its commands, and a tap on its sign `…` shows them.
  private func presses(_ command: String, _ window: XCUIElement? = nil, _ line: UInt = #line) {
    let all = window ?? app, dots = window == nil ? app.buttons["commands page"] : all.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'commands '")).firstMatch, one = all.buttons[command].firstMatch
    // XCTest finds the sign also while it is hidden, and a tap there is one for the text.
    if !one.exists { dots.tap() }; waits(one, 20, line); one.tap()
  }
  /// Puts the cursor at the end of the tag of the page. On a phone, a swipe first brings the end into view.
  private func end() {
    let y = page.frame.midY, at = { (x: CGFloat) in self.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }
    at(200).press(forDuration: 0.05, thenDragTo: at(20)); stands(); picture("tag moved")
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
    // XCTest puts more events into a longer way, and lifts a finger that has no event when another one has. So all fingers go equally far in each step.
    let add = NSSelectorFromString("addPointerEventPath:"), unit = 0.1, far = 4.0, first = path(at, 0); var step = 0
    func rests(_ to: Int) { while step < to { step += 1; move(first, CGPoint(x: at.x + (step % 2 == 0 ? 0 : far), y: at.y), unit * Double(step)) } }
    all.perform(add, with: first); rests(Int(0.6 / unit))
    for way in ways {
      let from = step, count = Int(abs(way) / far), one = path(CGPoint(x: at.x + 120, y: at.y), unit * Double(from))
      for n in 1...count { move(one, CGPoint(x: at.x + 120, y: at.y + (way < 0 ? -far : far) * CGFloat(n)), unit * Double(from + n)) }
      lift(one, unit * Double(from + count)); all.perform(add, with: one); rests(from + count + Int(0.3 / unit))
    }
    lift(first, unit * Double(step))
    let send = NSSelectorFromString("synthesizeWithError:"); XCTAssert(unsafeBitCast(all.method(for: send), to: Send.self)(all, send, nil), "no fingers"); stands()
  }

  /// A finger that scrolls beside one that stays still goes from window to window: into view on a phone, and to the largest size on an iPad. The text above is long,
  /// so one finger that goes up would only scroll it.
  private func goes_beside() {
    runs("seq 300 > ~/b.txt", "~/b.txt")
    let all = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window '")), b = app.otherElements["window b.txt"], small = app.frame.width <= 600; waits(b)
    func on(_ one: XCUIElement) -> CGPoint { CGPoint(x: one.frame.minX + 60, y: min(one.frame.midY, app.frame.height * 0.8)) }
    let at = on(b)
    func here() -> String { let its = all.allElementsBoundByIndex.filter { small ? $0.isHittable : $0.frame.minX <= at.x && $0.frame.maxX > at.x }; return its.max { $0.frame.height < $1.frame.height }?.identifier ?? "none" }
    let was = b.frame; beside(at, [32]); XCTAssertEqual(b.frame, was, "a short way does not go back")
    beside(at, [100]); picture("14a window above"); XCTAssertNotEqual(here(), "window b.txt"); XCTAssertNotEqual(here(), "none")
    beside(on(app.otherElements[here()]), [-100]); picture("14b window below"); XCTAssertEqual(here(), "window b.txt")
    XCTAssertFalse(app.buttons["map b.txt"].exists, "the fingers opened the map")
    // The other tests need the space.
    presses("Del", b); XCTAssert(b.waitForNonExistence(timeout: 5), "the window did not close")
  }

  /// The text views after random changes, and the columns of a text (ios/App/Trial.swift). The app has no machine then, so the disk stays new.
  func testTrial() {
    app.launchArguments = ["trial"]; app.launch(); let told = app.staticTexts["trial"]; waits(told, 180); XCTAssertEqual(told.label, "no faults")
  }

  func testWindows() {
    app.launch(); picture("0 start")
    let home = app.otherElements["window home.md"]
    waits(home, 60); stands(); picture("1 first page")
    // A command in the tag of the page runs in a window of its own.
    page.tap(); waits(app.keyboards.firstMatch); page.typeText("date; pwd; ls /"); picture("2 typed"); page.typeText("\n")
    let out = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS '+'")).firstMatch
    waits(out); stands(); picture("3 output")
    app.buttons["column 1"].tap(); stands(); picture("4 first column")
    app.swipeLeft(); stands(); picture("5 swiped")
    app.swipeRight(); stands(); picture("6 back")
    // A shell takes the lines at the end of its text.
    end(); page.typeText("win\n")
    let shell = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS '+win'")).firstMatch
    waits(shell); stands(); picture("7 shell")
    let text = shell.textViews.element(boundBy: 1); text.tap(); text.typeText("echo $((6 * 7))\n"); says(text, "42"); picture("8 answer")
    // Empty columns have a tag of their own, with the command that closes them.
    let columns = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'column '")), count = columns.count
    for n in 1...4 { presses("Newcol"); waits(app.buttons["column \(count + n)"]) }
    picture("9 four new columns")
    XCTAssert(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard is over an empty column")
    for n in (1...4).reversed() {
      let column = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'commands ' AND identifier != 'commands page'")).allElementsBoundByIndex.filter(\.isHittable)
      // The tags of the columns are above those of the windows, and the last column is at the right.
      column.min { ($0.frame.minY.rounded(), -$0.frame.minX) < ($1.frame.minY.rounded(), -$1.frame.minX) }?.tap()
      let close = app.buttons.matching(identifier: "Delcol").allElementsBoundByIndex.last { $0.isHittable }; if close == nil { picture("no Delcol"); XCTFail("no Delcol\n\(app.debugDescription)"); return }
      close!.tap(); if !app.buttons["column \(count + n)"].waitForNonExistence(timeout: 10) { picture("not closed"); XCTFail("not closed") }
    }
    picture("10 closed")
    // `Go` has a list, and a tap on a line goes there.
    end(); page.typeText("Go home")
    let line = app.scrollViews["choices"].buttons.matching(NSPredicate(format: "label CONTAINS 'home.md'")).firstMatch; waits(line); picture("11 go"); line.tap()
    let went = expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: home); wait(for: [went], timeout: 15); picture("12 went")
    XCUIDevice.shared.orientation = .landscapeLeft; stands(); picture("13 landscape")
    XCUIDevice.shared.orientation = .portrait; stands(); picture("14 portrait")
    goes_beside()
    print(app.debugDescription)
  }
  /// Runs `lines` in the tag of the page, one after the other.
  private func runs(_ lines: String...) { for line in lines { end(); page.typeText(line + "\n"); sleep(1); stands() } }
  // The tests run in the order of their names, and the first one needs a new disk.
  func testWords() {
    app.launch(); waits(page, 60); stands()
    // A closed section takes no space in the rendered text, and in its source.
    runs("printf '# One\\n\\nfirst\\n\\n## Two\\n\\nhidden\\n\\n## Three\\n\\nlast\\n' > ~/heads.md", "~/heads.md")
    let guide = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS 'heads.md'")).firstMatch, signs = guide.buttons.matching(identifier: "section")
    waits(guide); waits(signs.firstMatch); stands(); picture("15 sections")
    let closed = guide.buttons.matching(NSPredicate(format: "label == 'Open the section'"))
    signs.element(boundBy: 1).tap(); waits(closed.firstMatch); picture("16 section closed")
    presses("Source", guide); stands(); waits(closed.firstMatch); picture("17 source closed")
    closed.firstMatch.tap(); XCTAssert(closed.firstMatch.waitForNonExistence(timeout: 10), "the section did not open"); picture("18 source open")
    // A tap on a short time shows it in full.
    runs("echo 2026-12-01T10:00:00Z > ~/time.md", "~/time.md")
    let clock = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS 'time.md'")).firstMatch; waits(clock)
    let words = clock.textViews.element(boundBy: 1); words.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 30, dy: 26)).tap(); stands(); picture("19 time")
    XCTAssert(clock.staticTexts["full time"].waitForExistence(timeout: 5), "no box with the full time")
    runs("Info"); stands(); picture("20 info")
    // A program goes on after the app was long in the background. After iOS has ended the app there, the shell starts again in its window.
    runs("cd practice && win"); let shell = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS 'practice/+win'")).firstMatch, typed = shell.textViews.element(boundBy: 1)
    waits(shell); typed.tap(); typed.typeText("x=kept\n"); stands()
    func back(_ how: String, _ x: String) {
      XCUIDevice.shared.press(.home); sleep(45); if how == "ended" { app.terminate(); app.launch() } else { app.activate() }
      waits(shell, 60); stands(); picture("20 back \(how)"); typed.tap(); typed.typeText("echo $x-\(how)\n"); says(typed, "\n\(x)-\(how)"); picture("20 goes on \(how)")
    }
    back("waited", "kept"); back("ended", "")
    presses("Del", shell); XCTAssert(shell.waitForNonExistence(timeout: 5), "the shell did not close")
    // An environment has other files, and the app opens it again at its next start.
    let work = app.descendants(matching: .any)["ready work"]
    runs("Switch work"); waits(work, 60); waits(app.otherElements["window home.md"]); XCTAssert(app.otherElements["window +Info"].waitForNonExistence(timeout: 5), "the window of the first environment is still there"); picture("20a switched")
    app.terminate(); app.launch(); waits(work, 60)
    runs("Switch"); waits(app.otherElements["window +Switch"]); stands(); picture("20b list"); runs("Switch /"); waits(app.descendants(matching: .any)["ready"], 60); waits(app.otherElements["window +Info"]); picture("20c back")
    // The person gives a key in a field. The programs see only its name, and it stays after a lock.
    runs("Keys api.example.com"); let keys = app.otherElements["window +Keys"], secret = keys.secureTextFields["key"]; waits(keys); waits(secret); secret.tap(); secret.typeText("a-key-of-mine\n")
    XCTAssert(secret.waitForNonExistence(timeout: 20), "the key was not taken"); stands(); picture("20g key"); presses("Del", keys); XCTAssert(keys.waitForNonExistence(timeout: 5), "Keys did not close")
    // The node of the machine is on no tailnet here.
    runs("cat /net/tailnet/status"); let state = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS '+cat'")).firstMatch; waits(state, 30)
    let stopped = expectation(for: NSPredicate { _, _ in (state.textViews.element(boundBy: 1).value as? String ?? "").contains("Stopped") }, evaluatedWith: nil); wait(for: [stopped], timeout: 30)
    presses("Del", state); XCTAssert(state.waitForNonExistence(timeout: 5), "cat did not close")
    runs("Tailnet"); let tailnet = app.otherElements["window +Tailnet"]; waits(tailnet); stands(); picture("20j tailnet"); presses("Del", tailnet); XCTAssert(tailnet.waitForNonExistence(timeout: 5), "Tailnet did not close")
    // The lock encrypts the disk. The app then asks for the key at its next start, and a second `Lock` closes the machine.
    let open = app.descendants(matching: .any)["ready"]
    runs("echo 'hidden words' > ~/hidden.md", "Lock"); waits(open, 120); stands(); picture("20d locked")
    app.terminate(); app.launch(); waits(open, 60); runs("cat ~/hidden.md /mnt/factotum/ctl; ls /disk; echo over"); let listed = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS '+cat'")).firstMatch; waits(listed); stands(); picture("20e opened")
    says(listed.textViews.element(boundBy: 1), "\nover"); let text = listed.textViews.element(boundBy: 1).value as? String ?? ""; XCTAssert(text.contains("hidden words") && text.contains("locked.db") && text.contains("api.example.com") && !text.contains("a-key-of-mine") && !text.contains("machine.db"), text)
    presses("Del", listed); runs("Lock"); let unlock = app.buttons["Unlock"]; waits(unlock); picture("20f closed"); unlock.tap(); waits(open, 60); stands()
    // Only the person deletes a key, by a button that names the host.
    runs("Keys"); waits(keys); runs("echo forget api.example.com > $(grep -l Keys /mnt/acme/*/tag | head -n 1 | sed 's/tag$/ctl/')"); let delete = keys.buttons["key"]; waits(delete); picture("20h delete"); XCTAssert(delete.label.contains("api.example.com"), delete.label)
    delete.tap(); XCTAssert(delete.waitForNonExistence(timeout: 20), "the key was not deleted"); picture("20i deleted"); presses("Del", keys); XCTAssert(keys.waitForNonExistence(timeout: 5), "Keys did not close")
    // The map shows all windows, and a tap opens one.
    let home = app.otherElements["window home.md"]
    presses("Map"); let small = app.buttons["map home.md"]; waits(small); picture("21 map")
    small.tap(); XCTAssert(small.waitForNonExistence(timeout: 5), "the map is still there"); waits(home); picture("22 from map"); XCTAssert(home.isHittable, "not at the window")
    // A drag moves a window to the first column.
    presses("Map"); waits(small); let other = app.buttons["map time.md"]; waits(other)
    other.press(forDuration: 0.1, thenDragTo: small); stands(); picture("23 map moved")
    let moved = expectation(for: NSPredicate { _, _ in abs(other.frame.midX - small.frame.midX) < 5 }, evaluatedWith: nil); wait(for: [moved], timeout: 10)
    app.pinch(withScale: 2, velocity: 1); XCTAssert(small.waitForNonExistence(timeout: 5), "two fingers did not close the map"); picture("24 pinched open")
    app.pinch(withScale: 0.4, velocity: -1); waits(small); picture("25 pinched")
    small.tap(); waits(home); stands()
    // On an iPad, a column shows three windows, and a bar has the letters of the others.
    if UIDevice.current.userInterfaceIdiom == .pad {
      runs("echo four > ~/four.md", "~/four.md", "echo five > ~/five.md", "~/five.md")
      let letters = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'letter '")); waits(letters.firstMatch); picture("26 letters")
      let one = letters.element(boundBy: letters.count - 1), name = one.identifier; one.tap()
      XCTAssert(app.buttons[name].waitForNonExistence(timeout: 5), "the window did not come into view"); picture("27 letter")
      app.buttons.matching(identifier: "handle").allElementsBoundByIndex.last { $0.isHittable }?.tap(); stands(); picture("28 most")
      // A picture of a window that is not in view.
      runs("cp /mnt/acme/$(grep time.md /mnt/acme/index | head -n 1 | cut -d '\"' -f 4)/window ~/away.png", "~/away.png"); stands(); picture("29 window out of view"); waits(app.otherElements["window away.png"])
    }
    print(app.debugDescription)
  }

  /// Comments and drawings on a text. It runs last, because it leaves windows.
  func testWritesMarks() {
    app.launch(); waits(page, 60); stands()
    // A comment is a line beside its words, in the rendered text and in its source. A tap opens it in a window.
    runs("printf 'two cups of beans\\n\\nlast line\\n' > ~/marks.md", "Comments add ~/marks.md cups 'how many?'", "~/marks.md")
    let one = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS 'marks.md' AND NOT identifier CONTAINS '+Comment'")).firstMatch, sign = one.buttons["comment sign"]
    let talk = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS '+Comment' AND NOT identifier CONTAINS '+Comments'")).firstMatch
    waits(one); waits(sign); XCTAssertEqual(sign.label, "Comment: you: how many?"); picture("30 comment")
    presses("Source", one); stands(); waits(sign); picture("31 source"); presses("View", one); stands(); waits(sign)
    sign.tap(); waits(talk); stands(); picture("32 comment window")
    let message = talk.textViews["message"]; waits(message); message.tap(); waits(app.keyboards.firstMatch); stands(); message.typeText("only ten"); picture("33 answer"); talk.buttons["send"].tap(); stands()
    presses("Close", talk); XCTAssert(talk.waitForNonExistence(timeout: 10) || sign.waitForNonExistence(timeout: 10), "the comment did not close"); stands(); picture("34 closed")
    if talk.exists { presses("Del", talk); stands() }
    runs("~/marks.md"); stands(); waits(one); XCTAssertFalse(sign.exists, "the line of the comment is still there")
    // One finger draws a box around words, moves it, and writes a text.
    presses("Draw"); let paper = one.otherElements["drawing"]; waits(one.buttons["Box"]); waits(paper)
    func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate { paper.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }
    presses("Box", one); stands(); at(14, 10).press(forDuration: 0.1, thenDragTo: at(110, 44)); stands(); picture("35 box")
    at(14, 27).tap(); stands(); picture("36 chosen"); at(110, 27).press(forDuration: 0.1, thenDragTo: at(150, 60)); stands(); picture("37 moved")
    // The window can be small on an iPad.
    presses("Text", one); stands(); at(200, min(160, paper.frame.height - 24)).tap(); let field = app.textFields["text on the window"]; waits(field); field.typeText("buy\n"); XCTAssert(field.waitForNonExistence(timeout: 5), "the field did not close"); stands(); picture("38 text")
    presses("Done", one); XCTAssert(one.buttons["Box"].waitForNonExistence(timeout: 5), "the drawing did not end"); picture("39 done")
    runs("cat /mnt/marks/index"); let listed = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS '+cat'")).firstMatch; waits(listed); stands()
    says(listed.textViews.element(boundBy: 1), "\"buy\""); let marks = listed.textViews.element(boundBy: 1).value as? String ?? ""; picture("40 marks"); XCTAssert(marks.contains("\"buy\""), marks)
    // Programs take pictures of the page and of the window with the marks.
    runs("cp /dev/screen ~/all.png; cp /mnt/acme/$(grep marks.md /mnt/acme/index | head -n 1 | cut -d '\"' -f 4)/window ~/one.png; echo took both"); let took = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS '+cp'")).firstMatch; waits(took); stands()
    says(took.textViews.element(boundBy: 1), "took both"); let told = took.textViews.element(boundBy: 1).value as? String ?? ""; picture("41 took"); XCTAssert(told.contains("took both") && !told.contains("cp:"), told)
    runs("~/all.png"); stands(); picture("42 picture of the page"); runs("~/one.png"); stands(); picture("43 picture of the window")
    // The drag moved the box, whose sides are still as long as they were.
    let shapes = marks.split(separator: "\n").compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }.flatMap { $0["shapes"] as? [[String: Any]] ?? [] }, boxes = shapes.filter { $0["kind"] as? String == "box" }.compactMap { $0["points"] as? [Double] }
    let box = boxes.first ?? []; XCTAssert(boxes.count == 1 && box.count == 4, marks)
    let wide: Double = box[2] - box[0], high: Double = box[3] - box[1]; XCTAssert(abs(wide - 96) < 6 && abs(high - 34) < 6, marks)
  }

  /// Taps on a text select a word, then larger parts of the text, and the menu follows.
  func testWordsByTaps() {
    app.launch(); waits(page, 60); stands()
    runs("printf 'One small part. Two (or more) parts. Three.\\n\\nFive words here. Six.\\n' > ~/taps.md", "~/taps.md")
    let one = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'window ' AND identifier CONTAINS 'taps.md'")).firstMatch; waits(one)
    stands(); picture("t0 text")
    let text = one.textViews.element(boundBy: 1), copy = app.menuItems["Copy"]
    let word = text.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 66, dy: 25)), away = text.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 60, dy: 320))
    word.doubleTap(); picture("t1 word"); XCTAssert(copy.waitForExistence(timeout: 5), "no menu"); picture("t2 its menu")
    word.tap(); stands(); picture("t3 sentence")
    word.tap(); stands(); picture("t4 paragraph")
    word.tap(); stands(); picture("t5 all")
    word.tap(); stands(); picture("t6 nothing")
    word.press(forDuration: 0.6); stands(); picture("t7 long press")
    word.tap(); stands(); picture("t8 more")
    // The selection stays in sight while the cursor is in the tag.
    one.textViews.matching(NSPredicate(format: "identifier BEGINSWITH 'tag'")).firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap(); stands(); picture("t9 tag")
    away.tap(); stands(); picture("t10 away")
    word.doubleTap(); word.tap(); stands(); picture("t11 quick taps")
    // The same in the source.
    away.tap(); presses("Source", one); stands()
    // The second tap of XCTest begins at the moment when the first one ends. While that one opens the keyboard, iOS at times never sends the second to the
    // app (3 of 22 times in a trace of all touches), so the test then taps again.
    word.doubleTap(); if !copy.waitForExistence(timeout: 5) { picture("t12 lost tap"); word.doubleTap() }
    picture("t12 word of the source"); XCTAssert(copy.waitForExistence(timeout: 5), "no word"); picture("t13 its menu")
    word.tap(); stands(); picture("t14 its sentence"); XCTAssert(copy.waitForExistence(timeout: 5), "no sentence")
    // The first tap beside the text only closes the menu.
    away.tap(); stands(); away.tap(); stands(); picture("t15 nothing in the source")
    // The menu of the cursor can lie over the word, as on an iPad.
    if app.menuItems["Select All"].exists { away.tap(); stands() }
    word.doubleTap(); word.tap(); stands(); picture("t16 quick taps in the source"); XCTAssert(copy.waitForExistence(timeout: 5), "nothing after quick taps")
  }
}
