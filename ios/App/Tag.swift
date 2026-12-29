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
  var words: [NSRange] = [] { didSet { if words != oldValue { color(); setNeedsLayout() } } }
  /// The commands that have nothing to do now, which are not in `words`.
  var dim: [NSRange] = [] { didSet { if dim != oldValue { color() } } }
  /// The lines of the list that the program has for `Go` and `Do`, and the number of the chosen one, from 1.
  var choices: [Message.Choice] = [], chosen = 0
  /// Whether the line after the bar has such a list. The list itself can come a little later.
  var lists: Bool {
    guard let word = (content as String).firstMatch(of: /^[^|]*\|\s*(Go|Do)\s/)?.1 else { return false }
    return owner?.page?.theirs.contains(String(word)) != true && window_?.state.input != true && window_?.asking == nil
  }
  /// Whether `Go` or `Do` stands over a line that comes back after the list.
  private var over = false
  /// Chooses the line `n` of the list, from 1.
  func pick(_ n: Int) { does("pick", String(n)); resignFirstResponder() }
  /// Whether the person typed in the tag since the last line of it ran.
  var fresh = false
  private var presses: [Press] = []
  override var lineHeight: CGFloat { look.tall }
  var window_: WindowView? { owner as? WindowView }

  init(look: Look, owner: Owner) {
    self.owner = owner; super.init(look: look); delegate = self; isScrollEnabled = false; returnKeyType = .go
    accessibilityIdentifier = "tag \(owner.id)"
    inputAccessoryView = Row([("Hide", { [weak self] in self?.leaves() }), ("tab", { [weak self] in self?.complete("next") }), ("|", { [weak self] in self?.insertText("|") }), ("/", { [weak self] in self?.insertText("/") }), ("~", { [weak self] in self?.insertText("~") }), ("-", { [weak self] in self?.insertText("-") }), ("$", { [weak self] in self?.insertText("$") })])
  }
  override init(look: Look) { fatalError("use init(look:owner:)") }
  required init?(coder: NSCoder) { fatalError("use init(look:owner:)") }
  override var attributes: [NSAttributedString.Key: Any] { [.font: look.mono, .foregroundColor: look.ink] }
  override func dressed() { super.dressed(); textContainerInset = UIEdgeInsets(top: 7, left: owner is Page ? look.pad : 0, bottom: 7, right: 8); color() }
  /// The height of the tag in `width` points.
  func height(in width: CGFloat) -> CGFloat {
    if bounds.width != width { bounds.size.width = width }
    // iOS ends the text at the foot of a view that does not scroll, so the rows below would not count.
    textContainer.size = CGSize(width: width - textContainerInset.left - textContainerInset.right, height: .greatestFiniteMagnitude)
    return textHeight + 14
  }
  /// The width of the text as one row.
  var row: CGFloat { textStorage.size().width.rounded(.up) + textContainerInset.left + textContainerInset.right + 2 }
  /// Keeps the cursor in view in a row that moves to the side.
  func textViewDidChangeSelection(_: UITextView) {
    guard isFirstResponder, superview is Slide else { return }
    DispatchQueue.main.async { self.owner?.page?.layoutIfNeeded(); if self.isFirstResponder, let end = self.selectedTextRange?.end, let slide = self.superview as? Slide { slide.scrollRectToVisible(self.caretRect(for: end).insetBy(dx: -30, dy: 0), animated: false) } }
  }
  /// Gives the commands their color. `Put` says that a text is not saved, so it stands out in each window.
  func color() {
    textStorage.addAttribute(.foregroundColor, value: look.ink, range: NSRange(location: 0, length: content.length))
    for word in words where NSMaxRange(word) <= content.length { textStorage.addAttribute(.foregroundColor, value: owner?.active == true || (window_ != nil && content.substring(with: word) == "Put") ? look.link : look.soft, range: word) }
    for word in dim where NSMaxRange(word) <= content.length { textStorage.addAttribute(.foregroundColor, value: look.soft.withAlphaComponent(0.45), range: word) }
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
  func focus() { becomeFirstResponder(); selectedRange = NSRange(location: content.length, length: 0) }

  override func changes(_ range: NSRange, _ length: Int) {
    // The program sends the new places of the commands after its answer. Until then they move with their words.
    let moves = { (one: NSRange) -> NSRange? in
      let (from, to) = moved((one.location, NSMaxRange(one)), at: range.location, was: range.length, now: length)
      return to - from == one.length ? NSRange(location: from, length: one.length) : nil
    }
    words = words.compactMap(moves); dim = dim.compactMap(moves)
    setNeedsLayout(); superview?.setNeedsLayout()
  }
  /// Reports the text.
  private func wrote() {
    guard let owner else { return }
    owner.page?.write("\(owner.id)/tag", (content as String).replacingOccurrences(of: "\n", with: " ")); owner.page?.setNeedsLayout()
  }

  // The commands are buttons above their words, so that all other taps are those of a text.
  override func layoutSubviews() {
    super.layoutSubviews()
    var all: [(String, CGRect)] = []
    for word in words where NSMaxRange(word) <= content.length { if let box = boxes(word).first { all.append((content.substring(with: word), box.insetBy(dx: -4, dy: -5))) } }
    while presses.count > all.count { presses.removeLast().removeFromSuperview() }
    while presses.count < all.count { let one = Press(); one.addTarget(self, action: #selector(pressed), for: .touchUpInside); presses.append(one); addSubview(one) }
    for (one, (name, box)) in zip(presses, all) { one.name = name; one.accessibilityLabel = name; one.tint = look.link; if one.frame != box { one.frame = box } }
  }
  @objc private func pressed(_ one: Press) { press(one.name) }

  func textView(_: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
    if text == "\n" { if let one = window_, one.seeking != nil, line.hasPrefix("Look") { one.seeks("next") } else { window_?.seeking = nil; enter() }; return false }
    if text == "\t" { complete("next"); return false }
    // A tag is one line of text, which can have several rows.
    if text.contains(where: \.isNewline) { insertText(text.split(whereSeparator: \.isNewline).joined(separator: " ")); return false }
    changes(range, text.utf16.count); return true
  }
  func textViewDidChange(_: UITextView) {
    fresh = true; if line.wholeMatch(of: /(?:G|D|(?:Go|Do)\b.*)?/) == nil { over = false }
    if markedTextRange == nil { color() }; wrote(); if window_?.seeking != nil { window_?.seeks() }
  }
  private var completing = false
  /// Asks the program to complete the word at the cursor: the `next` match, or `end`.
  private func complete(_ how: String) {
    if window_?.seeking != nil { return }
    if lists { if how == "next" { does("pick", "write") }; return }
    completing = how == "next"
    // As with typing, the completion replaces selected text.
    if completing { if selectedRange.length > 0 { insertText("") }; fresh = true }
    does("complete", json(["at": selectedRange.location, "how": how, "tag": (content as String).replacingOccurrences(of: "\n", with: " "), "asking": window_?.asking != nil]))
  }
  /// Ends a search, or hides the keyboard.
  @objc private func leaves() { if let one = window_, one.seeking != nil { one.unseek() } else { if lists { does("pick", "end") }; resignFirstResponder() } }
  @objc private func up() { does("pick", "up") }
  @objc private func down() { does("pick", "down") }
  override var keyCommands: [UIKeyCommand]? {
    let stop = UIKeyCommand(action: #selector(leaves), input: UIKeyCommand.inputEscape)
    // The arrows belong to a word that the keyboard composes.
    if lists, markedTextRange == nil {
      let all = [stop, UIKeyCommand(action: #selector(up), input: UIKeyCommand.inputUpArrow), UIKeyCommand(action: #selector(down), input: UIKeyCommand.inputDownArrow)]
      all.forEach { $0.wantsPriorityOverSystemBehavior = true }; return all
    }
    return window_?.seeking == nil ? nil : [stop]
  }
  func textViewDidBeginEditing(_: UITextView) { window_?.choose() }
  func textViewDidEndEditing(_: UITextView) { if completing { complete("end") }; if lists || over { over = false; does("pick", "gone") }; owner?.page?.setNeedsLayout(); window_?.leftTag(); (superview as? Slide)?.contentOffset = .zero; owner?.page?.rests() }

  /// Reports Enter with everything that decides its meaning: the selection in the tag, whether the person typed there, and the selection in the window.
  func enter(note: Bool = false) {
    let at = isFirstResponder ? selectedRange : NSRange(location: content.length, length: 0)
    var what: [String: Any] = ["from": at.location, "to": NSMaxRange(at), "note": note, "fresh": fresh]
    if let asking = window_?.asking { what["asking"] = ["line": asking.line, "note": asking.note] }
    if let held = window_?.held { what["held"] = held.json }
    does("enter", json(what))
    // The output of the line is behind the keyboard.
    if !note && window_?.asking == nil { resignFirstResponder() }
  }
  /// Runs a command of the tag or of the text.
  func press(_ what: String) {
    guard let page = owner?.page else { return }
    window_?.choose()
    if page.theirs.contains(what) { does("press", what); return }
    switch (what, window_) {
    case ("Back", nil): page.back()
    case ("Look", let one?) where one.seeking != nil: one.seeks("next")
    case ("Enter", .some): enter()
    case ("Note", .some): enter(note: true)
    case ("Send", let one?): one.send("send")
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
      if !tag.lists && !tag.over { tag.over = true; tag.does("pick", "over \(tag.line)") }
      tag.enters("\(what) "); tag.fresh = true; return true
    }
    guard let one = window_ else { return nil }
    if let look = what.wholeMatch(of: /Look(?:\s+(.*))?/) { one.seek(look.1.map { String($0) }); return true }
    switch what {
    case "Next", "Previous": if one.seeking != nil && isFirstResponder { one.seeks(what == "Next" ? "next" : "last") } else { does(what.lowercased(), "") }
    // iOS shows a selection only in the text with the focus.
    case "All": one.view.becomeFirstResponder(); one.view.selectAll(nil)
    case "More", "Less": one.grow(what == "More")
    case "Note": enter(note: true)
    // In a console, this sends the typed line, as Enter does.
    case "Run" where !here && one.state.console && !one.rendered && (one.held?.text ?? "").isEmpty && one.asking == nil: one.enters()
    case "Run", "Now", "Comment": one.sent = one.text; does("key", "\(what) \(json(["here": here, "asking": one.asking != nil, "words": !line.isEmpty]))")
    default: return nil
    }
    return true
  }
  /// Runs the line of a shortcut in the person's file `shortcuts.tl`.
  func key(_ what: String) {
    let here = isFirstResponder
    switch what {
    // If the cursor is in the tag, these shortcuts apply to the text of the tag, unless the tag waits for the words of a note.
    case "All" where here && !(window_?.asking != nil && line.isEmpty): selectAll(nil)
    case "Undo" where here: undoManager?.undo()
    case "Redo" where here: undoManager?.redo()
    default: if act(what, here: here) == nil { press(what) }
    }
  }
  /// Does what the program answers to Run, Now and Comment.
  func acts(_ how: String) {
    guard let one = window_ else { return }
    switch how {
    case "run": one.run()
    case "quote": one.quote()
    case "send", "now": one.send(how, before: one.sent)
    case "note": enter(note: true)
    case _ where how.hasPrefix("note "): enter(note: true); one.page?.write("\(one.id)/ctl", "\(how.dropFirst(5)) notes")
    default: if how == "now back" { one.send("now", before: one.sent) }; one.noted(); one.page?.back()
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
  override init(frame: CGRect) { super.init(frame: frame); layer.cornerRadius = 4; isAccessibilityElement = true; accessibilityTraits = .button }
  required init?(coder: NSCoder) { fatalError() }
  override var isHighlighted: Bool { didSet { backgroundColor = isHighlighted ? tint.withAlphaComponent(0.3) : nil } }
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
