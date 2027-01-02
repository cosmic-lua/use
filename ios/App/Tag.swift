import Host
import UIKit

/// What has a tag: the page or a window.
protocol Owner: AnyObject {
  var id: String { get }
  var page: Page? { get }
  /// Whether the commands in the tag stand out.
  var active: Bool { get }
}

/// The tag of `owner`: a text whose words can be commands. A tap on a command runs it, and a tap beside it puts the cursor there.
final class Tag: Text, UITextViewDelegate {
  weak var owner: Owner?
  /// The parts of the text that are commands, according to the program.
  private var words: [NSRange] = []
  /// The commands that have nothing to do now, which are not in `words`, and those that stand out in each window.
  private var dim: [NSRange] = [], lit: [NSRange] = []
  /// The part that is not in sight while nobody uses the tag.
  private var rest: NSRange?
  func takes(words: [NSRange], dim: [NSRange], lit: [NSRange], rest: NSRange?) {
    if (self.words, self.dim, self.lit) == (words, dim, lit) && self.rest == rest { return }
    (self.words, self.dim, self.lit, self.rest) = (words, dim, lit, rest); shows(); color(); setNeedsLayout()
  }
  /// The letters that are not in sight.
  private var gone = Hidden()
  /// Whether a tap has opened the commands. The next tap outside closes them (`Page.hitTest`).
  private(set) var opened = false
  /// Shows the commands, or hides them.
  func opens(_ now: Bool) { trace(self, "opens \(now)"); if now == opened { return }; opened = now; if now { owner?.page?.opened = self }; shows() }
  /// Hides the commands while nobody uses the tag.
  private func shows() {
    let now = opened || isFirstResponder ? Hidden() : Hidden(rest, of: content); if now == gone { return }
    gone = now; let all = NSRange(location: 0, length: content.length)
    layoutManager.invalidateGlyphs(forCharacterRange: all, changeInLength: 0, actualCharacterRange: nil); layoutManager.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
    color(); setNeedsDisplay(); setNeedsLayout()
    var above = superview; while let one = above, one !== owner?.page { one.setNeedsLayout(); above = one.superview }; owner?.page?.setNeedsLayout()
  }
  @objc(layoutManager:shouldGenerateGlyphs:properties:characterIndexes:font:forGlyphRange:) func layoutManager(_ manager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>, properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>, font: UIFont, forGlyphRange range: NSRange) -> Int {
    gone.glyphs(manager, glyphs, properties, characterIndexes, font as CTFont, range)
  }
  /// The lines of the list that the program has for `Go` and `Do`, and the number of the chosen one, from 1.
  var choices: [Message.Choice] = [], chosen = 0
  /// What the words after the bar are for: `look` for a search, `comment` or `words` for the text, `list` for the choice in a list, or nil for a line to
  /// run. The program says it.
  var mode: String?
  /// Whether the line after the bar has a list. The list itself can come a little later.
  var lists: Bool { mode == "list" }
  /// The program says what the words are for. With `jump`, the keyboard opens for them, or closes.
  func means(_ how: String?, _ jump: Bool) {
    // The person has typed `Look`.
    if how == "look" && mode != "look" { window_?.sought() }
    mode = how; owner?.page?.setNeedsLayout()
    if jump { if how != nil { focus() } else { resignFirstResponder() } }
  }
  /// Chooses the line `n` of the list, from 1.
  func pick(_ n: Int) { does("pick", String(n)); resignFirstResponder() }
  /// Whether the person typed in the tag since the last line of it ran.
  var fresh = false
  private var presses: [Press] = []
  /// The buttons over a tag at rest: one opens the commands, and one puts the cursor in the line. A text that gets the cursor shows all of the tag, so its own
  /// place for a tap would be a wrong one.
  private let dots = Press(), after = Press()
  override var lineHeight: CGFloat { look.tall }
  var window_: WindowView? { owner as? WindowView }

