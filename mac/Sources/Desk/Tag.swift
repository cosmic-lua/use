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
  private var under: NSRange?, down = false
  // Each tag takes back its own changes. After a change by the program, the places of the earlier ones are not right any more.
  private let undoes = UndoManager()
  override var undoManager: UndoManager? { undoes }
  override func replace(_ range: NSRange, with text: String) { super.replace(range, with: text); undoes.removeAllActions() }
  override var lineHeight: CGFloat { look.tall }
  var window_: WindowView? { owner as? WindowView }

  init(look: Look, owner: Owner) { self.owner = owner; super.init(look: look); allowsUndo = true; dressed() }
  override init(look: Look) { fatalError("use init(look:owner:)") }
  required init?(coder: NSCoder) { fatalError("use init(look:owner:)") }
  override var attributes: [NSAttributedString.Key: Any] { [.font: look.mono, .foregroundColor: look.ink] }
  override func dressed() { super.dressed(); textContainerInset = NSSize(width: 8, height: 6) }
  /// The height of the tag in `width` points.
  func height(in width: CGFloat) -> CGFloat {
    if frame.width != width { setFrameSize(NSSize(width: width, height: frame.height)) }
    return textHeight + 12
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
  override func didChangeText() { super.didChangeText(); fresh = true; wrote(); if window_?.seeking != nil { window_?.seeks() } }
  /// Reports the text.
  private func wrote() {
    guard let owner else { return }
    owner.page?.write("\(owner.id)/tag", text.replacingOccurrences(of: "\n", with: " ")); owner.page?.needsLayout = true
  }
  override func shouldChangeText(in range: NSRange, replacementString text: String?) -> Bool {
    window_?.types()
    // A tag is one line of text, which can have several rows.
    if let text, text.contains(where: \.isNewline) { insertText(text.split(whereSeparator: \.isNewline).joined(separator: " "), replacementRange: range); return false }
    return super.shouldChangeText(in: range, replacementString: text)
  }

  override func layoutManager(_ manager: NSLayoutManager, shouldUseTemporaryAttributes attributes: [NSAttributedString.Key: Any], forDrawingToScreen: Bool, atCharacterIndex at: Int, effectiveRange: NSRangePointer?) -> [NSAttributedString.Key: Any]? {
    let all = words + dim, one = all.first { NSLocationInRange(at, $0) }, end = one.map(NSMaxRange) ?? all.map(\.location).filter { $0 > at }.min() ?? .max
    if let effectiveRange { effectiveRange.pointee = NSRange(location: at, length: max(min(NSMaxRange(effectiveRange.pointee), end) - at, 1)) }
    guard let one else { return attributes }
    // `Put` says that a text is not saved, so it stands out in each window.
    let color = dim.contains(one) ? look.soft.withAlphaComponent(0.45) : owner?.active == true || (window_ != nil && content.substring(with: one) == "Put") ? look.link : look.soft
    return attributes.merging([.foregroundColor: color]) { $1 }
  }
  override func drawBackground(in rect: NSRect) {
    super.drawBackground(in: rect)
    // The command under the mouse looks like a button.
    guard let under, let box = boxes(under).first else { return }
    let edge = NSBezierPath(roundedRect: box.insetBy(dx: -3.5, dy: 0.5), xRadius: look.round, yRadius: look.round)
    look.link.withAlphaComponent(down ? 0.34 : 0.14).setFill(); edge.fill(); look.link.setStroke(); edge.stroke()
  }

  /// Returns the command at `event`, if the mouse is on it.
  private func command(at event: NSEvent) -> NSRange? { let point = convert(event.locationInWindow, from: nil); return words.first { boxes($0).contains { $0.insetBy(dx: -2, dy: -2).contains(point) } } }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas where area.owner === self && area.userInfo?["tag"] != nil { removeTrackingArea(area) }
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: ["tag": true]))
  }
  private func point(_ range: NSRange?) { if under != range { under = range; needsDisplay = true } }
  override func mouseMoved(with event: NSEvent) { super.mouseMoved(with: event); point(owner?.page?.map == nil ? command(at: event) : nil); if under != nil { NSCursor.pointingHand.set() } }
  override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); point(nil) }
  override func mouseDown(with event: NSEvent) {
    window_?.choose()
    guard let word = command(at: event), owner?.page?.hand.isFirst(event) == true, event.modifierFlags.intersection([.shift, .option]).isEmpty else { return super.mouseDown(with: event) }
    // A press runs the command when the button goes up on it. A drag from it selects text.
    let start = event.locationInWindow, name = content.substring(with: word)
    down = true; point(word); needsDisplay = true
    while let next = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      if next.type == .leftMouseDragged {
        if hypot(next.locationInWindow.x - start.x, next.locationInWindow.y - start.y) < 4 { continue }
        down = false; point(nil); window?.postEvent(next, atStart: true); super.mouseDown(with: event); return
      }
      break
    }
    down = false; needsDisplay = true
    // The program can change the tag while the button is down.
    if words.contains(where: { content.substring(with: $0) == name }) { if let owner { owner.page?.hand.asks((owner.id, name)) }; press(name) }
  }

  override func becomeFirstResponder() -> Bool { let did = super.becomeFirstResponder(); if did { window_?.choose() }; return did }
  override func resignFirstResponder() -> Bool { let did = super.resignFirstResponder(); if did { barred = false; if completing || completes { complete("end") }; window_?.leftTag() }; return did }

  /// Copies the text that is selected in the window if none is selected here, because the cursor can be in the tag after a selection.
  override func copy(_ sender: Any?) {
    guard selectedRange().length == 0, let text = window_?.held?.text else { return super.copy(sender) }
    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
  }
  override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool { item.action == #selector(copy(_:)) || super.validateUserInterfaceItem(item) }
  override func paste(_ sender: Any?) { if owner?.page?.pasted(window_) != true { pasteAsPlainText(sender) } }

  override func doCommand(by selector: Selector) {
    switch selector {
    case #selector(insertNewline(_:)), #selector(insertNewlineIgnoringFieldEditor(_:)), #selector(insertLineBreak(_:)):
      if let one = window_, one.seeking != nil { one.seeks(NSApp.currentEvent?.modifierFlags.contains(.shift) == true ? "last" : "next") } else { enter() }
    case #selector(cancelOperation(_:)) where completes: complete("back")
    case #selector(cancelOperation(_:)) where barred: unbar()
    case #selector(cancelOperation(_:)): if let one = window_, one.seeking != nil { one.unseek() }
    case #selector(insertTab(_:)): if window_?.seeking == nil { complete("next") }
    case #selector(insertBacktab(_:)): if completes { complete("last") }
    case #selector(moveToBeginningOfLine(_:)), #selector(moveToBeginningOfParagraph(_:)), #selector(moveToLeftEndOfLine(_:)): begin()
    default: super.doCommand(by: selector)
    }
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
  func enter(note: Bool = false) {
    // Enter during speech means: these words, and then Enter.
    if let one = window_, let talk = one.page?.talk, talk.hears(one) { return talk.stop { [weak self] in self?.enter(note: note) } }
    let at = isFocused ? selectedRange() : NSRange(location: content.length, length: 0)
    var what: [String: Any] = ["from": at.location, "to": NSMaxRange(at), "note": note, "fresh": fresh]
    if let asking = window_?.asking { what["asking"] = ["line": asking.line, "note": asking.note] }
    if let held = window_?.held { what["held"] = held.json }
    does("enter", json(what))
  }
  /// Runs a command of the tag or of the text.
  func press(_ what: String) {
    guard let page = owner?.page else { return }
    switch (what, window_) {
    case ("Back", nil) where owner === page: page.back()
    case ("Talk", _) where !(owner is ColumnView): page.speak(window_)
    case ("Load_speech", let one?): page.talk.load(one)
    case ("Enter", .some): enter()
    case ("Note", .some): enter(note: true)
    case ("Send", let one?), ("Now", let one?): one.send(what.lowercased())
    default: does("press", what)
    }
  }
  /// Runs a shortcut. `here` is true if the cursor is in the tag. Returns false if the keys have their usual meaning.
  func key(_ what: String, here: Bool) -> Bool {
    guard let page = owner?.page else { return false }
    let one = window_
    if let number = what.wholeMatch(of: /Column ([1-9]\d*)/) { page.go(column: Int(number.1)!); return true }
    switch what {
    case "Back": page.back()
    case "Left", "Right": page.turn(by: what == "Left" ? -1 : 1)
    // If the cursor is in the tag, these shortcuts apply to the text of the tag, unless the tag waits for the words of a note.
    case "All" where here && !(one?.asking != nil && line.isEmpty): selectSide()
    case "Undo" where here: undoManager?.undo()
    case "Redo" where here: undoManager?.redo()
    case "Look" where here && one?.seeking != nil: one?.seeks("next")
    case "Bar": if here && barred { unbar() } else { toBar() }
    case "All", "Find", "More", "Less", "Run", "Now", "Shell":
      guard let one else { return false }
      switch what {
      case "All": window?.makeFirstResponder(one.view); one.view.setSelectedRange(NSRange(location: 0, length: one.view.content.length))
      case "Find": one.seek()
      case "More", "Less": one.grow(what == "More")
      default:
        if page.talk.hears(one) { page.talk.stop { [weak self] in _ = self?.key(what, here: here) }; return true }
        if what == "Run" && !here && one.state.console && !one.rendered && one.held == nil && one.asking == nil { one.enters(); return true }
        one.sent = one.text; does("key", "\(what) \(json(["here": here, "asking": one.asking != nil, "words": !line.isEmpty]))")
      }
    default: press(what)
    }
    return true
  }
  /// Does what the program answers to the shortcuts Run, Now and Shell.
  func act(_ how: String) {
    guard let one = window_ else { return }
    switch how {
    case "run": one.run()
    case "quote": one.quote()
    case "send", "now": one.send(how, before: one.sent)
    case _ where how.hasPrefix("note "): enter(note: true); one.page?.write("\(one.id)/ctl", "\(how.dropFirst(5)) notes")
    default: if how == "now back" { one.send("now", before: one.sent) }; one.noted(); one.page?.back()
    }
  }
  /// Writes a line of `ctl`, after the selection that it can apply to.
  func does(_ how: String, _ words: String) {
    guard let owner else { return }
    owner.page?.write("\(owner.id)/ctl", (window_.map { "held \(json($0.dot))\n" } ?? "") + "\(how) \(words.replacingOccurrences(of: "\n", with: " "))")
  }
}
