import Host
import UIKit

/// What Body, the source, and Sheet, the rendered text, have in common: the marks, the selection and the menu for it.
class Reader: Text, UITextViewDelegate {
  weak var owner: WindowView?
  /// The marks of programs, the matches of a search, and what lights up: a selection of the program, or a change by someone else.
  var marks: [NSRange] = [] { didSet { redraw() } }
  var finds: [NSRange] = [] { didSet { redraw() } }
  var lighted: NSRange? { didSet { if lighted != oldValue { redraw() } } }

  override init(look: Look) {
    super.init(look: look); delegate = self; alwaysBounceVertical = false; keyboardDismissMode = .interactive
    contentInset.bottom = 24
    // iOS would add the space of the clock at the top once more.
    automaticallyAdjustsScrollIndicatorInsets = false
  }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }
  override func dressed() { super.dressed(); textContainerInset = UIEdgeInsets(top: 14, left: look.pad, bottom: 14, right: look.pad) }
  /// A sign at a heading that closes or opens its section. `at` is the heading in the source, and `after` the last letter of its line in this text.
  struct Sign: Equatable { var at: Int, after: Int, closed: Bool }
  var signs: [Sign] = [] { didSet { if signs != oldValue { setNeedsLayout() } } }
  private var buttons: [Turn] = []
  // iOS calls this at each step of a scroll too.
  override func layoutSubviews() { super.layoutSubviews(); if !signs.isEmpty || !buttons.isEmpty { point() } }
  /// Puts the signs of the headings in sight at their places.
  private func point() {
    let inset = textContainerInset, seen = layoutManager.characterRange(forGlyphRange: layoutManager.glyphRange(forBoundingRect: bounds.offsetBy(dx: -inset.left, dy: -inset.top), in: textContainer), actualGlyphRange: nil)
    let all = signs.compactMap { sign in NSLocationInRange(sign.after, seen) ? boxes(NSRange(location: sign.after, length: 1)).last.map { (sign, $0) } : nil }; var used = 0
    for (n, (sign, box)) in all.enumerated() {
      // In the source, two headings can be on lines one after the other. Each sign then takes the touches of its own line only.
      let high = [n - 1, n + 1].filter(all.indices.contains).reduce(40) { min($0, abs(all[$1].1.midY - box.midY)) }
      if used == buttons.count { let new = Turn(); new.reader = self; buttons.append(new); addSubview(new) }
      let one = buttons[used], wide = sign.closed ? 64.0 : 44.0; used += 1; one.take(sign, look)
      let place = CGRect(x: min(box.maxX, bounds.width - (sign.closed ? 44 : 26)), y: box.midY - high / 2, width: wide, height: high); if one.frame != place { one.frame = place }
    }
    buttons[used...].forEach { $0.removeFromSuperview() }; buttons.removeSubrange(used...)
  }
  // An inner view of iOS draws the text.
  private func redraw() { layoutManager.invalidateDisplay(forCharacterRange: NSRange(location: 0, length: content.length)) }
  /// Is called when the view has another size.
  func widened() {}
  /// After a turn of the phone, iOS drew only a part of the text in the new size.
  func renewed() { layoutManager.textContainerChangedGeometry(textContainer); setNeedsLayout(); DispatchQueue.main.async { [weak self] in self?.redraw() } }

  override func changes(_ range: NSRange, _ length: Int) {
    let move = { (one: NSRange) in let (from, to) = moved((one.location, NSMaxRange(one)), at: range.location, was: range.length, now: length); return NSRange(location: from, length: to - from) }
    marks = marks.map(move); finds = finds.map(move); lighted = lighted.map(move)
  }
  override func behind(_ range: NSRange, _ origin: CGPoint) {
    fill(marks, look.marked, in: range); fill(finds, look.marked, in: range)
    if let lighted { fill([lighted], look.new, in: range) }
  }
  /// Scrolls to a part of the text, unless it is in sight.
  func sight(_ range: NSRange) {
    guard content.length > 0, let first = boxes(NSRange(location: min(range.location, content.length - 1), length: 1)).first else { return }
    if first.minY < contentOffset.y || first.maxY > contentOffset.y + bounds.height { owner?.top = first.minY - 60 }
  }

  func textViewDidBeginEditing(_: UITextView) { owner?.choose() }
  func textViewDidEndEditing(_: UITextView) { owner?.left(); owner?.page?.rests() }
  func textViewDidChangeSelection(_: UITextView) { owner?.selected(self) }
  func scrollViewDidScroll(_: UIScrollView) { owner?.scrolled() }
  func textView(_: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool { changes(range, text.utf16.count); return true }
  func textView(_: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
    guard let owner, range.length > 0 else { return nil }
    let own = [UIAction(title: "Comment") { _ in owner.choose(); _ = owner.tag_.act("Comment") }, UIAction(title: "Open") { _ in owner.choose(); owner.open() }]
    return UIMenu(children: own + suggestedActions)
  }
}

