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
  /// Follows what lies at a position, such as a link. Returns false if there is nothing to follow.
  func follows(_ at: Int, _ event: NSEvent) -> Bool { false }

  override func changes(_ range: NSRange, _ length: Int) {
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
      look.gone.setFill()
      let line = gone == 0 || content.character(at: gone - 1) == 10
      (line ? NSRect(x: look.pad, y: box.minY - 1, width: bounds.width - 2 * look.pad, height: 2) : NSRect(x: box.minX - 1, y: box.minY, width: 2, height: box.height)).fill()
    }
  }

  override func becomeFirstResponder() -> Bool { let did = super.becomeFirstResponder(); if did { owner?.inText = true; owner?.choose() }; return did }

  // The program decides what a word, a sentence or a paragraph is (lib/units.tl). So the second and later clicks at one position ask it for a selection,
  // and a drag extends that by whole units. With Option the first click selects what three clicks select, and with Cmd too, what four clicks select.
  override func mouseDown(with event: NSEvent) {
    guard let owner else { return }
    window?.makeFirstResponder(self); owner.choose()
    let flags = event.modifierFlags, option = flags.contains(.option), command = flags.contains(.command), here = letter(at: convert(event.locationInWindow, from: nil)), at = source(here)
    let times = event.clickCount + (option ? command ? 3 : 2 : 0), was = owner.held
    if command && !option { if owner.page?.hand.isFirst(event) == true {
      // As in a browser, the click ends when the button goes up.
      while let next = window?.nextEvent(matching: [.leftMouseUp, .leftMouseDragged]) { if next.type == .leftMouseUp { owner.page?.speed.hears(next); break } }
      if !follows(here, event) { owner.look(at, event) }
    }; return }
    // A Shift-click after a whole unit extends the selection to the end of another unit of that kind.
    let reach = flags.contains(.shift) && was != nil && was?.range == owner.whole
    if times < 2 && !reach {
      owner.whole = nil
      super.mouseDown(with: event)
      // The call above returns when the button is up.
      if selectedRange().length == 0 && !flags.contains(.shift) { _ = follows(here, event) }
      return
    }
    let only = option && event.clickCount == 1 ? " only" : ""
    let command_of = { (to: Int) in reach ? "reach \(to)" : to == at ? "select \(at) \(times)\(only)" : "select \(at) \(times) \(to)\(only)" }
    press = (at, command_of); owner.pressed(command_of(at))
  }
  override func mouseDragged(with event: NSEvent) {
    guard let press else { return super.mouseDragged(with: event) }
    autoscroll(with: event)
    let to = source(letter(at: convert(event.locationInWindow, from: nil)))
    if to != press.at { self.press?.at = to; owner?.pressed(press.command(to)) }
  }
  override func mouseUp(with event: NSEvent) { if press == nil { super.mouseUp(with: event) }; press = nil }

  // The pointer keeps its look over a text on which the person draws.
  override func mouseMoved(with event: NSEvent) { if owner?.ink.tool == nil { super.mouseMoved(with: event) } }
  override func cursorUpdate(with event: NSEvent) { if owner?.ink.tool == nil { super.cursorUpdate(with: event) } }

  override func paste(_ sender: Any?) { if owner?.page?.pasted(owner) != true { pasteAsPlainText(sender) } }
  override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool { item.action == #selector(paste(_:)) || super.validateUserInterfaceItem(item) }

  /// Scrolls to a part of the text, unless it is in sight.
  func sight(_ range: NSRange) {
    layoutManager!.ensureLayout(forCharacterRange: NSRange(location: 0, length: NSMaxRange(range)))
    let at = NSRange(location: min(range.location, max(content.length - 1, 0)), length: min(max(range.length, 1), content.length))
    guard let scroll = enclosingScrollView, let first = boxes(at).first else { return }
    let seen = scroll.documentVisibleRect
    if first.minY < seen.minY || first.maxY > seen.maxY { owner?.top = first.minY - max(min(60, (seen.height - first.height) / 2), 0) }
  }
}
