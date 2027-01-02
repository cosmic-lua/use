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
  private(set) var words: [NSRange] = []
  /// The commands that have nothing to do now, which are not in `words`, and those that stand out in each window.
  private var dim: [NSRange] = [], lit: [NSRange] = []
  /// The part that is not in sight while nobody uses the tag.
  private var rest: NSRange?
  func takes(words: [NSRange], dim: [NSRange], lit: [NSRange], rest: NSRange?) { (self.words, self.dim, self.lit, self.rest) = (words, dim, lit, rest); needsDisplay = true; shows() }
  /// Whether the person typed in the tag since the last line of it ran.
  var fresh = false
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
  /// The width of the tag with its words in one line, and room for the cursor.
  var wide: CGFloat { (NSAttributedString(string: gone.seen(content), attributes: attributes).size().width + 20).rounded(.up) }
  /// The height that other parts leave free for a tag that is `high`: that of the tag at rest. The further rows of a tag in use lie over what is below it.
  func rested(_ high: CGFloat) -> CGFloat { if used { return min(high, max(still, look.tall + 12)) }; still = high; return high }
  /// The height of the tag when it was last at rest.
  private var still: CGFloat = 0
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
  /// The letters that are not in sight, and the number of them at the start: while the line has a list, only the line is.
  private var gone = Hidden()
  var hides: Int { gone.sign ? 0 : gone.range.length }
  /// What the words after the bar are for: `look` for a search, `comment` or `words` for the text, `list` for the choice in a list, or nil for a line to
  /// run. The program says it.
  var mode: String?
  /// Whether the cursor is here.
  private var has = false
  /// The place of the first letter after the bar and its space, or 0 without a bar.
  private var start: Int { let past = bar + 1; return past > content.length ? 0 : past < content.length && content.character(at: past) == 32 ? past + 1 : past }
  /// Whether the line has a list of the program. The list itself can come a little later.
  private var lists: Bool { mode == "list" }
  func choose(_ all: [Message.Choice], _ at: Int) { choices = all; chosen = at; shows() }
  /// Shows the line alone and the list, while the cursor is in the tag, and hides the commands while nobody uses the tag.
  private func shows() {
    let now = has && lists ? Hidden(before: start) : has || opened ? Hidden() : Hidden(rest, of: content)
    if now != gone {
      gone = now; let all = NSRange(location: 0, length: content.length), manager = layoutManager!
      manager.invalidateGlyphs(forCharacterRange: all, changeInLength: 0, actualCharacterRange: nil); manager.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
      if hides > 0 { setSelectedRanges(selectedRanges, affinity: .downstream, stillSelecting: false) }
      under = nil; needsDisplay = true; owner?.page?.needsLayout = true
    }
    owner?.page?.list.show(self, hides > 0 ? choices : [], chosen)
  }
  @objc(layoutManager:shouldGenerateGlyphs:properties:characterIndexes:font:forGlyphRange:) func layoutManager(_ manager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>, properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>, font: NSFont, forGlyphRange range: NSRange) -> Int {
    gone.glyphs(manager, glyphs, properties, characterIndexes, font as CTFont, range)
  }
  /// The cursor stays in the letters in sight.
  override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
    let first = min(hides, content.length)
    super.setSelectedRanges(first == 0 ? ranges : ranges.map { let one = $0.rangeValue, from = max(one.location, first); return NSValue(range: NSRange(location: from, length: max(NSMaxRange(one), from) - from)) }, affinity: affinity, stillSelecting: stillSelecting)
  }

  // MARK: The commands at rest

  /// Whether the mouse has opened the commands, since when, whether it is on the tag now, and the timer until that counts.
  private(set) var opened = false
  private var since = 0.0, near = false, waits: Timer?
  /// The text as it is in sight.
  var seen: String { gone.seen(content) }
  /// Whether the cursor is here or the mouse has opened the commands.
  var used: Bool { has || opened }
  /// Opens the commands once the mouse has rested on the name or on `…`, and closes them a moment after it left. So a mouse on its way changes nothing.
  func nears(_ now: Bool) {
    let now = now && rest != nil; if now == near { return }; near = now; waits?.invalidate(); waits = nil; if now { owner?.page?.openTag = self }
    if now != opened { waits = .scheduledTimer(withTimeInterval: now ? 0.25 : 0.2, repeats: false) { [weak self] _ in
      guard let self else { return }
      self.opens(now); self.since = ProcessInfo.processInfo.systemUptime
      if now, let window = self.window { self.point(self.command(on: self.convert(window.mouseLocationOutsideOfEventStream, from: nil))) }
    } }
  }
  /// Shows the commands, or hides them.
  func opens(_ now: Bool) { waits?.invalidate(); waits = nil; near = now; since = 0; if now != opened { opened = now; if now { owner?.page?.openTag = self }; shows() } }
  /// Whether a point is on the name or on `…`.
  private func heads(_ point: NSPoint) -> Bool { boxes(gone.head).contains { $0.insetBy(dx: -8, dy: -6).contains(point) } }
  /// Puts the cursor at `at`. AppKit asks `acceptsFirstResponder` here too.
  private func goes(to at: Int) { sure = true; window?.makeFirstResponder(self); sure = false; setSelectedRange(NSRange(location: min(at, content.length), length: 0)) }
  private var sure = false

  /// Reports a key of the list, or the number of a line. The program answers.
  func picks(_ how: String) { does("pick", how) }
  /// The program says what the words are for. With `jump`, the cursor comes here, or goes back to the text.
  func means(_ how: String?, _ jump: Bool) {
    // The person has typed `Look`.
    if how == "look" && mode != "look" { window_?.sought() }
    mode = how; shows()
    if let one = window_, one.status.comment != (how == "comment") { one.status.comment = how == "comment"; one.needsLayout = true }
    if jump { if how != nil { focus() } else { unbar() } }
  }
  /// Writes `Go` or `Do` in the line, which comes back after the list.
  private func ask(_ what: String) { mode = "list"; enters("\(what) "); fresh = true; barred = true }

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
    words = words.compactMap(moves); dim = dim.compactMap(moves); lit = lit.compactMap(moves)
    rest = rest.map { let (from, to) = moved(($0.location, NSMaxRange($0)), at: range.location, was: range.length, now: length); return NSRange(location: from, length: to - from) }
    under = nil
  }
  override func didChangeText() {
    super.didChangeText(); fresh = true; wrote()
  }
  /// Reports the text.
  private func wrote() {
    guard let owner else { return }
    owner.page?.write("\(owner.id)/tag", text.replacingOccurrences(of: "\n", with: " ")); owner.page?.needsLayout = true
  }
  override func shouldChangeText(in range: NSRange, replacementString text: String?) -> Bool {
    // No key deletes the text that a list hides.
    if range.location < hides { if NSMaxRange(range) > hides { insertText("", replacementRange: NSRange(location: hides, length: NSMaxRange(range) - hides)) }; return false }
    // A tag is one line of text, which can have several rows.
    if let text, text.contains(where: \.isNewline) { insertText(text.split(whereSeparator: \.isNewline).joined(separator: " "), replacementRange: range); return false }
    return super.shouldChangeText(in: range, replacementString: text)
  }

  override func layoutManager(_ manager: NSLayoutManager, shouldUseTemporaryAttributes attributes: [NSAttributedString.Key: Any], forDrawingToScreen: Bool, atCharacterIndex at: Int, effectiveRange: NSRangePointer?) -> [NSAttributedString.Key: Any]? {
    let dots = gone.sign ? [gone.range] : [], all = dots + (words + dim).filter(gone.shows), one = all.first { NSLocationInRange(at, $0) }, end = one.map(NSMaxRange) ?? all.map(\.location).filter { $0 > at }.min() ?? .max
    if let effectiveRange { effectiveRange.pointee = NSRange(location: at, length: max(min(NSMaxRange(effectiveRange.pointee), end) - at, 1)) }
    guard let one else { return attributes }
    let color = dots.contains(one) ? lit.isEmpty ? look.soft : look.link : dim.contains(one) ? look.soft.withAlphaComponent(0.45) : owner?.active == true || hovers || has || lit.contains(one) ? look.link : look.soft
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
  private func command(at event: NSEvent) -> NSRange? { command(on: convert(event.locationInWindow, from: nil)) }
  private func command(on point: NSPoint) -> NSRange? { words.first { gone.shows($0) && boxes($0).contains { $0.insetBy(dx: -2, dy: -2).contains(point) } } }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas where area.owner === self && area.userInfo?["tag"] != nil { removeTrackingArea(area) }
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: ["tag": true]))
  }
  /// Whether the mouse is on the tag. Its commands then stand out, as those of the active window.
  private var hovers = false { didSet { if hovers != oldValue { needsDisplay = true } } }
  override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); hovers = true }
  private func point(_ range: NSRange?) { if under != range { under = range; needsDisplay = true } }
  override func mouseMoved(with event: NSEvent) { if owner?.page?.covers(event, but: self) == true { return }; super.mouseMoved(with: event); owner?.page?.leaves(for: self); nears(owner?.page?.map == nil && (!gone.sign || heads(convert(event.locationInWindow, from: nil)))); point(owner?.page?.map == nil ? command(at: event) : nil); if under != nil { NSCursor.pointingHand.set() } }
  override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); point(nil); hovers = false; nears(false) }
  /// Returns the command that a press runs.
  private func pressed(by event: NSEvent) -> NSRange? { event.modifierFlags.intersection([.shift, .option]).isEmpty ? command(at: event) : nil }
  override func mouseDown(with event: NSEvent) {
    window_?.choose()
    // A press on a tag at rest is for the line. The commands that come then were not there for it.
    let flags = event.modifierFlags.intersection([.shift, .option, .command, .control]), place = convert(event.locationInWindow, from: nil)
    if gone.sign {
      let words = !heads(place); if !flags.isDisjoint(with: [.command, .control]) || flags.contains(.option) && !words { return opens(true) }
      if flags != .option || line.isEmpty { return goes(to: words ? max(characterIndexForInsertion(at: place), start) : content.length) }
    }
    if opened, ProcessInfo.processInfo.systemUptime - since < 0.25 { return goes(to: content.length) }
    // Option and a click after the bar executes the whole line, or the part of it that is selected.
    if flags == .option, start > 0, !line.isEmpty, characterIndexForInsertion(at: place) >= start {
      guard owner?.page?.hand.isFirst(event) == true else { return }
      if !isFocused || selectedRange().length == 0 { goes(to: content.length) }
      enter(runs: true); return
    }
    guard let word = pressed(by: event) else { _ = drags(event, owner?.page); return }
    // The second press of a double click runs nothing.
    guard owner?.page?.hand.isFirst(event) == true else { return }
    // A press runs the command when the button goes up on it. A drag from it selects text.
    let start = event.locationInWindow, name = content.substring(with: word)
    down = true; point(word); needsDisplay = true
    while let next = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      if next.type == .leftMouseDragged {
        if hypot(next.locationInWindow.x - start.x, next.locationInWindow.y - start.y) < 4 { continue }
        down = false; point(nil); window?.makeFirstResponder(self); window?.postEvent(next, atStart: true); _ = drags(event, owner?.page); return
      }
      owner?.page?.speed.hears(next); break
    }
    down = false; needsDisplay = true
    // From another window, the cursor goes to the text of this one.
    if let one = window_, (window?.firstResponder as? NSView)?.isDescendant(of: one) != true { window?.makeFirstResponder(one.view) }
    // The program can change the tag while the button is down.
    if words.contains(where: { content.substring(with: $0) == name }) { if let owner { owner.page?.hand.asks((owner.id, name)) }; press(name) }
  }

  override func becomeFirstResponder() -> Bool { let did = super.becomeFirstResponder(); if did { has = true; needsDisplay = true; window_?.choose(); shows() }; return did }
  /// A press on a command leaves the cursor where it is, so that the person goes on in the text. A window asks for this before it gives a press to a view.
  /// The same is true for a press on a tag at rest, whose place must be known before all of the tag shows.
  override var acceptsFirstResponder: Bool {
    if !sure, let event = NSApp.currentEvent, event.type == .leftMouseDown, event.window === window, gone.sign || pressed(by: event) != nil { return false }
    return super.acceptsFirstResponder
  }
  override func resignFirstResponder() -> Bool { let did = super.resignFirstResponder(); if did { left() }; return did }
  private func left() {
    has = false; needsDisplay = true; barred = false
    if let owner { owner.page?.write("\(owner.id)/ctl", "leaves") }
    shows(); window_?.leftTag()
  }

  /// Copies the text that is selected in the window if none is selected here, because the cursor can be in the tag after a selection.
  override func copy(_ sender: Any?) {
    guard selectedRange().length == 0, let one = window_, let held = one.held else { return super.copy(sender) }
    let range = one.sheet.selectedRange(), text = one.rendered && range.length > 0 ? one.sheet.copied(range) : held.text
    copies { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }
  }
  override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool { item.action == #selector(copy(_:)) || super.validateUserInterfaceItem(item) }
  override func paste(_ sender: Any?) { if owner?.page?.pasted(window_) != true { pasteAsPlainText(sender) } }

  override func doCommand(by selector: Selector) {
    switch selector {
    case #selector(moveUp(_:)) where lists: picks("up")
    case #selector(moveDown(_:)) where lists: picks("down")
    case #selector(insertTab(_:)) where lists: picks("write")
    case #selector(moveUp(_:)), #selector(moveDown(_:)): vertical(selector)
    case #selector(insertNewline(_:)), #selector(insertNewlineIgnoringFieldEditor(_:)), #selector(insertLineBreak(_:)):
      let flags = NSApp.currentEvent?.modifierFlags ?? []; enter(back: flags.contains(.shift), runs: flags.contains(.option))
    case #selector(cancelOperation(_:)) where mode == "look" || lists: does("escape", "")
    case #selector(cancelOperation(_:)) where completes: complete("back")
    case #selector(cancelOperation(_:)) where barred: unbar()
    case #selector(cancelOperation(_:)): break
    case #selector(insertTab(_:)): if mode != "look" { complete("next") }
    case #selector(insertBacktab(_:)): if completes { complete("last") }
    case #selector(moveToBeginningOfLine(_:)), #selector(moveToBeginningOfParagraph(_:)), #selector(moveToLeftEndOfLine(_:)): begin()
    default: super.doCommand(by: selector)
    }
  }
  /// Moves the cursor by a row. From the first row of the line, Up brings back the line before, and from the last one, Down the line after.
  private func vertical(_ selector: Selector) {
    let up = selector == #selector(moveUp(_:)), start = start, at = max(selectedRange().location, start), free = mode == nil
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
  private var completes: Bool { owner?.status.completes == true }
  /// Asks the program to complete the word at the cursor: the `next` or the `last` match, `back` to the typed word, or `end`.
  private func complete(_ how: String) {
    let completing = how == "next" || how == "last"
    // As with typing, the completion replaces selected text.
    if completing { if selectedRange().length > 0 { insertText("", replacementRange: selectedRange()) }; fresh = true }
    does("complete", json(["at": selectedRange().location, "how": how, "tag": text.replacingOccurrences(of: "\n", with: " ")]))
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

  /// Reports Enter, or the command `key`, with everything that decides its meaning: the selection in the tag, and whether the person typed there.
  /// `back` is true for Shift, and `runs` for Option, which executes the line here and does not send it to the program of the window.
  func enter(_ key: String? = nil, here: Bool = true, back: Bool = false, runs: Bool = false) {
    let at = isFocused ? selectedRange() : NSRange(location: content.length, length: 0)
    let what: [String: Any] = ["tag": content as String, "from": at.location, "to": NSMaxRange(at), "here": here, "fresh": fresh, "back": back, "runs": runs]
    let line = line, own = isFocused && at.location >= start && start > 0 && (at.length == 0 || content.substring(with: at).trimmingCharacters(in: .whitespaces) == line), empties = fresh && key == nil && mode == nil && own
    does(key.map { "do \($0)" } ?? "enter", json(what))
    // The program empties the bar when the line runs. The app does it at once, so that the next words do not join the line.
    if empties { let first = start; put(content.substring(to: first)); fresh = false; setSelectedRange(NSRange(location: first, length: 0)) }
  }
  /// Runs a command of the tag or of the text, or the line of a shortcut. The program answers with `does` if the command is one of `act`.
  func press(_ what: String) {
    guard let page = owner?.page else { return }
    if page.theirs.contains(what) { does("press", what); return }
    switch (what, window_) {
    case ("Back", nil) where owner === page: page.back()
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
    case "Next", "Previous": does(what.lowercased(), "")
    case "All": window?.makeFirstResponder(one.view); one.view.setSelectedRange(NSRange(location: 0, length: one.view.content.length))
    case "More", "Less": one.grow(what == "More")
    case "Run", "Now", "Comment": one.enters(what, here: here)
    default: return nil
    }
    return true
  }
  /// Runs the line of a shortcut. `here` is true if the cursor is in the tag. Returns false if the keys have their usual meaning.
  func key(_ what: String, here: Bool) -> Bool {
    guard owner?.page != nil else { return false }
    switch what {
    // If the cursor is in the tag, these shortcuts apply to the text of the tag, unless the tag waits for the words of a comment.
    case "All" where here && !(window_?.asking == true && line.isEmpty): selectSide()
    case "Undo" where here: undoManager?.undo()
    case "Redo" where here: undoManager?.redo()
    default:
      if let did = act(what, here: here) { return did }
      press(what)
    }
    return true
  }
  /// Writes a line of `ctl`, after the selection that it can apply to.
  func does(_ how: String, _ words: String) {
    guard let owner else { return }
    owner.page?.write("\(owner.id)/ctl", (window_.map { "held \(json($0.dot))\n" } ?? "") + "\(how) \(words.replacingOccurrences(of: "\n", with: " "))")
  }
}
