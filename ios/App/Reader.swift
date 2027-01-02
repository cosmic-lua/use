import Host
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// What Body, the source, and Sheet, the rendered text, have in common: the marks, the selection and the menu for it.
class Reader: Text, UITextViewDelegate {
  weak var owner: WindowView?
  /// The marks of programs, the matches of a search, and what lights up: a selection of the program, or a change by someone else.
  var marks: [NSRange] = [] { didSet { redraw() } }
  var finds: [NSRange] = [] { didSet { redraw() } }
  var lighted: NSRange? { didSet { if lighted != oldValue { redraw() } } }

  private lazy var taps = Taps(self)
  private lazy var more = More(self)

  override init(look: Look) {
    super.init(look: look); delegate = self; addGestureRecognizer(taps); addInteraction(more.shows); alwaysBounceVertical = false; keyboardDismissMode = .interactive
    contentInset.bottom = 24
    // iOS would add the space of the clock at the top once more.
    automaticallyAdjustsScrollIndicatorInsets = false
  }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }
  override func dressed() { super.dressed(); textContainerInset = UIEdgeInsets(top: 14, left: look.pad, bottom: 14, right: look.pad) }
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
  /// After a turn of the phone, iOS drew only a part of the text in the new size.
  func renewed() { layoutManager.textContainerChangedGeometry(textContainer); setNeedsLayout(); DispatchQueue.main.async { [weak self] in self?.redraw() } }

  override func changes(_ range: NSRange, _ length: Int) {
    super.changes(range, length)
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

  /// The selection when the present touch began, and whether the answer to an earlier tap was still to come.
  fileprivate(set) var before: (held: Held?, waits: Bool) = (nil, false)
  /// Returns whether `point` is on the selection.
  func selects(_ point: CGPoint) -> Bool { owner?.held != nil && boxes(selectedRange).contains { $0.insetBy(dx: -4, dy: -4).contains(point) } }
  /// Returns whether a tap at `point` has an effect of its own, such as that of a link, or that of a box to tick, which it also has in a selection.
  func acts(_ point: CGPoint, selected: Bool) -> Bool { false }
  /// Handles the second of two quick taps, or a tap on the selection. The program selects the word, or the next larger unit.
  fileprivate func grows(_ point: CGPoint) {
    guard let owner, content.length > 0 else { return }
    grew = ProcessInfo.processInfo.systemUptime; more.hides(); owner.choose(); if !isFirstResponder { _ = becomeFirstResponder() }
    owner.tap(nearest(point), before)
  }
  /// Returns the place after the line of the letter `at`, which can be the line break or the end of the text, for the comments on it.
  func end(after at: Int) -> CGPoint {
    let length = content.length; if at >= length, length == 0 || content.character(at: length - 1) == 10 { return CGPoint(x: look.pad, y: textContainerInset.top + textHeight - lineHeight / 2) }
    let last = min(at, length - 1), row = line(of: last)
    // The line break has no width.
    guard let words = [last, last - 1].first(where: { $0 >= 0 && content.character(at: $0) != 10 && line(of: $0).minY == row.minY }).flatMap({ boxes(NSRange(location: $0, length: 1)).last }) else { return CGPoint(x: look.pad, y: row.midY) }
    // The sign of a heading that folds its section stands there too.
    return CGPoint(x: words.maxX + (signs.first { $0.after == last - 1 || $0.after == last }.map { $0.closed ? 46 : 26 } ?? 0), y: words.midY)
  }
  // A swipe that begins on the line of a comment or on a sign scrolls too.
  override func touchesShouldCancel(in view: UIView) -> Bool { view is UIControl || super.touchesShouldCancel(in: view) }
  /// The time of the last tap that selects. No other touch, no key and no edit by the person has come since.
  fileprivate var grew: Double?
  override func insertText(_ text: String) { grew = nil; super.insertText(text) }
  override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) { grew = nil; super.pressesBegan(presses, with: event) }
  /// Shows the menu for the selection, which iOS shows only after its own gestures, once the taps have ended.
  func offers() { more.waits() }
  fileprivate func menu(_ suggested: [UIMenuElement]) -> UIMenu? {
    guard let owner, selectedRange.length > 0 else { return nil }
    let own = [UIAction(title: "Comment") { _ in owner.choose(); _ = owner.tag_.act("Comment") }, UIAction(title: "Open") { _ in owner.choose(); owner.open() }]
    return UIMenu(children: own + suggested)
  }
  // iOS shows a selection only in the text that has the keys, so without them the selection lights up here.
  override func becomeFirstResponder() -> Bool { let did = super.becomeFirstResponder(); if did, owner?.held != nil { lighted = nil }; return did }
  override func resignFirstResponder() -> Bool {
    let was = selectedRange, had = owner?.held != nil; var did = false
    owner?.quietly { did = super.resignFirstResponder(); if did && had && selectedRange != was { selectedRange = was } }
    if did && had { lighted = was; more.hides() }
    return did
  }

  func textViewDidBeginEditing(_: UITextView) { owner?.choose() }
  func textViewDidEndEditing(_: UITextView) { owner?.left(); owner?.page?.rests() }
  func textViewDidChangeSelection(_: UITextView) {
    // In a text to edit, iOS handles the first of two quick taps late, and then puts the cursor there after the second one has selected a word.
    if let grew, selectedRange.length == 0, ProcessInfo.processInfo.systemUptime - grew < 1, owner?.keeps() == true { return }
    owner?.selected(self)
  }
  func scrollViewDidScroll(_: UIScrollView) { owner?.scrolled() }
  func textView(_: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool { changes(range, text.utf16.count); return true }
  func textView(_: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
    range.length > 0 ? menu(suggestedActions) : nil
  }
}

