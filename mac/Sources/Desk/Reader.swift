import AppKit
import Host

/// What Body, the source, and Sheet, the rendered text, have in common: the marks, and the presses that the program answers with a selection.
class Reader: Text {
  weak var owner: WindowView?
  /// The marks of programs, the matches of a search, and a change by someone else, which lights up for a moment.
  var marks: [NSRange] = [] { didSet { needsDisplay = true } }
  var finds: [NSRange] = [] { didSet { needsDisplay = true } }
  var lighted: NSRange? { didSet { needsDisplay = true } }
  /// The position of a deletion.
  var gone: Int? { didSet { needsDisplay = true } }
  /// A press that the program answers with a selection: the position under the mouse, and the command that it repeats for another position.
  private var press: (at: Int, command: (Int) -> String)?

  override init(look: Look) { super.init(look: look); allowsUndo = false; dressed() }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }
  override func dressed() { super.dressed(); textContainerInset = NSSize(width: look.pad, height: 14) }

  /// Returns the position in the source for a position in this text.
  func source(_ at: Int) -> Int { at }
  /// The scrollbar shows this height, so it is exactly that of the text with the space around it. AppKit also asks in the middle of a layout, when nobody
  /// knows it: a wrong height there can show or hide the scrollbar, which changes the width of the text and starts the layout again, without an end.
  override var full: CGFloat? { layoutManager!.firstUnlaidCharacterIndex() < content.length ? nil : (laid + 2 * textContainerInset.height).rounded(.up) }

  var signs: [Sign] = [] { didSet { if signs != oldValue { needsLayout = true } } }
  private(set) var buttons: [Press] = []
  /// Whether the mouse is over the window. Only then the signs of the open sections are visible.
  var over = false { didSet { if over != oldValue { needsLayout = true } } }
  override func layout() { super.layout(); if !signs.isEmpty || !buttons.isEmpty { point() } }
  /// The size of the letters of a sign at a line.
  func size(at: Int) -> CGFloat { look.mono.pointSize * 1.2 }
  /// Puts the signs of the headings in sight at their places.
  private func point() {
    let seen = shown(visibleRect), manager = layoutManager!, origin = textContainerOrigin; var used = 0
    for sign in signs where (over || sign.closed) && NSLocationInRange(sign.after, seen) {
      guard let box = boxes(NSRange(location: sign.after, length: 1)).last else { continue }
      if used == buttons.count { let new = Press(); buttons.append(new); addSubview(new) }
      let one = buttons[used], glyph = manager.glyphIndexForCharacter(at: sign.after), high = size(at: sign.after); used += 1
      one.set("\u{a0}\(sign.closed ? "▸ …" : "▾")", look.face(high * 0.85, bold: false, mono: true), look.soft)
      one.name = sign.closed ? "Open the section" : "Close the section"
      one.does = { [weak self] event in if let owner = self?.owner { owner.page?.write("\(owner.id)/ctl", "fold \(sign.at)\(event?.modifierFlags.contains(.option) == true ? " all" : "")") } }
      let line = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY + origin.y, base = line + manager.location(forGlyphAt: glyph).y
      one.base = base - box.minY; one.frame = NSRect(x: box.maxX, y: box.minY, width: one.wide + 6, height: box.height)
    }
    buttons[used...].forEach { $0.removeFromSuperview() }; buttons.removeSubrange(used...)
  }
  /// Returns the place after the line of the letter `at`, which can be the line break or the end of the text, for the comments on it.
  func end(after at: Int) -> CGPoint {
    let length = content.length; if at >= length, length == 0 || content.character(at: length - 1) == 10 { return CGPoint(x: look.pad, y: textContainerOrigin.y + textHeight - lineHeight / 2) }
    let manager = layoutManager!, last = min(at, length - 1), box = manager.lineFragmentUsedRect(forGlyphAt: manager.glyphIndexForCharacter(at: last), effectiveRange: nil)
    // The line break has no width.
    let letter = content.character(at: last) != 10 ? last : last > 0 && line(last).location < last ? last - 1 : nil
    guard let words = letter.flatMap({ boxes(NSRange(location: $0, length: 1)).last }) else { return CGPoint(x: look.pad, y: textContainerOrigin.y + box.midY) }
    // The sign of a heading that folds its section stands there too.
    return CGPoint(x: words.maxX + (signs.contains { $0.after == last - 1 || $0.after == last } ? 22 : 0), y: words.midY)
  }
  /// Follows what lies at a position, such as a link. Returns false if there is nothing to follow.
  func follows(_ at: Int, _ event: NSEvent) -> Bool { false }

  override func changes(_ range: NSRange, _ length: Int) {
    super.changes(range, length)
    let move = { (one: NSRange) in let (from, to) = moved((one.location, NSMaxRange(one)), at: range.location, was: range.length, now: length); return NSRange(location: from, length: to - from) }
    marks = marks.map(move); finds = finds.map(move); lighted = lighted.map(move); gone = nil
  }
  override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
    super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
    owner?.selected(self, selectedRange())
  }
  override func drawBackground(in rect: NSRect) {
    super.drawBackground(in: rect)
    fill(marks, look.marked, in: rect); fill(finds, look.marked, in: rect)
    if let lighted { fill([lighted], look.new, in: rect) }
    if let gone, content.length > 0, let box = boxes(NSRange(location: min(gone, content.length - 1), length: 1)).first {
      (look.text.blended(withFraction: 0.7, of: look.paper) ?? look.soft).setFill()
      let line = gone == 0 || content.character(at: gone - 1) == 10
      (line ? NSRect(x: look.pad, y: box.minY - 1, width: bounds.width - 2 * look.pad, height: 2) : NSRect(x: box.minX - 1, y: box.minY, width: 2, height: box.height)).fill()
    }
  }

  override func becomeFirstResponder() -> Bool { let did = super.becomeFirstResponder(); if did { owner?.choose() }; return did }

  // The program decides what a word, a sentence or a paragraph is (lib/units.tl). So the second and later clicks at one position ask it for a selection,
  // and a drag extends that by whole units. Keys stand for the other buttons of a mouse in Acme: Option runs the word, and Cmd, or Option and Shift,
  // follows it. While the button is down, Option cuts and Cmd pastes (see Chord).
  override func mouseDown(with event: NSEvent) {
    guard let owner else { return }
    window?.makeFirstResponder(self); owner.choose()
    let flags = event.modifierFlags, option = flags.contains(.option), command = option ? flags.contains(.shift) : flags.contains(.command), here = letter(at: convert(event.locationInWindow, from: nil)), at = source(here)
    let times = event.clickCount, was = owner.held
    if command { if owner.page?.hand.isFirst(event) == true {
      // As in a browser, the click ends when the button goes up.
      while let next = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) { if next.type == .leftMouseUp { owner.page?.speed.hears(next); break } }
      if !follows(here, event) { owner.look(at, event) }
    }; return }
    if option { runs(event, here, at); return }
    // A Shift-click after a whole unit extends the selection to the end of another unit of that kind.
    let reach = flags.contains(.shift) && was != nil && was?.range == owner.whole
    if times < 2 && !reach {
      owner.whole = nil
      // This returns when the button is up, or when a key of the chord has ended the drag.
      if drags(event, owner.page) { return }
      if selectedRange().length == 0 && !flags.contains(.shift) { _ = follows(here, event) }
      return
    }
    let command_of = { (to: Int) in reach ? "reach \(to)" : to == at ? "select \(at) \(times)" : "select \(at) \(times) \(to)" }
    press = (at, command_of); owner.pressed(command_of(at))
    chord = Chord(self, owner.page, loops: false)
  }
  /// Runs the word under the mouse, or the selection if the mouse is on it. After a drag, runs the words that it selected.
  private func runs(_ event: NSEvent, _ here: Int, _ at: Int) {
    guard let owner, owner.page?.hand.isFirst(event) == true else { return }
    let start = event.locationInWindow, held = owner.held; var drags = false
    while let next = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) {
      if next.type == .leftMouseUp { owner.page?.speed.hears(next); break }
      drags = drags || hypot(next.locationInWindow.x - start.x, next.locationInWindow.y - start.y) >= 4
      if !drags { continue }
      autoscroll(with: next); let to = letter(at: convert(next.locationInWindow, from: nil))
      setSelectedRange(NSRange(location: min(here, to), length: abs(to - here)))
    }
    if drags ? selectedRange().length > 0 : held.map { $0.range.contains(at) } == true { owner.enters("Run", runs: true) } else if !drags { owner.execute(at) }
  }
  override func does(_ key: NSEvent.ModifierFlags) { press = nil; super.does(key) }
  override func mouseDragged(with event: NSEvent) {
    guard let press else { return super.mouseDragged(with: event) }
    autoscroll(with: event)
    let to = source(letter(at: convert(event.locationInWindow, from: nil)))
    if to != press.at { self.press?.at = to; owner?.pressed(press.command(to)) }
  }
  override func mouseUp(with event: NSEvent) { if press == nil { super.mouseUp(with: event) }; press = nil; chord = nil }

  // The pointer keeps its look over a text on which the person draws.
  override func mouseMoved(with event: NSEvent) { if let page = owner?.page { if page.covers(event) { return }; page.leaves(for: nil) }; if owner?.ink.tool == nil, !covered(event) { super.mouseMoved(with: event) } }
  override func cursorUpdate(with event: NSEvent) { if owner?.ink.tool == nil, !covered(event) { super.cursorUpdate(with: event) } }
  /// Whether the mouse is on something that lies over the text, such as a comment.
  private func covered(_ event: NSEvent) -> Bool { let at = convert(event.locationInWindow, from: nil); return subviews.contains { $0 is Press && !$0.isHidden && $0.frame.contains(at) } }

  /// The text of the clipboard, in which each line ends with one letter.
  var pasted: String? { NSPasteboard.general.string(forType: .string)?.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n") }
  override func paste(_ sender: Any?) {
    if owner?.page?.pasted(owner) == true { return }
    // AppKit makes the words of rich text.
    if let pasted { insertText(pasted, replacementRange: selectedRange()); scrollRangeToVisible(selectedRange()) } else { pasteAsPlainText(sender) }
  }
  override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool { item.action == #selector(paste(_:)) || super.validateUserInterfaceItem(item) }

  /// Scrolls to a part of the text, unless it is in sight.
  func sight(_ range: NSRange) {
    layoutManager!.ensureLayout(forCharacterRange: NSRange(location: 0, length: NSMaxRange(range)))
    let at = NSRange(location: min(range.location, max(content.length - 1, 0)), length: min(max(range.length, 1), content.length))
    guard let owner, let first = boxes(at).first else { return }
    let seen = owner.seen
    if first.minY < seen.minY || first.maxY > seen.maxY { owner.top += Double(first.minY - seen.minY) - Double(max(min(60, (seen.height - first.height) / 2), 0)) }
  }
}

/// Words that do something when the person presses them.
class Press: NSView {
  private(set) var words = NSAttributedString()
  private var color = NSColor.clear
  /// The color of the words under the mouse. Their own color is then behind them.
  var turned: NSColor?, round: CGFloat = 0
  /// The baseline of the words. Without it, they stand in the middle.
  var base: CGFloat? { didSet { if base != oldValue { needsDisplay = true } } }
  var side: CGFloat = 0
  var name = "" { didSet { setAccessibilityLabel(name) } }
  var does: (NSEvent?) -> Void = { _ in }
  private(set) var over = false { didSet { if over != oldValue { needsDisplay = true } } }
  init() {
    super.init(frame: .zero); setAccessibilityElement(true); setAccessibilityRole(.button)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
  }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  var said: String { words.string }
  var wide: CGFloat { words.size().width.rounded(.up) + 2 * side }
  func set(_ text: String, _ font: NSFont, _ color: NSColor) {
    let new = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color]); if new.isEqual(to: words) { return }
    words = new; self.color = color; needsDisplay = true
  }
  override func draw(_ dirty: NSRect) {
    var words = words
    if over, let turned { color.setFill(); NSBezierPath(roundedRect: bounds, xRadius: round, yRadius: round).fill(); let its = NSMutableAttributedString(attributedString: words); its.addAttribute(.foregroundColor, value: turned, range: NSRange(location: 0, length: its.length)); words = its }
    let size = words.size(); guard size.height > 0, let font = words.attribute(.font, at: 0, effectiveRange: nil) as? NSFont else { return }
    words.draw(with: NSRect(x: side, y: base ?? ((bounds.height - font.ascender + font.descender) / 2 + font.ascender).rounded(), width: 0, height: 0), options: [])
  }
  override func mouseEntered(with event: NSEvent) { over = true }
  override func mouseExited(with event: NSEvent) { over = false }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { does(event) } }
  override func accessibilityPerformPress() -> Bool { does(nil); return true }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}
