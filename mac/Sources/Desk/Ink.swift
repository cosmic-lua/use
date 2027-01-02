import AppKit
import Host

/// Shows the marks on a window, and reports what the person draws (`Pens`). This is the native form of static/drawing.js: only what needs the screen. It lies
/// over the text, and lets the mouse through except while the person draws.
final class Ink: NSView, NSTextFieldDelegate {
  private unowned let owner: WindowView
  private let pens: Pens
  var marks: [Mark] { pens.marks }
  var all: [Placed] { pens.all }
  var tool: Message.Shape? { pens.tool }
  var chosen: String? { pens.chosen }
  /// The field for a text, and its place.
  private(set) var field: NSTextField?
  private var words: Pens.Words?

  init(_ owner: WindowView) { self.owner = owner; pens = Pens(owner, reach: 9); super.init(frame: .zero); isHidden = true; clipsToBounds = true; pens.changed = { [weak self] in self?.again() } }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { tool != nil }
  private var look: Look { owner.body.look }

  // MARK: The program

  /// Takes the marks and the tool from the program.
  func set(_ marks: [Mark], _ name: String?) {
    let tool = name.flatMap(Message.Shape.init(rawValue:)); if tool == nil && self.tool != nil { keep() }
    let had = window?.firstResponder === self; if !pens.set(marks, tool) { return }
    window?.invalidateCursorRects(for: self); owner.tag_.needsDisplay = true
    // The keys are for the marks, also after a click on a tool in the tag.
    if tool != nil, field == nil, owner.page?.current === owner { window?.makeFirstResponder(self) } else if tool == nil, had { window?.makeFirstResponder(owner.view) }
  }
  func did(_ n: Int) { pens.did(n) }
  func edited(at: Int, was: Int, now: Int) { pens.edited(at: at, was: was, now: now) }
  /// Draws the marks again, for a text, a size or a scroll that has changed.
  func again() { isHidden = pens.rests; needsDisplay = true; stand() }

  /// The start of the text in this view.
  private var start: CGPoint { convert(NSPoint.zero, from: owner.view) }
  override func draw(_ dirty: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let start = start; context.translateBy(x: start.x, y: start.y)
    pens.draw(in: context) { NSAttributedString(string: $0, attributes: [.font: look.mono, .foregroundColor: look.pen]).draw(at: $1) }
  }

  // MARK: The person

  override func hitTest(_ point: NSPoint) -> NSView? {
    // The comments are in the text, and the person can use them while drawing.
    guard tool != nil, let its = super.hitTest(point), its !== self || !owner.remarks.holds(owner.view.convert(point, from: superview)) else { return nil }
    return its
  }
  override func resetCursorRects() { if tool != nil { addCursorRect(bounds, cursor: .crosshair) } }
  override func scrollWheel(with event: NSEvent) { owner.scroll.scrollWheel(with: event) }
  override func keyDown(with event: NSEvent) {
    switch event.keyCode {
    case _ where !event.modifierFlags.intersection([.command, .control, .option]).isEmpty: super.keyDown(with: event)
    case 51, 117: pens.erases()
    case 53: pens.escapes()
    default: super.keyDown(with: event)
    }
  }
  /// Follows the pointer.
  override func mouseDown(with event: NSEvent) {
    guard tool != nil, let page = owner.page else { return }
    // The program can close the window while the button is down.
    let owner = owner, point = { (event: NSEvent) in owner.view.convert(event.locationInWindow, from: nil) }
    keep(); owner.choose(); window?.makeFirstResponder(self); pens.begins(point(event))
    // The pen needs each point between two frames.
    let joins = NSEvent.isMouseCoalescingEnabled; NSEvent.isMouseCoalescingEnabled = false; defer { NSEvent.isMouseCoalescingEnabled = joins }
    while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) { pens.moves(point(next)); if next.type == .leftMouseUp { break } }
    guard page.windows[owner.id] === owner else { return pens.drops() }
    if let words = pens.ends(twice: event.clickCount > 1) { ask(words) }
  }

  /// Opens a field for a text.
  private func ask(_ words: Pens.Words) {
    let field = NSTextField(string: words.mark?.text ?? ""); field.font = look.mono; field.textColor = look.pen; field.backgroundColor = look.paper; field.focusRingType = .none; field.delegate = self; field.setAccessibilityLabel("Text on the window")
    field.usesSingleLineMode = true; self.field = field; self.words = words; addSubview(field); stand(); window?.makeFirstResponder(field)
  }
  private func stand() { if let field, let at = words?.at { field.frame = NSRect(x: at.x + start.x - 5, y: at.y + start.y - look.mono.ascender - 5, width: 260, height: field.intrinsicContentSize.height) } }
  /// Takes the text of an open field.
  func keep() {
    guard let field, let words else { return }
    let text = field.stringValue, had = field.currentEditor() != nil; self.field = nil; self.words = nil; field.delegate = nil; field.removeFromSuperview()
    if had, tool != nil { window?.makeFirstResponder(self) }
    pens.takes(text, words)
  }
  func controlTextDidEndEditing(_ note: Notification) { keep() }
  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    if selector == #selector(cancelOperation(_:)) { field?.stringValue = words?.mark?.text ?? "" } else if selector != #selector(insertNewline(_:)) { return false }
    keep(); return true
  }
}