/// The taps of a finger that select: the second of two quick taps, and each tap on the selection. All others fail at once, and so iOS handles them.
private final class Taps: UIGestureRecognizer, UIGestureRecognizerDelegate {
  private weak var reader: Reader?
  private var down = CGPoint.zero, began = 0.0, last: (at: CGPoint, time: Double, top: CGFloat)?
  init(_ reader: Reader) { self.reader = reader; super.init(target: nil, action: nil); addTarget(self, action: #selector(taps)); delegate = self; delaysTouchesEnded = false }
  @objc private func taps() { if state == .ended { reader?.grows(down) } }

  /// Leaves the touch to iOS. What it does to the selection is then what the person wants.
  private func fails() { reader?.grew = nil; state = .failed }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    guard let reader else { state = .failed; return }
    reader.before = (reader.owner?.held, reader.owner?.waiting == true)
    guard event.touches(for: self)?.count == 1, let touch = touches.first, touch.type != .indirectPointer else { last = nil; fails(); return }
    down = touch.location(in: reader); began = touch.timestamp
    let quick = last.map { began - $0.time < 0.35 && hypot(down.x - $0.at.x, down.y - $0.at.y) < 24 && $0.top == reader.contentOffset.y } ?? false, on = reader.selects(down)
    last = (down, began, reader.contentOffset.y)
    if !(on || quick) || reader.acts(down, selected: on) { fails() }
  }
  override func touchesMoved(_ touches: Set<UITouch>, with _: UIEvent) {
    if let touch = touches.first, case let at = touch.location(in: reader), hypot(at.x - down.x, at.y - down.y) > 10 || touch.timestamp - began > 0.4 { last = nil; fails() }
  }
  override func touchesEnded(_ touches: Set<UITouch>, with _: UIEvent) {
    if let touch = touches.first, touch.timestamp - began > 0.4 { last = nil; fails() } else { state = .ended }
  }
  override func touchesCancelled(_: Set<UITouch>, with _: UIEvent) { last = nil; reader?.grew = nil; state = .cancelled }

  // The taps of iOS wait for this one. Its handles, its long press and the scroll go on beside it.
  private func isTap(_ one: UIGestureRecognizer) -> Bool { one is UITapGestureRecognizer || String(describing: type(of: one)).contains("Tap") }
  func gestureRecognizer(_: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { isTap(other) && reader.map { other.view?.isDescendant(of: $0) == true } == true }
  // A field and the sign of a section have taps of their own.
  func gestureRecognizer(_: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { !(touch.view is UIControl) }
  func gestureRecognizer(_: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { !isTap(other) }
  override func canBePrevented(by _: UIGestureRecognizer) -> Bool { false }
}

/// The menu for a selection by taps.
private final class More: NSObject, UIEditMenuInteractionDelegate {
  private weak var reader: Reader?
  private(set) lazy var shows = UIEditMenuInteraction(delegate: self)
  private var soon: Timer?
  init(_ reader: Reader) { self.reader = reader }
  func hides() { soon?.invalidate(); shows.dismissMenu() }
  /// Waits for the next tap, because a menu over the text would take it.
  func waits() {
    soon?.invalidate()
    soon = .scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
      guard let self, let reader, reader.isFirstResponder, reader.selectedRange.length > 0, let box = box else { return }
      shows.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: CGPoint(x: box.midX, y: box.minY)))
    }
  }
  /// The part of the selection in sight.
  private var box: CGRect? {
    guard let reader else { return nil }
    let all = reader.boxes(reader.selectedRange).map { $0.intersection(reader.bounds) }.filter { !$0.isEmpty }
    return all.first.map { all.dropFirst().reduce($0) { $0.union($1) } }
  }
  func editMenuInteraction(_: UIEditMenuInteraction, menuFor _: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? { reader?.menu(suggestedActions) }
  func editMenuInteraction(_: UIEditMenuInteraction, targetRectFor _: UIEditMenuConfiguration) -> CGRect { box ?? .null }
}

/// The sign at a heading. A long press does the same to all sections of its level, as a click with Option does on a Mac.
final class Turn: UIButton {
  weak var reader: Reader?
  private var sign: Sign?, look = UIColor.clear
  init() {
    super.init(frame: .zero); contentHorizontalAlignment = .left; accessibilityIdentifier = "section"
    addAction(UIAction { [weak self] _ in self?.turn() }, for: .touchUpInside); addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held)))
  }
  required init?(coder: NSCoder) { fatalError() }
  func take(_ new: Sign, _ look: Look) {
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
  /// The distance of the tab stops, in letters. The program finds it, so that columns line up (`Lines.tab` in static/home/lib/lines.tl).
  var tab = 8 {
    didSet {
      if tab != oldValue { align() }
    }
  }
  private var aligned = 8
  /// Gives the text its tab stops. A word that is not finished yet, such as in Japanese, must keep its look, so the end of the word does it.
  func align() {
    if tab == aligned || markedTextRange != nil { return }
    aligned = tab; textStorage.addAttribute(.paragraphStyle, value: stops, range: NSRange(location: 0, length: content.length)); typingAttributes = attributes
  }
  private var stops: NSParagraphStyle {
    let one = NSMutableParagraphStyle(); one.tabStops = []; one.defaultTabInterval = CGFloat(tab) * ("0" as NSString).size(withAttributes: [.font: look.mono]).width; return one
  }
  override var attributes: [NSAttributedString.Key: Any] { super.attributes.merging([.paragraphStyle: stops]) { $1 } }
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
    align(); let all = NSRange(location: 0, length: content.length)
    textStorage.beginEditing(); textStorage.addAttribute(.foregroundColor, value: look.text, range: all)
    if colors.kind.count <= Self.most { for (n, kind) in colors.kind.enumerated() where colors.to[n] <= all.length { textStorage.addAttribute(.foregroundColor, value: look.color(of: kind), range: NSRange(location: colors.from[n], length: colors.to[n] - colors.from[n])) } }
    textStorage.endEditing(); typingAttributes = attributes
  }
  override func changes(_ range: NSRange, _ length: Int) {
    super.changes(range, length); owner?.ink.edited(at: range.location, was: range.length, now: length); owner?.remarks.edited(at: range.location, was: range.length, now: length)
    if !sections.isEmpty { sections = sections.moved(range, length); parts = parts.moved(range, length); signs = signs.compactMap { NSLocationInRange($0.after, range) || $0.after >= content.length ? nil : Sign(at: $0.at < NSMaxRange(range) ? $0.at : $0.at + length - range.length, after: $0.after < NSMaxRange(range) ? $0.after : $0.after + length - range.length, closed: $0.closed) } }
    if !colors.isEmpty { coloring = true; colors.edited(at: range.location, was: range.length, now: length); coloring = false }
  }
  override func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
    grew = nil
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
  func textViewDidChange(_: UITextView) { editing = false; align(); owner?.typed() }
  private var cursor = 0, editing = false
  // The cursor jumps over a closed section, but not in the middle of an edit: the program opens a section that the edit reaches.
  override func textViewDidChangeSelection(_ view: UITextView) {
    let at = selectedRange, on = at.location > cursor; cursor = at.location
    if at.length == 0, !editing, markedTextRange == nil, let one = parts.first(where: { $0.hides(at.location) }) { let to = on && one.to < content.length ? one.to + 1 : one.from; if to != at.location { selectedRange = NSRange(location: to, length: 0); return } }
    super.textViewDidChangeSelection(view)
  }
}
