import AppKit
import Host

/// The text of a window, with its colors and marks. All of them are positions in the source.
final class Body: Text {
  weak var owner: WindowView?
  var colors = Colors() { didSet { needsDisplay = true } }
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

  override func changes(_ range: NSRange, _ length: Int) {
    let move = { (one: NSRange) in let (from, to) = moved((one.location, NSMaxRange(one)), at: range.location, was: range.length, now: length); return NSRange(location: from, length: to - from) }
    if !colors.isEmpty { colors.edited(at: range.location, was: range.length, now: length) }
    marks = marks.map(move); finds = finds.map(move); lighted = lighted.map(move); gone = nil
  }
  override func didChangeText() { super.didChangeText(); owner?.typed() }
  override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
    super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
    owner?.selected(selectedRange())
  }

  // The colors of the text in sight are looked up while it is drawn.
  override func layoutManager(_ manager: NSLayoutManager, shouldUseTemporaryAttributes attributes: [NSAttributedString.Key: Any], forDrawingToScreen: Bool, atCharacterIndex at: Int, effectiveRange: NSRangePointer?) -> [NSAttributedString.Key: Any]? {
    let (kind, end) = colors.color(at: at)
    if let effectiveRange { effectiveRange.pointee = NSRange(location: at, length: max(min(NSMaxRange(effectiveRange.pointee), end) - at, 1)) }
    guard let kind else { return attributes }
    // A rendered text has the color of links, and a source has that of its syntax.
    return attributes.merging([.foregroundColor: owner?.rendered == true ? look.link : look.color(of: kind)]) { $1 }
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

  override func becomeFirstResponder() -> Bool { let did = super.becomeFirstResponder(); if did { owner?.choose() }; return did }

  // The program decides what a word, a sentence or a paragraph is (lib/units.tl). So the second and later clicks at one position ask it for a selection,
  // and a drag extends that by whole units. With Option the first click selects what three clicks select, and with Cmd too, what four clicks select.
  override func mouseDown(with event: NSEvent) {
    guard let owner else { return }
    window?.makeFirstResponder(self); owner.choose()
    let flags = event.modifierFlags, option = flags.contains(.option), command = flags.contains(.command), at = letter(at: convert(event.locationInWindow, from: nil))
    let times = event.clickCount + (option ? command ? 3 : 2 : 0), was = owner.held
    if command && !option { if event.clickCount == 1 { owner.look(at, event) }; return }
    // A Shift-click after a whole unit extends the selection to the end of another unit of that kind.
    let reach = flags.contains(.shift) && was != nil && was?.range == owner.whole
    if times < 2 && !reach {
      owner.whole = nil
      super.mouseDown(with: event)
      // The call above returns when the button is up.
      if owner.rendered && selectedRange().length == 0 && !flags.contains(.shift) { owner.follow(at, event) }
      return
    }
    let command_of = { (to: Int) in reach ? "reach \(to)" : to == at ? "select \(at) \(times)" : "select \(at) \(times) \(to)" }
    press = (at, command_of); owner.pressed(command_of(at))
  }
  override func mouseDragged(with event: NSEvent) {
    guard let press else { return super.mouseDragged(with: event) }
    autoscroll(with: event)
    let to = letter(at: convert(event.locationInWindow, from: nil))
    if to != press.at { self.press?.at = to; owner?.pressed(press.command(to)) }
  }
  override func mouseUp(with event: NSEvent) { if press == nil { super.mouseUp(with: event) }; press = nil }

  override func keyDown(with event: NSEvent) {
    guard let owner, owner.rendered, let letters = event.characters, letters.count == 1, letters != " ", event.modifierFlags.intersection([.command, .control, .option]).isEmpty, letters.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 && !(0xF700...0xF8FF).contains($0.value) }) else { return super.keyDown(with: event) }
    // A rendered text is not editable, so typed text goes to the tag: select a text, then type a comment on it.
    owner.begins(letters)
  }
  override func paste(_ sender: Any?) { if owner?.page?.pasted(owner) != true { pasteAsPlainText(sender) } }
  override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }
  override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool { item.action == #selector(paste(_:)) || super.validateUserInterfaceItem(item) }
  // The window takes files that are dropped (WindowView).
  override var acceptableDragTypes: [NSPasteboard.PasteboardType] { isEditable ? [.string] : [] }

  /// Scrolls to a part of the text, unless it is in sight.
  func sight(_ range: NSRange) {
    layoutManager!.ensureLayout(forCharacterRange: NSRange(location: 0, length: NSMaxRange(range)))
    let at = NSRange(location: min(range.location, max(content.length - 1, 0)), length: min(max(range.length, 1), content.length))
    guard let scroll = enclosingScrollView, let first = boxes(at).first else { return }
    let seen = scroll.documentVisibleRect
    if first.minY < seen.minY || first.maxY > seen.maxY { owner?.top = first.minY - 60 }
  }
}