extension Text {
  /// Returns the rectangle of the letters of a part of the text, without the space between the lines.
  func tight(_ range: NSRange) -> NSRect? {
    guard range.length > 0, NSMaxRange(range) <= content.length else { return nil }
    let manager = layoutManager!, glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil), origin = textContainerOrigin; var out: NSRect?
    manager.enumerateLineFragments(forGlyphRange: glyphs) { line, _, container, part, _ in
      let its = NSIntersectionRange(part, glyphs), letters = manager.characterRange(forGlyphRange: its, actualGlyphRange: nil)
      // The space at which a line breaks can reach to the end of the line.
      let last = self.content.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted, options: .backwards, range: letters)
      guard its.length > 0, last.location != NSNotFound, let font = self.textStorage!.attribute(.font, at: letters.location, effectiveRange: nil) as? NSFont else { return }
      let words = manager.glyphRange(forCharacterRange: NSRange(location: letters.location, length: NSMaxRange(last) - letters.location), actualCharacterRange: nil), wide = manager.boundingRect(forGlyphRange: words, in: container)
      let one = NSRect(x: origin.x + wide.minX, y: origin.y + line.minY + manager.location(forGlyphAt: its.location).y - font.ascender, width: wide.width, height: font.ascender - font.descender)
      out = out?.union(one) ?? one
    }
    return out
  }
}

extension WindowView: Canvas {
  /// Returns the rectangle of a part of the source in the text, or nil if the window does not show it.
  func box(_ part: NSRange) -> CGRect? { rendered ? sheet.letters.shows(part).flatMap(sheet.tight) : body.tight(part) }
  /// The picture that is the whole text of the window, if there is one.
  var picture: CGRect? { let all = rendered ? sheet.images : []; return all.count == 1 && all[0].file.hasSuffix("/body.svg") ? all[0].box : nil }
  /// The pictures of the rendered text, each with its part of the source.
  var pictures: [(range: NSRange, box: CGRect)] { rendered ? sheet.images.compactMap { one in one.part.map { ($0, one.box) } } : [] }
  func nearest(_ point: CGPoint) -> Int { view.letter(at: point) }
  func source(of letter: Int) -> Int { view.source(letter) }
  var wide: CGFloat { view.bounds.maxX }
  var brush: Pens.Brush { let look = body.look, font = look.mono; return Pens.Brush(pen: look.pen.cgColor, paper: look.paper.cgColor, ascender: font.ascender, descender: font.descender, size: font.pointSize) { NSAttributedString(string: $0, attributes: [.font: font]).size().width } }
  func tells(_ line: String) -> Int { page?.write("\(id)/ctl", line); return page?.calls ?? 0 }
}
