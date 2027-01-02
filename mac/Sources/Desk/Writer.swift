import AppKit

/// The field below the text of a window for messages to its program, and the word `Send`. Enter sends the message, and Shift+Enter breaks the line. The setting `enter` can have Enter break it.
final class Writer: Plain {
  private weak var owner: WindowView?
  let field: Entry
  private let send = Press(), scroll = NSScrollView()
  private static let above: CGFloat = 6, below: CGFloat = 8
  init(_ owner: WindowView, _ look: Look) {
    self.owner = owner; field = Entry(look: look); super.init(frame: .zero)
    field.name = "Message"; field.enters = { [weak self] in self?.sends() }; field.autoresizingMask = .width
    scroll.documentView = field; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.drawsBackground = false
    addSubview(scroll); addSubview(send); send.name = "Send"; send.does = { [weak self] _ in self?.sends() }
    field.leaves = { [weak owner] in if let owner { owner.window?.makeFirstResponder(owner.view) } }
    field.comes = { [weak self] in self?.needsDisplay = true; self?.owner?.choose() }; field.goes = { [weak self] in self?.needsDisplay = true }
    field.grows = { [weak self] in if let self, let owner = self.owner { owner.page?.write("\(owner.id)/draft", self.field.string); owner.needsLayout = true; self.needsLayout = true } }
    dress(look)
  }
  required init?(coder: NSCoder) { fatalError() }
  func dress(_ look: Look) { color = look.paper; field.look = look; send.set("Send", look.mono, look.link); needsLayout = true }

  /// Shows the text that the program has.
  func put(_ text: String) { if field.string != text { field.string = text; field.undoes.removeAllActions(); needsLayout = true; owner?.needsLayout = true } }
  /// Sends the message. If `now` is true, the program stops its work for it. The app empties the field at once, so that the next letters belong to the next message.
  func sends(now: Bool = false) {
    if field.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { window?.makeFirstResponder(field); return }
    if let owner { owner.page?.write("\(owner.id)/ctl", now ? "say now" : "say") }; put("")
  }
  /// Puts letters at the cursor of the field, which gets the keys.
  func types(_ letters: String) { window?.makeFirstResponder(field); field.insertText(letters, replacementRange: field.selectedRange()) }

  /// The place of the field in a width.
  private func box(_ wide: CGFloat) -> NSRect {
    let look = field.look; return NSRect(x: look.pad, y: Self.above, width: max(min(wide - 2 * look.pad - send.wide - 12, look.style.number("width", 640)), 40), height: 0)
  }
  /// The height for a width. The field grows with its text, up to a third of the window with the height `room`.
  func high(in wide: CGFloat, of room: CGFloat) -> CGFloat {
    let box = box(wide); if field.frame.width != box.width { field.setFrameSize(NSSize(width: box.width, height: field.frame.height)) }
    return min(field.textHeight + 6 + Self.above + Self.below, max(room / 3, 60)).rounded()
  }
  override func layout() {
    super.layout()
    var box = box(bounds.width); box.size.height = max(bounds.height - Self.above - Self.below, 0)
    scroll.frame = box; field.minSize = NSSize(width: 0, height: box.height); field.setFrameSize(NSSize(width: scroll.contentSize.width, height: max(field.textHeight + 6, box.height)))
    if window?.firstResponder === field { field.scrollRangeToVisible(field.selectedRange()) }
    let row = min(field.lineHeight + 6, box.height); send.frame = NSRect(x: box.maxX + 12, y: box.maxY - row, width: send.wide, height: row); needsDisplay = true
  }
  override func draw(_ dirty: NSRect) {
    super.draw(dirty)
    let look = field.look, edge = NSBezierPath(roundedRect: scroll.frame.insetBy(dx: 0.5, dy: 0.5), xRadius: look.round, yRadius: look.round)
    look.field.setFill(); edge.fill(); (window?.firstResponder === field ? look.link : look.line).setStroke(); edge.stroke()
  }
  override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(field) }
}

/// A text field that is as high as its words.
final class Entry: Text {
  var enters: () -> Void = {}, leaves: () -> Void = {}, comes: () -> Void = {}, goes: () -> Void = {}, grows: () -> Void = {}
  /// What it is for, and whether Enter breaks the line in it.
  var name = "" { didSet { setAccessibilityLabel(name) } }
  var breaks = false
  let undoes = UndoManager()
  /// Does `Undo` or `Redo`. The other shortcuts are not for this field.
  func undo(_ does: String) -> Bool { if does == "Undo" { undoes.undo() } else if does == "Redo" { undoes.redo() } else { return false }; return true }
  override init(look: Look) { super.init(look: look); allowsUndo = true; dressed() }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }
  override var undoManager: UndoManager? { undoes }
  override var lineHeight: CGFloat { look.size * 1.45 }
  override var baseFont: NSFont { look.sans }
  override var attributes: [NSAttributedString.Key: Any] { [.font: look.sans, .foregroundColor: look.text] }
  override func dressed() { super.dressed(); font = look.sans; typingAttributes = attributes; textContainerInset = NSSize(width: 7, height: 3) }
  override func drawBackground(in rect: NSRect) {
    if content.length == 0 { NSAttributedString(string: name, attributes: [.font: look.sans, .foregroundColor: look.soft]).draw(with: NSRect(x: 7, y: 3 + base, width: 0, height: 0), options: []) }
    super.drawBackground(in: rect)
  }
  override func didChangeText() { super.didChangeText(); needsDisplay = true; grows() }
  override func becomeFirstResponder() -> Bool { let did = super.becomeFirstResponder(); if did { comes(); needsDisplay = true }; return did }
  override func resignFirstResponder() -> Bool { let did = super.resignFirstResponder(); if did { goes(); needsDisplay = true }; return did }
  override func doCommand(by selector: Selector) {
    switch selector {
    case #selector(insertNewline(_:)) where !breaks: if NSApp.currentEvent?.type == .keyDown, NSApp.currentEvent?.modifierFlags.contains(.shift) == true { insertText("\n", replacementRange: selectedRange()) } else { enters() }
    case #selector(cancelOperation(_:)): leaves()
    default: super.doCommand(by: selector)
    }
  }
  override func paste(_ sender: Any?) { pastes(); pasteAsPlainText(sender) }
}
