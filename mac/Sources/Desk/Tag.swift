import AppKit
import Host

/// What has a tag: the page, a column or a window.
protocol Owner: AnyObject {
  var id: String { get }
  var page: Page? { get }
  /// The words at the right end of the tag.
  var status: Status { get }
  /// Whether the commands in the tag stand out.
  var active: Bool { get }
}

/// The tag of `owner`: a text whose words can be commands.
final class Tag: Text {
  weak var owner: Owner?
  /// The parts of the text that are commands, according to the program.
  var words: [NSRange] = [] { didSet { needsDisplay = true } }
  /// The commands that have nothing to do now, which are not in `words`.
  var dim: [NSRange] = [] { didSet { needsDisplay = true } }
  /// Whether the person typed in the tag since the last line of it ran.
  var fresh = false
  /// The line that returns after a search that replaces it.
  private(set) var was = ""
  private func stays() { if line.firstMatch(of: /^Look\b/) == nil { was = line } }
  private var under: NSRange?, down = false
  // Each tag takes back its own changes. After a change by the program, the places of the earlier ones are not right any more.
  private let undoes = UndoManager()
  override var undoManager: UndoManager? { undoes }
  override func replace(_ range: NSRange, with text: String) { super.replace(range, with: text); undoes.removeAllActions(); shows() }
  override var lineHeight: CGFloat { look.tall }
  var window_: WindowView? { owner as? WindowView }

  init(look: Look, owner: Owner) { self.owner = owner; super.init(look: look); allowsUndo = true; dressed() }
  override init(look: Look) { fatalError("use init(look:owner:)") }
  required init?(coder: NSCoder) { fatalError("use init(look:owner:)") }
  override var attributes: [NSAttributedString.Key: Any] { [.font: look.mono, .foregroundColor: look.ink] }
  override func dressed() { super.dressed(); textContainerInset = NSSize(width: 8, height: 6) }
  /// The width of the tag with all of its words in one line, and room for the cursor.
  var wide: CGFloat { (textStorage!.size().width + 20).rounded(.up) }
  /// The height of the tag in `width` points.
  func height(in width: CGFloat) -> CGFloat {
    if frame.width != width { setFrameSize(NSSize(width: width, height: frame.height)) }
    // The line of a list takes the place of the whole tag, so that nothing below it moves.
    high = hides > 0 ? max(high, textHeight + 12) : textHeight + 12
    return high
  }
  private(set) var high = 0.0

  // MARK: The lists of `Go` and `Do`