  init(look: Look, owner: Owner) {
    self.owner = owner; super.init(look: look); delegate = self; isScrollEnabled = false; returnKeyType = .go
    accessibilityIdentifier = "tag \(owner.id)"
    dots.accessibilityLabel = "Commands"; dots.accessibilityIdentifier = "commands \(owner.id)"; after.accessibilityLabel = "Line"; after.accessibilityIdentifier = "line \(owner.id)"
    dots.addAction(UIAction { [weak self] _ in self?.ended = ProcessInfo.processInfo.systemUptime; self?.window_?.choose(); self?.opens(true) }, for: .touchUpInside)
    after.addAction(UIAction { [weak self] _ in self?.lines() }, for: .touchUpInside); for one in [dots, after] { one.isHidden = true; addSubview(one) }
    inputAccessoryView = Row([("Hide", { [weak self] in self?.leaves() }), ("tab", { [weak self] in self?.complete("next") }), ("|", { [weak self] in self?.insertText("|") }), ("/", { [weak self] in self?.insertText("/") }), ("~", { [weak self] in self?.insertText("~") }), ("-", { [weak self] in self?.insertText("-") }), ("$", { [weak self] in self?.insertText("$") }), ("\u{25b8}", { [weak self] in self?.enter(runs: true) })])
  }
  override init(look: Look) { fatalError("use init(look:owner:)") }
  required init?(coder: NSCoder) { fatalError("use init(look:owner:)") }
  override var attributes: [NSAttributedString.Key: Any] { [.font: look.mono, .foregroundColor: look.ink] }
  override func dressed() { super.dressed(); textContainerInset = UIEdgeInsets(top: 7, left: owner is Page ? look.pad : 0, bottom: 7, right: 8); color() }
  /// The height that other parts leave free for a tag that is `high`. The commands that a tap opened lie over what is below it.
  func rested(_ high: CGFloat) -> CGFloat { if rest != nil && (opened || isFirstResponder) { return min(high, max(still, look.tall + 14)) }; still = high; return high }
  /// The height of the tag when it was last at rest.
  private var still: CGFloat = 0
  /// The height of the tag in `width` points.
  func height(in width: CGFloat) -> CGFloat {
    if bounds.width != width { bounds.size.width = width }
    // iOS ends the text at the foot of a view that does not scroll, so the rows below would not count.
    textContainer.size = CGSize(width: width - textContainerInset.left - textContainerInset.right, height: .greatestFiniteMagnitude)
    return textHeight + 14
  }
  /// The width of the text as one row.
  var row: CGFloat { NSAttributedString(string: gone.seen(content), attributes: attributes).size().width.rounded(.up) + textContainerInset.left + textContainerInset.right + 2 }
  /// Keeps the cursor in view in a row that moves to the side.
  func textViewDidChangeSelection(_: UITextView) {
    guard isFirstResponder, superview is Slide else { return }
    DispatchQueue.main.async { self.owner?.page?.layoutIfNeeded(); if self.isFirstResponder, let end = self.selectedTextRange?.end, let slide = self.superview as? Slide { slide.scrollRectToVisible(self.caretRect(for: end).insetBy(dx: -30, dy: 0), animated: false) } }
  }
  /// Gives the commands their color.
  func color() {
    textStorage.addAttribute(.foregroundColor, value: look.ink, range: NSRange(location: 0, length: content.length))
    for word in words where NSMaxRange(word) <= content.length { textStorage.addAttribute(.foregroundColor, value: owner?.active == true || lit.contains(word) ? look.link : look.soft, range: word) }
    for word in dim where NSMaxRange(word) <= content.length { textStorage.addAttribute(.foregroundColor, value: look.soft.withAlphaComponent(0.45), range: word) }
    if gone.sign { textStorage.addAttribute(.foregroundColor, value: lit.isEmpty ? look.soft : look.link, range: gone.range) }
    typingAttributes = attributes
  }

  private var bar: Int { let at = content.range(of: "|").location; return at == NSNotFound ? content.length : at }
  /// The text after the bar.
  var line: String { bar < content.length ? content.substring(from: bar + 1).trimmingCharacters(in: .whitespaces) : "" }
  /// Sets the text after the bar to `line`, for the person.
  func enters(_ line: String, cursor: Bool = true) {
    let first = content.substring(to: bar).replacing(/\s+$/, with: "")
    put("\(first) | \(line)"); if cursor { focus() }
    wrote(); fresh = false
  }
  /// Moves the cursor to the end of the text.
  func focus() { trace(self, "focus"); held = false; becomeFirstResponder(); selectedRange = NSRange(location: content.length, length: 0) }

