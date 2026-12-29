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
