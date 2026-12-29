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
    super.init(look: look); addGestureRecognizer(taps); addInteraction(more.shows); delegate = self; alwaysBounceVertical = false; keyboardDismissMode = .interactive
    contentInset.bottom = 24
    // iOS would add the space of the clock at the top once more.
    automaticallyAdjustsScrollIndicatorInsets = false
  }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }
  override func dressed() { super.dressed(); textContainerInset = UIEdgeInsets(top: 14, left: look.pad, bottom: 14, right: look.pad) }
  // An inner view of iOS draws the text.
  private func redraw() { layoutManager.invalidateDisplay(forCharacterRange: NSRange(location: 0, length: content.length)) }
  /// Is called when the view has another size.
  func widened() {}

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

  /// The selection when the present touch began, and whether the answer to an earlier tap was still to come.
  fileprivate(set) var before: (range: NSRange?, waits: Bool) = (nil, false)
  /// Returns whether `point` is on the selection.
  func selects(_ point: CGPoint) -> Bool { owner?.held != nil && boxes(selectedRange).contains { $0.insetBy(dx: -4, dy: -4).contains(point) } }
  /// Returns whether a tap at `point` has an effect of its own, such as that of a link, or that of a box to tick, which it also has in a selection.
  func acts(_ point: CGPoint, selected: Bool) -> Bool { false }
  /// Handles the second of two quick taps, or a tap on the selection. The program selects the word, or the next larger unit.
  fileprivate func taps(_ point: CGPoint) {
    guard let owner, content.length > 0 else { return }
    more.hides(); owner.choose(); if !isFirstResponder { _ = becomeFirstResponder() }
    let place = CGPoint(x: point.x - textContainerInset.left, y: point.y - textContainerInset.top)
    owner.tap(layoutManager.characterIndexForGlyph(at: layoutManager.glyphIndex(for: place, in: textContainer)))
  }
  /// Shows the menu for the selection, which iOS shows only after its own gestures, once the taps have ended.
  func offers() { more.waits() }
  fileprivate func menu(_ suggested: [UIMenuElement]) -> UIMenu? {
    guard let owner, selectedRange.length > 0 else { return nil }
    let own = [UIAction(title: "Note") { _ in owner.choose(); owner.quote() }, UIAction(title: "Open") { _ in owner.choose(); owner.open() }]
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
  func textViewDidChangeSelection(_: UITextView) { owner?.selected(self) }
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
  @objc private func taps() { if state == .ended { reader?.taps(down) } }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    guard let reader else { state = .failed; return }
    reader.before = (reader.owner?.held?.range, reader.owner?.waiting == true)
    guard event.touches(for: self)?.count == 1, let touch = touches.first, touch.type != .indirectPointer else { last = nil; state = .failed; return }
    down = touch.location(in: reader); began = touch.timestamp
    let quick = last.map { began - $0.time < 0.35 && hypot(down.x - $0.at.x, down.y - $0.at.y) < 24 && $0.top == reader.contentOffset.y } ?? false, on = reader.selects(down)
    last = (down, began, reader.contentOffset.y)
    if !(on || quick) || reader.acts(down, selected: on) { state = .failed }
  }
  override func touchesMoved(_ touches: Set<UITouch>, with _: UIEvent) {
    if let touch = touches.first, case let at = touch.location(in: reader), hypot(at.x - down.x, at.y - down.y) > 10 || touch.timestamp - began > 0.4 { last = nil; state = .failed }
  }
  override func touchesEnded(_ touches: Set<UITouch>, with _: UIEvent) {
    if let touch = touches.first, touch.timestamp - began > 0.4 { last = nil; state = .failed } else { state = .ended }
  }
  override func touchesCancelled(_: Set<UITouch>, with _: UIEvent) { last = nil; state = .cancelled }

  // The taps of iOS wait for this one. Its handles, its long press and the scroll go on beside it.
  private func isTap(_ one: UIGestureRecognizer) -> Bool { one is UITapGestureRecognizer || String(describing: type(of: one)).contains("Tap") }
  func gestureRecognizer(_: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { isTap(other) && reader.map { other.view?.isDescendant(of: $0) == true } == true }
  // A field in the text has taps of its own.
  func gestureRecognizer(_: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { !(touch.view is UITextField) }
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

/// The source of a text, with its syntax colors.
final class Body: Reader {
  var colors = Colors() { didSet { if !coloring { paint() } } }
  private var coloring = false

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
    return super.textView(view, shouldChangeTextIn: range, replacementText: text)
  }
  func textViewDidChange(_: UITextView) { owner?.typed() }
}