/// The sign at a heading. A long press does the same to all sections of its level, as a click with Option does on a Mac.
final class Turn: UIButton {
  weak var reader: Reader?
  private var sign: Reader.Sign?, look = UIColor.clear
  init() {
    super.init(frame: .zero); contentHorizontalAlignment = .left; accessibilityIdentifier = "section"
    addAction(UIAction { [weak self] _ in self?.turn() }, for: .touchUpInside); addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held)))
  }
  required init?(coder: NSCoder) { fatalError() }
  func take(_ new: Reader.Sign, _ look: Look) {
    if new == sign && look.soft == self.look { return }
    sign = new; self.look = look.soft; accessibilityLabel = new.closed ? "Open the section" : "Close the section"
    // Without an animation of the button's title.
    UIView.performWithoutAnimation { setAttributedTitle(NSAttributedString(string: new.closed ? " ▸ …" : " ▾", attributes: [.font: look.mono, .foregroundColor: look.soft]), for: .normal); layoutIfNeeded() }
  }
  private func turn(all: Bool = false) { if let owner = reader?.owner, let sign { owner.page?.write("\(owner.id)/ctl", "fold \(sign.at)\(all ? " all" : "")") } }
  @objc private func held(_ press: UILongPressGestureRecognizer) { if press.state == .began { turn(all: true) } }
}

/// The source of a text, with its syntax colors.
final class Body: Reader {
  var colors = Colors() { didSet { if !coloring { paint() } } }
  private var coloring = false
  /// The headings of the text and their sections. All positions stay those of the whole text: a closed section only takes no space.
  private(set) var sections: [Section] = [], parts: [Section] = []
  /// Takes the sections, and shows the open ones.
  func outline(_ new: [Section]) {
    sections = new; let was = parts; parts = content.contains("\r") ? [] : new.hidden; sign()
    if was == parts { return }
    if selectedRange.length == 0, let one = parts.first(where: { $0.hides(selectedRange.location) }) { selectedRange.location = one.from }
    let all = NSRange(location: 0, length: content.length), top = contentOffset
    layoutManager.invalidateGlyphs(forCharacterRange: all, changeInLength: 0, actualCharacterRange: nil); layoutManager.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
    textStorage.beginEditing(); textStorage.edited(.editedAttributes, range: all, changeInLength: 0); textStorage.endEditing()
    contentOffset = top; setNeedsLayout(); setNeedsDisplay()
  }
  /// Finds the letters where the signs stand.
  func sign() {
    signs = content.contains("\r") ? [] : sections.filter { one in one.to > one.from && one.from <= content.length && one.from > one.at && !parts.contains { one.at >= $0.from && one.at < $0.to } }.map { one in
      // The sign of a heading with a line below it is at its words.
      let line = content.range(of: "\n", options: .backwards, range: NSRange(location: one.at, length: one.from - one.at - 1)).location
      return Sign(at: one.at, after: (line == NSNotFound || line == one.at ? one.from : line) - 1, closed: one.closed)
    }
  }
  /// Returns the hidden lines that have a letter of `range`: those from after the heading to the line break at the end of the section.
  private func gone(_ range: NSRange) -> [NSRange] { parts.compactMap { let its = NSRange(location: $0.from + 1, length: $0.to - $0.from); return NSIntersectionRange(its, range).length > 0 ? its : nil } }
  override func hides(_ range: NSRange) -> Bool { !parts.isEmpty && gone(range).contains { NSLocationInRange(range.location, $0) } }
  // The letters of a closed section are not drawn. Its line breaks stay, and `hides` gives its lines no height.
  func layoutManager(_ manager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>, properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>, font: UIFont, forGlyphRange range: NSRange) -> Int {
    if parts.isEmpty || range.length == 0 { return 0 }
    let first = characterIndexes[0], gone = gone(NSRange(location: first, length: characterIndexes[range.length - 1] - first + 1)); if gone.isEmpty { return 0 }
    var its = Array(UnsafeBufferPointer(start: properties, count: range.length))
    for n in its.indices where content.character(at: characterIndexes[n]) != 10 && gone.contains(where: { NSLocationInRange(characterIndexes[n], $0) }) { its[n] = .null }
    manager.setGlyphs(glyphs, properties: its, characterIndexes: characterIndexes, font: font, forGlyphRange: range); return range.length
  }