  override func changes(_ range: NSRange, _ length: Int) {
    // The program sends the new places of the commands after its answer. Until then they move with their words.
    let moves = { (one: NSRange) -> NSRange? in
      let (from, to) = moved((one.location, NSMaxRange(one)), at: range.location, was: range.length, now: length)
      return to - from == one.length ? NSRange(location: from, length: one.length) : nil
    }
    words = words.compactMap(moves); dim = dim.compactMap(moves); lit = lit.compactMap(moves)
    rest = rest.map { let (from, to) = moved(($0.location, NSMaxRange($0)), at: range.location, was: range.length, now: length); return NSRange(location: from, length: to - from) }
    setNeedsLayout(); superview?.setNeedsLayout()
  }
  override func replace(_ range: NSRange, with text: NSAttributedString) { super.replace(range, with: text); shows() }
  /// Puts the cursor where the last tap on a tag at rest was.
  private func lines() {
    let at = after.at.map { nearest(convert($0, from: after)) } ?? content.length, past = after.at.map { point in (boxes(NSRange(location: content.length - 1, length: 1)).last?.maxX ?? 0) <= convert(point, from: after).x } ?? true
    held = false; becomeFirstResponder(); held = true; selectedRange = NSRange(location: past ? content.length : min(max(at, bar + 2), content.length), length: 0)
  }
  override func becomeFirstResponder() -> Bool { let did = super.becomeFirstResponder(); trace(self, "become \(did) " + Thread.callStackSymbols.dropFirst(1).prefix(16).map { String($0.dropFirst(4).split(separator: " ").enumerated().filter { $0.offset == 0 || $0.offset >= 2 }.map(\.element).joined(separator: " ").prefix(70)) }.joined(separator: " / ")); if did { shows() }; return did }
  override func resignFirstResponder() -> Bool { let was = isFirstResponder, did = super.resignFirstResponder(); trace(self, "resign \(was) \(did)"); if did { opened = false; shows() }; return did }
  /// Reports the text.
  private func wrote() {
    guard let owner else { return }
    owner.page?.write("\(owner.id)/tag", (content as String).replacingOccurrences(of: "\n", with: " ")); owner.page?.setNeedsLayout()
  }