  /// The list of the program for the line, and the number of the chosen one.
  private var choices: [Message.Choice] = [], chosen = 0
  /// The number of letters at the start that are not in sight: while the line has a list, only the line is.
  private(set) var hides = 0
  /// Whether the cursor is here, and whether a shortcut wrote `Go` or `Do` over the line.
  private var has = false, over = false
  /// The place of the first letter after the bar and its space, or 0 without a bar.
  private var start: Int { let past = bar + 1; return past > content.length ? 0 : past < content.length && content.character(at: past) == 32 ? past + 1 : past }
  /// Whether the line has a list of the program. The list itself can come a little later.
  private var lists: Bool {
    guard let page = owner?.page, let what = text.firstMatch(of: /^[^|]*\|\s*(Go|Do)\s/)?.1 else { return false }
    return !page.theirs.contains(String(what)) && window_?.state.input != true && window_?.asking == nil
  }
  func choose(_ all: [Message.Choice], _ at: Int) { choices = all; chosen = at; shows() }
  /// Shows the line alone and the list, while the cursor is in the tag.
  private func shows() {
    let now = has && lists ? start : 0
    if now != hides {
      hides = now; let all = NSRange(location: 0, length: content.length), manager = layoutManager!
      manager.invalidateGlyphs(forCharacterRange: all, changeInLength: 0, actualCharacterRange: nil); manager.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
      if hides > 0 { setSelectedRanges(selectedRanges, affinity: .downstream, stillSelecting: false) }
      needsDisplay = true; owner?.page?.needsLayout = true
    }
    owner?.page?.list.show(self, hides > 0 ? choices : [], chosen)
  }
  @objc(layoutManager:shouldGenerateGlyphs:properties:characterIndexes:font:forGlyphRange:) func layoutManager(_ manager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>, properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>, font: NSFont, forGlyphRange range: NSRange) -> Int {
    guard range.length > 0, characterIndexes[0] < hides else { return 0 }
    let all = (0..<range.length).map { characterIndexes[$0] < hides ? .null : properties[$0] }
    manager.setGlyphs(glyphs, properties: all, characterIndexes: characterIndexes, font: font, forGlyphRange: range)
    return range.length
  }
  /// The cursor stays in the letters in sight.
  override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
    let first = min(hides, content.length)
    super.setSelectedRanges(first == 0 ? ranges : ranges.map { let one = $0.rangeValue, from = max(one.location, first); return NSValue(range: NSRange(location: from, length: max(NSMaxRange(one), from) - from)) }, affinity: affinity, stillSelecting: stillSelecting)
  }
  /// Reports a key of the list, or the number of a line. The program answers.
  func picks(_ how: String) { does("pick", how); if how == "end" || Int(how) != nil && owner === owner?.page { unbar() } }
  /// Writes `Go` or `Do` in the line, which comes back after the list.
  private func ask(_ what: String) {
    if !lists && !over { over = true; does("pick", "over \(line)") }
    enters("\(what) "); fresh = true; barred = true
  }

  var text: String { content as String }
  private var bar: Int { let at = content.range(of: "|").location; return at == NSNotFound ? content.length : at }
  /// The text after the bar.
  var line: String { bar < content.length ? content.substring(from: bar + 1).trimmingCharacters(in: .whitespaces) : "" }
  /// Sets the text after the bar to `line`, for the person.
  func enters(_ line: String, cursor: Bool = true) {
    let first = content.substring(to: bar).replacing(/\s+$/, with: "")
    put("\(first) | \(line)")
    if cursor { focus() }
    wrote(); fresh = false
  }
  /// Moves the cursor to the end of the text.
  func focus() { window?.makeFirstResponder(self); setSelectedRange(NSRange(location: content.length, length: 0)) }
  var isFocused: Bool { window?.firstResponder === self }

  override func changes(_ range: NSRange, _ length: Int) {
    // The program sends the new places of the commands after its answer. Until then they move with their words.
    let moves = { (one: NSRange) -> NSRange? in
      let (from, to) = moved((one.location, NSMaxRange(one)), at: range.location, was: range.length, now: length)
      return to - from == one.length ? NSRange(location: from, length: one.length) : nil
    }
    words = words.compactMap(moves); dim = dim.compactMap(moves)
    under = nil
  }
  override func didChangeText() {
    super.didChangeText(); fresh = true; wrote()
    guard let one = window_ else { return }
    // A typed `Look` searches as the shortcut does. In the tag of an agent, the words are a message, and over a selection they are a comment.
    if one.seeking == nil, one.asking == nil, !one.state.input, text.contains(/\|\s*Look\s/) { one.sought() }
    if one.seeking != nil { one.seeks() }
  }
  /// Reports the text.
  private func wrote() {
    guard let owner else { return }
    if line.wholeMatch(of: /(G|D|(Go|Do)\b.*)?/) == nil { over = false }
    shows()
    owner.page?.write("\(owner.id)/tag", text.replacingOccurrences(of: "\n", with: " ")); owner.page?.needsLayout = true
  }
  override func shouldChangeText(in range: NSRange, replacementString text: String?) -> Bool {
    window_?.types()
    // No key deletes the text that a list hides.
    if range.location < hides { if NSMaxRange(range) > hides { insertText("", replacementRange: NSRange(location: hides, length: NSMaxRange(range) - hides)) }; return false }
    // A tag is one line of text, which can have several rows.
    if let text, text.contains(where: \.isNewline) { insertText(text.split(whereSeparator: \.isNewline).joined(separator: " "), replacementRange: range); return false }
    return super.shouldChangeText(in: range, replacementString: text)
  }

  override func layoutManager(_ manager: NSLayoutManager, shouldUseTemporaryAttributes attributes: [NSAttributedString.Key: Any], forDrawingToScreen: Bool, atCharacterIndex at: Int, effectiveRange: NSRangePointer?) -> [NSAttributedString.Key: Any]? {
    let all = words + dim, one = all.first { NSLocationInRange(at, $0) }, end = one.map(NSMaxRange) ?? all.map(\.location).filter { $0 > at }.min() ?? .max
    if let effectiveRange { effectiveRange.pointee = NSRange(location: at, length: max(min(NSMaxRange(effectiveRange.pointee), end) - at, 1)) }
    guard let one else { return attributes }
    // `Put` says that a text is not saved, so it stands out in each window.
    let color = dim.contains(one) ? look.soft.withAlphaComponent(0.45) : owner?.active == true || hovers || has || (window_ != nil && content.substring(with: one) == "Put") ? look.link : look.soft
    return attributes.merging([.foregroundColor: color]) { $1 }
  }
  override func drawBackground(in rect: NSRect) {
    super.drawBackground(in: rect)
    // The tool with which the person draws.
    if let tool = window_?.ink.tool { fill(words.filter { content.substring(with: $0).lowercased() == tool.rawValue }, look.pen.withAlphaComponent(0.45), in: rect) }
    // The command under the mouse looks like a button.
    guard let under, let box = boxes(under).first else { return }
    let edge = NSBezierPath(roundedRect: box.insetBy(dx: -3.5, dy: 0.5), xRadius: look.round, yRadius: look.round)
    look.link.withAlphaComponent(down ? 0.34 : 0.14).setFill(); edge.fill(); look.link.setStroke(); edge.stroke()
  }

  /// Returns the command at `event`, if the mouse is on it.
  private func command(at event: NSEvent) -> NSRange? { let point = convert(event.locationInWindow, from: nil); return words.first { $0.location >= hides && boxes($0).contains { $0.insetBy(dx: -2, dy: -2).contains(point) } } }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas where area.owner === self && area.userInfo?["tag"] != nil { removeTrackingArea(area) }
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: ["tag": true]))
  }
  /// Whether the mouse is on the tag. Its commands then stand out, as those of the active window.
  private var hovers = false { didSet { if hovers != oldValue { needsDisplay = true } } }
  override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); hovers = true }
  private func point(_ range: NSRange?) { if under != range { under = range; needsDisplay = true } }
  override func mouseMoved(with event: NSEvent) { super.mouseMoved(with: event); point(owner?.page?.map == nil ? command(at: event) : nil); if under != nil { NSCursor.pointingHand.set() } }
  override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); point(nil); hovers = false }
  override func mouseDown(with event: NSEvent) {
    window_?.choose()
    guard let word = command(at: event), owner?.page?.hand.isFirst(event) == true, event.modifierFlags.intersection([.shift, .option]).isEmpty else { return super.mouseDown(with: event) }
    // A press runs the command when the button goes up on it. A drag from it selects text.
    let start = event.locationInWindow, name = content.substring(with: word)
    down = true; point(word); needsDisplay = true
    while let next = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      if next.type == .leftMouseDragged {
        if hypot(next.locationInWindow.x - start.x, next.locationInWindow.y - start.y) < 4 { continue }
        down = false; point(nil); window?.makeFirstResponder(self); window?.postEvent(next, atStart: true); super.mouseDown(with: event); return
      }
      owner?.page?.speed.hears(next); break
    }
    down = false; needsDisplay = true
    // The program can change the tag while the button is down.
    if words.contains(where: { content.substring(with: $0) == name }) { if let owner { owner.page?.hand.asks((owner.id, name)) }; press(name) }
  }

  override func becomeFirstResponder() -> Bool { let did = super.becomeFirstResponder(); if did { stays(); has = true; needsDisplay = true; window_?.inText = false; window_?.choose(); shows() }; return did }
  /// A press on `Talk` leaves the cursor where it is, because the words go there. A window asks for this before it gives a press to a view.
  override var acceptsFirstResponder: Bool {
    if let event = NSApp.currentEvent, event.type == .leftMouseDown, event.window === window, let word = command(at: event), content.substring(with: word) == "Talk" { return false }
    return super.acceptsFirstResponder
  }
  override func resignFirstResponder() -> Bool { let did = super.resignFirstResponder(); if did { left() }; return did }
  private func left() {
    has = false; needsDisplay = true; barred = false; if completing || completes { complete("end") }
    if lists || over { over = false; does("pick", "gone") }
    shows(); window_?.leftTag()
  }

  /// Copies the text that is selected in the window if none is selected here, because the cursor can be in the tag after a selection.
  override func copy(_ sender: Any?) {
    guard selectedRange().length == 0, let one = window_, let held = one.held else { return super.copy(sender) }
    let range = one.sheet.selectedRange(), text = one.rendered && range.length > 0 ? one.sheet.copied(range) : held.text
    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
  }
  override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool { item.action == #selector(copy(_:)) || super.validateUserInterfaceItem(item) }
  override func paste(_ sender: Any?) { if owner?.page?.pasted(window_) != true { pasteAsPlainText(sender) } }

  override func doCommand(by selector: Selector) {
    switch selector {
    case #selector(moveUp(_:)) where lists: picks("up")
    case #selector(moveDown(_:)) where lists: picks("down")
    case #selector(insertTab(_:)) where lists: picks("write")
    case #selector(cancelOperation(_:)) where lists: picks("end")
    case #selector(moveUp(_:)), #selector(moveDown(_:)): vertical(selector)
    case #selector(insertNewline(_:)), #selector(insertNewlineIgnoringFieldEditor(_:)), #selector(insertLineBreak(_:)):
      if let one = window_, one.seeking != nil, selectedRange().location > bar { one.seeks(NSApp.currentEvent?.modifierFlags.contains(.shift) == true ? "last" : "next") } else { let back = lists && owner === owner?.page; enter(); if back { unbar() } }
    case #selector(cancelOperation(_:)) where window_?.seeking != nil: window_?.unseek()
    case #selector(cancelOperation(_:)) where completes: complete("back")
    case #selector(cancelOperation(_:)) where barred: unbar()
    case #selector(cancelOperation(_:)): break
    case #selector(insertTab(_:)): if window_?.seeking == nil { complete("next") }
    case #selector(insertBacktab(_:)): if completes { complete("last") }
    case #selector(moveToBeginningOfLine(_:)), #selector(moveToBeginningOfParagraph(_:)), #selector(moveToLeftEndOfLine(_:)): begin()
    default: super.doCommand(by: selector)
    }
  }
  /// Moves the cursor by a row. From the first row of the line, Up brings back the line before, and from the last one, Down the line after.
  private func vertical(_ selector: Selector) {
    let up = selector == #selector(moveUp(_:)), start = start, at = max(selectedRange().location, start), free = window_.map { $0.seeking == nil && $0.asking == nil } ?? true
    guard free, start > 0, selectedRange().location >= start - 1 else { return super.doCommand(by: selector) }
    let rows = Set(boxes(up ? NSRange(location: start, length: at - start) : NSRange(location: at, length: content.length - at)).map { $0.minY.rounded() })
    if rows.count < 2 { return does("past", up ? "up" : "down") }
    super.doCommand(by: selector)
    if up && selectedRange().location < start { setSelectedRange(NSRange(location: start, length: 0)) }
  }
  /// Whether the cursor came to the line by the shortcut `Bar`, which then goes back.
  private var barred = false
  /// Moves the cursor to the line after the bar, and selects it, so that the next words replace it.
  private func toBar() {
    if bar == content.length { enters("") } else {
      let at = bar + 1, start = at < content.length && content.character(at: at) == 32 ? at + 1 : at
      window?.makeFirstResponder(self); setSelectedRange(NSRange(location: start, length: content.length - start))
    }
    barred = true
  }
  private func unbar() { barred = false; window?.makeFirstResponder((window_ ?? owner?.page?.current)?.view) }
  private var completing = false
  private var completes: Bool { owner?.status.completes == true }
  /// Asks the program to complete the word at the cursor: the `next` or the `last` match, `back` to the typed word, or `end`.
  private func complete(_ how: String) {
    completing = how == "next" || how == "last"
    // As with typing, the completion replaces selected text.
    if completing { if selectedRange().length > 0 { insertText("", replacementRange: selectedRange()) }; fresh = true }
    does("complete", json(["at": selectedRange().location, "how": how, "tag": text.replacingOccurrences(of: "\n", with: " "), "asking": window_?.asking != nil]))
  }
  /// Moves the cursor to the start of its row, but not to the left of the bar. The next press moves it to the bar, and the one after that to the start.
  private func begin() {
    let was = selectedRange().location, first = min(bar + 2, content.length)
    super.doCommand(by: #selector(moveToBeginningOfLine(_:)))
    let row = selectedRange().location
    if was > first && row < first { setSelectedRange(NSRange(location: first, length: 0)) } else if row == was { setSelectedRange(NSRange(location: was > first ? first : 0, length: 0)) }
  }
  /// Selects the side of the bar that contains the cursor. If that side is already selected, selects the whole tag.
  func selectSide() {
    let now = selectedRange(), bar = bar, length = content.length; var from = 0, to = length
    if NSMaxRange(now) <= bar { to = content.substring(to: bar).replacing(/\s+$/, with: "").utf16.count }
    else if now.location > bar { from = bar + 1; while from < length && content.character(at: from) == 32 { from += 1 } }
    setSelectedRange(now.location <= from && NSMaxRange(now) >= to ? NSRange(location: 0, length: length) : NSRange(location: from, length: to - from))
  }

  /// Reports Enter with everything that decides its meaning: the selection in the tag, whether the person typed there, and the selection in the window.
  func enter(comment: Bool = false) {
    // Enter during speech means: these words, and then Enter.
    if let one = window_, let talk = one.page?.talk, talk.hears(one) { return talk.stop { [weak self] in self?.enter(comment: comment) } }
    let at = isFocused ? selectedRange() : NSRange(location: content.length, length: 0)
    var what: [String: Any] = ["from": at.location, "to": NSMaxRange(at), "comment": comment, "fresh": fresh]
    if let asking = window_?.asking { what["asking"] = ["line": asking.line, "comment": asking.comment] }
    if let held = window_?.held { what["held"] = held.json }
    let line = line, own = isFocused && at.location >= start && start > 0 && (at.length == 0 || content.substring(with: at).trimmingCharacters(in: .whitespaces) == line), empties = fresh && !comment && window_?.asking == nil && own
    stays(); does("enter", json(what))
    // The program empties the bar when the line runs. The app does it at once, so that the next words do not join the line.
    if empties { let first = start; put(content.substring(to: first)); fresh = false; setSelectedRange(NSRange(location: first, length: 0)) }
  }
  /// Runs a command of the tag or of the text, or the line of a shortcut. The program answers with `does` if the command is one of `act`.
  func press(_ what: String) {
    guard let page = owner?.page else { return }
    if page.theirs.contains(what) { does("press", what); return }
    switch (what, window_) {
    case ("Back", nil) where owner === page: page.back()
    case ("Talk", _) where !(owner is ColumnView): page.speak(window_)
    case ("Load_speech", let one?): page.talk.load(one)
    case ("Enter", .some): enter()
    case ("Send", let one?): one.send("send")
    default: does("press", what)
    }
  }
  /// Does the commands that need the page: the selection, the cursor or the search. A shortcut, a typed line and a press all come here. `here` is true
  /// if the command is for the text of the tag. Returns nil if the program must do it: the page does not know it, it is for the last active window, or
  /// the person has an own version. `asked` is true if the program asks for it.
  func act(_ what: String, here: Bool = false, asked: Bool = false) -> Bool? {
    guard let page = owner?.page else { return false }
    if !asked && page.theirs.contains(what) { return nil }
    if what == "Back" { page.back(); return true }
    if what == "Bar" { if here && barred { unbar() } else { toBar() }; return true }
    if what == "Go" || what == "Do" { page.tag_.ask(what); return true }
    guard let one = window_ else { return nil }
    if let look = what.wholeMatch(of: /Look(?:\s+(.*))?/) { one.seek(look.1.map { String($0) }); return true }
    switch what {
    case "Next", "Previous": if one.seeking != nil && isFocused { one.seeks(what == "Next" ? "next" : "last") } else { does(what.lowercased(), "") }
    case "All": window?.makeFirstResponder(one.view); one.view.setSelectedRange(NSRange(location: 0, length: one.view.content.length))
    case "More", "Less": one.grow(what == "More")
    case "Run", "Now", "Comment":
      if page.talk.hears(one) { page.talk.stop { [weak self] in _ = self?.act(what, here: here, asked: true) }; return true }
      if what == "Run" && !here && one.state.console && !one.rendered && one.held == nil && one.asking == nil { one.enters(); return true }
      one.sent = one.text; does("key", "\(what) \(json(["here": here, "asking": one.asking != nil, "words": !line.isEmpty]))")
    default: return nil
    }
    return true
  }
  /// Runs the line of a shortcut. `here` is true if the cursor is in the tag. Returns false if the keys have their usual meaning.
  func key(_ what: String, here: Bool) -> Bool {
    guard owner?.page != nil else { return false }
    switch what {
    // If the cursor is in the tag, these shortcuts apply to the text of the tag, unless the tag waits for the words of a comment.
    case "All" where here && !(window_?.asking != nil && line.isEmpty): selectSide()
    case "Undo" where here: undoManager?.undo()
    case "Redo" where here: undoManager?.redo()
    default:
      if let did = act(what, here: here) { return did }
      press(what)
    }
    return true
  }
  /// Does what the program answers to Run, Now and Comment.
  func acts(_ how: String) {
    guard let one = window_ else { return }
    switch how {
    case "run": one.run()
    case "send", "now": one.send(how, before: one.sent)
    case "comment": enter(comment: true)
    // The app shows no card. The words in the tag are then an answer to the comment `c1` of `comment c1`.
    default: one.groups.open(String(how.dropFirst("comment ".count)))
    }
  }
  /// Writes a line of `ctl`, after the selection that it can apply to.
  func does(_ how: String, _ words: String) {
    guard let owner else { return }
    owner.page?.write("\(owner.id)/ctl", (window_.map { "held \(json($0.dot))\n" } ?? "") + "\(how) \(words.replacingOccurrences(of: "\n", with: " "))")
  }
}