  override init(look: Look) {
    super.init(look: look)
    func key(_ name: String) -> () -> Void { { [weak self] in self?.owner?.tag_.key(name) } }
    func types(_ sign: String) -> () -> Void { { [weak self] in self?.insertText(sign) } }
    inputAccessoryView = Row([("Hide", { [weak self] in self?.resignFirstResponder() }), ("Run", key("Run")), ("Comment", key("Comment")), ("tab", { [weak self] in if let self, let owner = self.owner, owner.isLast(self.selectedRange.location) { owner.complete("next") } else { self?.insertText("  ") } }), ("|", types("|")), ("/", types("/")), ("`", types("`")), ("-", types("-"))])
  }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }
  override func dressed() { super.dressed(); paint() }

  /// The number of ranges up to which all colors are drawn. More would make each letter slow.
  private static let most = 20_000
  /// Gives the words their colors.
  private func paint() {
    // A word that is not finished yet, such as in Japanese, must keep its look.
    guard markedTextRange == nil else { return }
    let all = NSRange(location: 0, length: content.length)
    textStorage.beginEditing(); textStorage.addAttribute(.foregroundColor, value: look.text, range: all)
    if colors.kind.count <= Self.most { for (n, kind) in colors.kind.enumerated() where colors.to[n] <= all.length { textStorage.addAttribute(.foregroundColor, value: look.color(of: kind), range: NSRange(location: colors.from[n], length: colors.to[n] - colors.from[n])) } }
    textStorage.endEditing(); typingAttributes = attributes
  }
  override func changes(_ range: NSRange, _ length: Int) {
    super.changes(range, length)
    if !sections.isEmpty { sections = sections.moved(range, length); parts = parts.moved(range, length); signs = signs.compactMap { NSLocationInRange($0.after, range) || $0.after >= content.length ? nil : Sign(at: $0.at < NSMaxRange(range) ? $0.at : $0.at + length - range.length, after: $0.after < NSMaxRange(range) ? $0.after : $0.after + length - range.length, closed: $0.closed) } }
    if !colors.isEmpty { coloring = true; colors.edited(at: range.location, was: range.length, now: length); coloring = false }
  }
  override func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
    if let owner, owner.state.console, owner.ends == 0, markedTextRange == nil {
      if text == "\n" { owner.enters(); return false }
      if text == "\t" { if owner.isLast(range.location) { owner.complete("next") }; return false }
      if text.utf16.contains(13) {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if owner.isLast(NSMaxRange(range)) { owner.ends = lines.filter { $0 == "\n" }.count }
        insertText(lines); return false
      }
      // The lines that end in pasted text run, if it goes to the last line.
      if owner.isLast(NSMaxRange(range)) { owner.ends = text.filter { $0 == "\n" }.count }
    }
    editing = true; return super.textView(view, shouldChangeTextIn: range, replacementText: text)
  }
  func textViewDidChange(_: UITextView) { editing = false; owner?.typed() }
  private var cursor = 0, editing = false
  // The cursor jumps over a closed section, but not in the middle of an edit: the program opens a section that the edit reaches.
  override func textViewDidChangeSelection(_ view: UITextView) {
    let at = selectedRange, on = at.location > cursor; cursor = at.location
    if at.length == 0, !editing, markedTextRange == nil, let one = parts.first(where: { $0.hides(at.location) }) { let to = on && one.to < content.length ? one.to + 1 : one.from; if to != at.location { selectedRange = NSRange(location: to, length: 0); return } }
    super.textViewDidChangeSelection(view)
  }
}
