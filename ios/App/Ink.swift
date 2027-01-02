import Host
import UIKit

/// Shows the marks on a window, and reports what the person draws with one finger or a pencil (`Pens`). Two fingers scroll. It lies over the text, and lets the
/// touches through except while the person draws.
final class Ink: UIView, UITextFieldDelegate, UIGestureRecognizerDelegate {
  private unowned let owner: WindowView
  private let pens: Pens
  var tool: Message.Shape? { pens.tool }
  var chosen: String? { pens.chosen }
  /// The field for a text, and its place.
  private var field: UITextField?, words: Pens.Words?
  private let pointer = Pointer(), scrolls = UIPanGestureRecognizer()
  private var top = 0.0

  init(_ owner: WindowView) {
    self.owner = owner; pens = Pens(owner, reach: 20); super.init(frame: .zero)
    isHidden = true; clipsToBounds = true; isOpaque = false; backgroundColor = .clear; contentMode = .redraw; accessibilityIdentifier = "drawing"
    pens.changed = { [weak self] in self?.again() }
    pointer.place = { [weak self] in $0.location(in: self?.owner.view) }; pointer.delegate = self; addGestureRecognizer(pointer)
    pointer.begins = { [weak self] in if let self { self.keep(); self.owner.choose(); self.becomeFirstResponder(); self.pointer.held = self.owner; self.pens.begins($0) } }
    pointer.moves = { [weak self] in self?.pens.moves($0) }; pointer.drops = { [weak self] in self?.pens.drops() }
    pointer.ends = { [weak self] in if let self, let words = self.pens.ends(twice: $0) { self.ask(words) } }
    scrolls.minimumNumberOfTouches = 2; scrolls.maximumNumberOfTouches = 2; scrolls.delegate = self; scrolls.addTarget(self, action: #selector(scrolled)); addGestureRecognizer(scrolls)
  }
  required init?(coder: NSCoder) { fatalError() }
  override var canBecomeFirstResponder: Bool { tool != nil }
  private var look: Look { owner.body.look }

  // MARK: The program

  /// Takes the marks and the tool from the program.
  func set(_ marks: [Mark], _ name: String?) {
    let tool = name.flatMap(Message.Shape.init(rawValue:)); if tool == nil && self.tool != nil { keep() }
    let had = isFirstResponder; if !pens.set(marks, tool) { return }
    owner.tag_.setNeedsLayout()
    // The keyboard goes, and the keys of another one are for the marks.
    if tool != nil, field == nil, owner.page?.current === owner { becomeFirstResponder() } else if tool == nil, had { resignFirstResponder(); owner.page?.rests() }
  }
  func did(_ n: Int) { pens.did(n) }
  func edited(at: Int, was: Int, now: Int) { pens.edited(at: at, was: was, now: now) }
  /// Draws the marks again, for a text, a size or a scroll that has changed.
  func again() { isHidden = pens.rests; if !isHidden { setNeedsDisplay() }; stand() }

  /// The start of the text in this view.
  private var start: CGPoint { convert(CGPoint.zero, from: owner.view) }
  override func draw(_ dirty: CGRect) {
    guard let context = UIGraphicsGetCurrentContext() else { return }
    let start = start; context.translateBy(x: start.x, y: start.y)
    pens.draw(in: context) { NSAttributedString(string: $0, attributes: [.font: look.mono, .foregroundColor: look.pen]).draw(at: $1) }
  }

  // MARK: The person

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    // The comments are in the text, and the person can use them while drawing.
    guard tool != nil, let its = super.hitTest(point, with: event), its !== self || !owner.remarks.holds(convert(point, to: owner.view)) else { return nil }
    return its
  }
  // The pointer begins at once, so the swipes of the page do not. Two fingers also scroll and show the map.
  func gestureRecognizer(_ one: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { other === scrolls || other === pointer || other is UIPinchGestureRecognizer || other is Beside }
  // The swipes of the page wait for two fingers here.
  func gestureRecognizer(_ one: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { one === scrolls && other is UIPanGestureRecognizer }
  // A touch in the field is for its text.
  func gestureRecognizer(_: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { touch.view === self }
  @objc private func scrolled() {
    if scrolls.state == .began { top = owner.top }
    owner.top = top - scrolls.translation(in: self).y
  }
  override var keyCommands: [UIKeyCommand]? {
    // While the person writes a text, Backspace is for its letters.
    let all = (field == nil ? [UIKeyCommand(action: #selector(erases), input: "\u{8}")] : []) + [UIKeyCommand(action: #selector(escapes), input: UIKeyCommand.inputEscape)]
    all.forEach { $0.wantsPriorityOverSystemBehavior = true }; return all
  }
  @objc private func erases() { pens.erases() }
  /// Escape in a field leaves the text as it was.
  @objc private func escapes() { if let field { field.text = words?.mark?.text ?? ""; keep() } else { pens.escapes() } }

  /// Opens a field for a text.
  private func ask(_ words: Pens.Words) {
    let field = UITextField(); field.text = words.mark?.text; field.font = look.mono; field.textColor = look.pen; field.backgroundColor = look.paper; field.layer.borderColor = look.pen.cgColor; field.layer.borderWidth = 1
    field.autocorrectionType = .no; field.autocapitalizationType = .none; field.returnKeyType = .done; field.delegate = self; field.accessibilityLabel = "Text on the window"; field.accessibilityIdentifier = "text on the window"
    self.field = field; self.words = words; addSubview(field); stand(); field.becomeFirstResponder()
  }
  /// The field stays in the window, also above the keyboard.
  private func stand() {
    guard let field, let at = words?.at else { return }
    let high = look.mono.lineHeight + 8, wide = min(260, bounds.width - 8)
    field.frame = CGRect(x: max(4, min(at.x + start.x - 5, bounds.width - wide - 4)), y: max(4, min(at.y + start.y - look.mono.ascender - 5, bounds.height - high - 4)), width: wide, height: high)
  }
  /// Takes the text of an open field.
  private func keep() {
    guard let field, let words else { return }
    let text = field.text ?? "", had = field.isFirstResponder; self.field = nil; self.words = nil; field.delegate = nil; field.removeFromSuperview()
    if had { if tool != nil { becomeFirstResponder() } else { owner.page?.rests() } }
    pens.takes(text, words)
  }
  func textFieldShouldReturn(_: UITextField) -> Bool { keep(); return true }
  func textFieldDidEndEditing(_: UITextField) { keep() }
}

/// One finger or a pencil from its first touch on. Another finger ends it, because two mean something else.
private final class Pointer: UIGestureRecognizer {
  var place: (UITouch) -> CGPoint = { _ in .zero }
  var begins: (CGPoint) -> Void = { _ in }, moves: (CGPoint) -> Void = { _ in }, ends: (_ twice: Bool) -> Void = { _ in }, drops: () -> Void = {}
  /// The window, which the program can close meanwhile.
  var held: AnyObject?
  private var touch: UITouch?
  override func touchesBegan(_ touches: Set<UITouch>, with _: UIEvent) {
    if touch == nil, touches.count == 1, let one = touches.first { touch = one; state = .began; begins(place(one)) } else { leaves() }
  }
  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    guard let touch, touches.contains(touch) else { return }
    // The pen needs each point between two frames.
    for one in event.coalescedTouches(for: touch) ?? [touch] { moves(place(one)) }; state = .changed
  }
  override func touchesEnded(_ touches: Set<UITouch>, with _: UIEvent) { if let one = touch, touches.contains(one) { touch = nil; state = .ended; ends(one.tapCount > 1) } }
  override func touchesCancelled(_: Set<UITouch>, with _: UIEvent) { leaves() }
  private func leaves() { if touch == nil { state = .failed } else { touch = nil; state = .cancelled; drops() } }
  override func reset() { if touch != nil { touch = nil; drops() }; held = nil }
}

extension Text {
  /// Returns the rectangle of the letters of a part of the text, without the space between the lines.
  func tight(_ range: NSRange) -> CGRect? {
    guard range.length > 0, NSMaxRange(range) <= content.length else { return nil }
    let manager = layoutManager, glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil), left = textContainerInset.left; var out: CGRect?
    manager.enumerateLineFragments(forGlyphRange: glyphs) { _, _, container, part, _ in
      let its = NSIntersectionRange(part, glyphs), letters = manager.characterRange(forGlyphRange: its, actualGlyphRange: nil)
      // The space at which a line breaks can reach to the end of the line.
      let last = self.content.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted, options: .backwards, range: letters)
      guard its.length > 0, last.location != NSNotFound, let font = self.textStorage.attribute(.font, at: letters.location, effectiveRange: nil) as? UIFont else { return }
      let words = manager.glyphRange(forCharacterRange: NSRange(location: letters.location, length: NSMaxRange(last) - letters.location), actualCharacterRange: nil), wide = manager.boundingRect(forGlyphRange: words, in: container)
      // The letters are in the middle of their line.
      let line = self.line(of: letters.location), high = font.ascender - font.descender, one = CGRect(x: left + wide.minX, y: line.midY - high / 2, width: wide.width, height: high)
      out = out?.union(one) ?? one
    }
    return out
  }
}

extension WindowView: Canvas {
  func box(_ part: NSRange) -> CGRect? { rendered ? sheet.letters.shows(part).flatMap(sheet.tight) : body.tight(part) }
  var picture: CGRect? { let all = rendered ? sheet.images : []; return all.count == 1 && all[0].file.hasSuffix("/body.svg") ? all[0].box : nil }
  var pictures: [(range: NSRange, box: CGRect)] { rendered ? sheet.images.compactMap { one in one.part.map { ($0, one.box) } } : [] }
  func nearest(_ point: CGPoint) -> Int { view.nearest(point) }
  func source(of letter: Int) -> Int { rendered ? sheet.letters.from(letter) : letter }
  var wide: CGFloat { view.bounds.width }
  var brush: Pens.Brush { let look = body.look, font = look.mono; return Pens.Brush(pen: look.pen.cgColor, paper: look.paper.cgColor, ascender: font.ascender, descender: font.descender, size: font.pointSize) { NSAttributedString(string: $0, attributes: [.font: font]).size().width } }
  func tells(_ line: String) -> Int { page?.write("\(id)/ctl", line); return page?.calls ?? 0 }
}