  // The commands are buttons above their words, so that all other taps are those of a text.
  override func layoutSubviews() {
    super.layoutSubviews()
    var all: [(String, CGRect)] = []
    let rests = gone.sign, head = rests ? boxes(gone.head).first ?? .zero : .zero, edge = head.maxX + 6; dots.isHidden = !rests; after.isHidden = !rests
    if rests { dots.tint = look.link; after.tint = .clear; dots.frame = CGRect(x: 0, y: 0, width: edge, height: bounds.height); after.frame = CGRect(x: edge, y: 0, width: max(bounds.width - edge, 0), height: bounds.height) }
    for word in words where NSMaxRange(word) <= content.length && gone.shows(word) { if let box = boxes(word).first { all.append((content.substring(with: word), box.insetBy(dx: -4, dy: -5))) } }
    while presses.count > all.count { presses.removeLast().removeFromSuperview() }
    while presses.count < all.count { let one = Press(); one.addTarget(self, action: #selector(pressed), for: .touchUpInside); presses.append(one); addSubview(one) }
    for (one, (name, box)) in zip(presses, all) { one.name = name; one.accessibilityLabel = name; one.tint = look.link; one.lit = window_?.ink.tool.map { $0.rawValue == name.lowercased() } == true ? look.pen.withAlphaComponent(0.45) : nil; if one.frame != box { one.frame = box } }
  }
  @objc private func pressed(_ one: Press) { trace(self, "pressed \(one.name)"); ended = ProcessInfo.processInfo.systemUptime; press(one.name) }
  /// Whether the last touch was on a button, and when it ended. The button can be gone when the touch ends. iOS then looks again for what is below the
  /// finger, and the text would take the tap and open the keyboard.
  private var held = false, ended: TimeInterval = 0
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let hit = super.hitTest(point, with: event); if let event, event.type == .touches { held = hit is Press || event.timestamp - ended < 0.4 }; trace(self, "hit \(hit.map { String(describing: type(of: $0)) } ?? "-") \(event.map { String($0.type.rawValue) } ?? "nil") held \(held) at \(Int(point.x)) after \(event.map { $0.timestamp - ended } ?? 0)"); return hit
  }
  override var canBecomeFirstResponder: Bool { let can = !held && super.canBecomeFirstResponder; trace(self, "can \(can) held \(held)"); return can }
  override func gestureRecognizerShouldBegin(_ one: UIGestureRecognizer) -> Bool { !held && super.gestureRecognizerShouldBegin(one) }

  func textView(_: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
    if text == "\n" { enter(); return false }
    if text == "\t" { complete("next"); return false }
    // A tag is one line of text, which can have several rows.
    if text.contains(where: \.isNewline) { insertText(text.split(whereSeparator: \.isNewline).joined(separator: " ")); return false }
    changes(range, text.utf16.count); return true
  }
  func textViewDidChange(_: UITextView) {
    fresh = true
    if markedTextRange == nil { color() }; wrote()
  }
  /// Asks the program to complete the word at the cursor with the `next` match.
  private func complete(_ how: String) {
    if mode == "look" { return }
    if lists { return does("pick", "write") }
    // As with typing, the completion replaces selected text.
    if selectedRange.length > 0 { insertText("") }; fresh = true
    does("complete", json(["at": selectedRange.location, "how": how, "tag": (content as String).replacingOccurrences(of: "\n", with: " ")]))
  }
  /// Ends a search, or hides the keyboard.
  @objc private func leaves() { if mode == "look" || lists { does("escape", "") } else { resignFirstResponder() } }
  @objc private func runs() { enter(runs: true) }
  @objc private func up() { does("pick", "up") }
  @objc private func down() { does("pick", "down") }
  override var keyCommands: [UIKeyCommand]? {
    let stop = UIKeyCommand(action: #selector(leaves), input: UIKeyCommand.inputEscape)
    // The arrows belong to a word that the keyboard composes.
    if lists, markedTextRange == nil {
      let all = [stop, UIKeyCommand(action: #selector(up), input: UIKeyCommand.inputUpArrow), UIKeyCommand(action: #selector(down), input: UIKeyCommand.inputDownArrow)]
      all.forEach { $0.wantsPriorityOverSystemBehavior = true }; return all
    }
    let option = UIKeyCommand(action: #selector(runs), input: "\r", modifierFlags: .alternate); option.wantsPriorityOverSystemBehavior = true
    return mode == "look" ? [stop, option] : [option]
  }
  func textViewDidBeginEditing(_: UITextView) { window_?.choose() }
  func textViewDidEndEditing(_: UITextView) { if let owner { owner.page?.write("\(owner.id)/ctl", "leaves"); owner.page?.setNeedsLayout() }; (superview as? Slide)?.contentOffset = .zero; owner?.page?.rests() }

  /// Reports Enter, or the command `key`, with everything that decides its meaning: the selection in the tag, and whether the person typed there.
  /// `runs` executes the line here, and does not send it to the program of the window.
  func enter(_ key: String? = nil, here: Bool = true, runs: Bool = false) {
    let at = isFirstResponder ? selectedRange : NSRange(location: content.length, length: 0)
    let what: [String: Any] = ["tag": content as String, "from": at.location, "to": NSMaxRange(at), "here": here, "fresh": fresh, "runs": runs]
    does(key.map { "do \($0)" } ?? "enter", json(what))
    // The output of the line is behind the keyboard.
    if key == nil && (mode == nil || lists) { resignFirstResponder() }
  }
  /// Runs a command of the tag or of the text.
  func press(_ what: String) {
    guard let page = owner?.page else { return }
    window_?.choose()
    if page.theirs.contains(what) { does("press", what); return }
    switch (what, window_) {
    case ("Back", nil): page.back()
    case ("Look", .some) where mode == "look": does("next", "")
    default: does("press", what)
    }
  }
  /// Does the commands that need the page: the selection, the cursor or the search. A shortcut, a typed line and a press all come here. `here` is true
  /// if the command is for the text of the tag. Returns nil if the program must do it: the page does not know it, it is for the last active window, or
  /// the person has an own version. `asked` is true if the program asks for it.
  func act(_ what: String, here: Bool = false, asked: Bool = false) -> Bool? {
    guard let page = owner?.page else { return false }
    if !asked && page.theirs.contains(what) { return nil }
    if what == "Back" { page.back(); return true }
    if what == "Bar" { focus(); selectedRange = NSRange(location: min(bar + 2, content.length), length: max(content.length - bar - 2, 0)); return true }
    // The program shows the list when it gets the tag. The line that was there comes back after it.
    if what == "Go" || what == "Do" {
      let tag = page.tag_
      tag.mode = "list"; tag.enters("\(what) "); tag.fresh = true; return true
    }
    guard let one = window_ else { return nil }
    if let look = what.wholeMatch(of: /Look(?:\s+(.*))?/) { one.seek(look.1.map { String($0) }); return true }
    switch what {
    case "Next", "Previous": does(what.lowercased(), "")
    // iOS shows a selection only in the text with the focus.
    case "All": one.view.becomeFirstResponder(); one.view.selectAll(nil)
    case "More", "Less": one.grow(what == "More")
    case "Run", "Now", "Comment": enter(what, here: here)
    default: return nil
    }
    return true
  }
  /// Runs the line of a shortcut in the person's file `shortcuts.tl`.
  func key(_ what: String) {
    let here = isFirstResponder
    switch what {
    // If the cursor is in the tag, these shortcuts apply to the text of the tag, unless the tag waits for the words of a comment.
    case "All" where here && !(window_?.asking == true && line.isEmpty): selectAll(nil)
    case "Undo" where here: undoManager?.undo()
    case "Redo" where here: undoManager?.redo()
    default: if act(what, here: here) == nil { press(what) }
    }
  }
  /// Writes a line of `ctl`, after the selection that it can apply to.
  func does(_ how: String, _ words: String) {
    guard let owner else { return }
    owner.page?.write("\(owner.id)/ctl", (window_.map { "held \(json($0.dot))\n" } ?? "") + "\(how) \(words.replacingOccurrences(of: "\n", with: " "))")
  }
}

/// A command in a tag.
private final class Press: UIControl {
  var name = "", tint = UIColor.link
  /// The color of the tool with which the person draws now.
  var lit: UIColor? { didSet { if lit != oldValue { backgroundColor = lit } } }
  override init(frame: CGRect) { super.init(frame: frame); layer.cornerRadius = 4; isAccessibilityElement = true; accessibilityTraits = .button }
  required init?(coder: NSCoder) { fatalError() }
  /// The place of the last tap.
  private(set) var at: CGPoint?
  override func endTracking(_ touch: UITouch?, with event: UIEvent?) { at = touch?.location(in: self); super.endTracking(touch, with: event) }
  override var isHighlighted: Bool { didSet { backgroundColor = isHighlighted ? tint.withAlphaComponent(0.3) : lit } }
}

/// Words at the end of a tag. A link in them that begins with `!` runs a command, and looks like a button.
final class Status: UIStackView {
  var look: Look { didSet { make() } }
  var pieces: [Piece] = [] { didSet { if pieces != oldValue { make() } } }
  /// Follows a link.
  var follow: (Piece) -> Void = { _ in }
  init(look: Look) { self.look = look; super.init(frame: .zero); alignment = .center; spacing = 0 }
  required init(coder: NSCoder) { fatalError() }
  private func make() {
    arrangedSubviews.forEach { $0.removeFromSuperview() }
    for piece in pieces where !piece.text.isEmpty {
      if piece.link == nil {
        let words = UILabel(); words.font = look.mono; words.textColor = look.ink; words.text = piece.text; words.setContentCompressionResistancePriority(.defaultLow, for: .horizontal); addArrangedSubview(words); continue
      }
      let button = piece.link!.hasPrefix("!"); var its = UIButton.Configuration.plain()
      its.attributedTitle = AttributedString(piece.text, attributes: AttributeContainer([.font: look.mono, .foregroundColor: button ? look.ink : look.link])); its.titleLineBreakMode = .byTruncatingTail
      its.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: button ? 9 : 2, bottom: 5, trailing: button ? 9 : 2)
      if button { its.background.strokeColor = look.line; its.background.backgroundColor = look.tag; its.background.cornerRadius = look.round }
      addArrangedSubview(UIButton(configuration: its, primaryAction: UIAction { [weak self] _ in self?.follow(piece) }))
    }
  }
  /// The width of all words.
  var wide: CGFloat { arrangedSubviews.isEmpty ? 0 : systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).width + 8 }
}

private func trace(_ tag: Tag, _ words: String) {
  guard let page = tag.owner as? Page else { return }
  let one = UILabel(frame: CGRect(x: 0, y: 900, width: 2, height: 2)); one.text = words; one.isAccessibilityElement = true; one.accessibilityIdentifier = "trace"; one.accessibilityLabel = String(format: "%.3f ", ProcessInfo.processInfo.systemUptime) + words; one.alpha = 0.05; one.isUserInteractionEnabled = false
  DispatchQueue.main.async { page.addSubview(one) }
}
