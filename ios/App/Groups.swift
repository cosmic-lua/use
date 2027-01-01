import Host
import UIKit

/// Shows the open comments on a window: the texts of each and a field for an answer as a group under the line of its words, and a sign at the end of that
/// line, which folds the group and opens it. The program holds the comments (static/home/lib/sheet.tl). The Mac app has the same (mac/Sources/Desk/Groups.swift).
final class Groups {
  private unowned let owner: WindowView
  private var all: [Remark] = [], shown: [String: Group] = [:], late = false
  private struct Seen: Equatable { let size: CGSize, dark: Bool, style: Style }
  /// The size and the look for which the groups have their places.
  private var seen: Seen?
  /// The comment whose field gets the cursor as soon as the window has it.
  private var wanted: String?
  /// Whether the group with the cursor has got a new text. Its field stays in view.
  fileprivate var grown = false
  init(_ owner: WindowView) { self.owner = owner }

  /// Takes the comments from the program.
  func set(_ new: [Remark]) { if new.isEmpty && all.isEmpty { return }; all = new; again() }
  func edited(at: Int, was: Int, now: Int) { for n in all.indices { all[n].edited(at: at, was: was, now: now) } }
  /// Shows other short forms of the times in the texts.
  func tell(_ times: [String: String]) { shown.values.forEach { $0.tell(times) } }
  /// Puts the groups at their places again, with the next layout of the window.
  func again() { if all.isEmpty && shown.isEmpty { return }; late = true; owner.setNeedsLayout() }
  /// Does a shortcut in the field that has the cursor. Returns false if there is none, or if it is not for the field.
  func key(_ what: String) -> Bool { shown.values.first { $0.answer.isFirstResponder }?.key(what) ?? false }

  private func place(_ one: Remark) -> Seat? { let sheet = owner.sheet; return owner.seat(one, closed: owner.body.parts, letters: owner.rendered ? sheet.letters : nil, head: sheet.head, paragraph: sheet.paragraph) }

  /// Makes room for the groups, and puts them and the signs there.
  func place() {
    guard let look = owner.page?.look, !all.isEmpty || !shown.isEmpty else { return }
    // The keyboard must keep its text while it composes a word.
    let view = owner.view, now = Seen(size: view.bounds.size, dark: look.dark, style: look.style); if !late && now == seen || owner.body.markedTextRange != nil { return }
    let wide = min(view.bounds.width - 2 * look.pad, look.style.number("width", 640)); if wide < 40 { return }
    grown = grown || seen?.size != now.size; late = false; seen = now
    for one in all { let its = shown[one.id] ?? Group(self, one, look); shown[one.id] = its; its.fill(one, look, wide: wide) }
    for (id, one) in shown where !all.contains(where: { $0.id == id }) { one.leave(); shown[id] = nil }
    // The comments of each line, in the order of their words.
    var lines: [Seat: [Group]] = [:]
    for one in all.sorted(by: { $0.on.from < $1.on.from }) { if let at = place(one) { lines[at, default: []].append(shown[one.id]!) } else { shown[one.id]!.leave() } }
    let rooms = Rooms(lines.mapValues { $0.filter { !$0.folded }.map(\.frame.height) }, size: look.size), top = owner.top
    if owner.rendered { owner.sheet.space(rooms.parts) } else { owner.body.make(rooms: rooms.lines, foot: rooms.foot) }
    late = false
    for (at, its) in lines { put(its, at, view, look) }
    if owner.top != top { owner.top = top }
    if let wanted, let one = shown[wanted], !one.folded, one.superview != nil { self.wanted = nil; focus(one) } else if grown { shows() }
    grown = false
  }
  /// Puts the signs at the end of a line, and the open groups below it.
  private func put(_ all: [Group], _ at: Seat, _ view: Reader, _ look: Look) {
    let length = view.content.length; var x = look.pad, middle = view.textContainerInset.top + view.lineHeight / 2, y = middle + view.lineHeight / 2
    func line(_ last: Int, free: Int?) {
      // The line break has no width.
      let row = view.line(of: last), words = [last, last - 1].first { $0 >= 0 && view.content.character(at: $0) != 10 && view.line(of: $0).minY == row.minY }.flatMap { view.boxes(NSRange(location: $0, length: 1)).last }
      x = words?.maxX ?? look.pad; middle = row.midY; y = free.map { view.line(of: $0).minY } ?? row.maxY
      // The sign of a heading that folds its section stands there too.
      if let sign = view.signs.first(where: { $0.after == last - 1 || $0.after == last }) { x += sign.closed ? 46 : 26 }
    }
    switch at {
    case .part(let n, let k): guard let ends = owner.sheet.ends(n, k) else { return }; line(ends.last, free: ends.free)
    case .line(let end): line(end, free: nil)
    case .end: if length > 0, view.content.character(at: length - 1) != 10 { line(length - 1, free: nil) } else { y = view.textContainerInset.top + view.textHeight - view.foot; middle = y - view.lineHeight / 2 }
    }
    y += Rooms.above
    for one in all {
      if one.sign.superview !== view { view.addSubview(one.sign) }
      let wide = one.sign.intrinsicContentSize.width
      one.sign.frame = CGRect(x: max(0, min(x, view.bounds.width - wide)), y: (middle - Group.row / 2).rounded(), width: wide, height: Group.row); x += wide
      if one.folded { one.removeFromSuperview(); continue }
      if one.superview !== view { view.addSubview(one) }
      one.frame.origin = CGPoint(x: look.pad, y: y.rounded()); y += one.frame.height + Rooms.above
    }
  }

  /// Whether a group or its sign is at a point of the text.
  func holds(_ point: CGPoint) -> Bool { shown.values.contains { [$0, $0.sign].contains { $0.superview === owner.view && $0.frame.contains(point) } } }
  func say(_ id: String, _ what: [String: Any]) { owner.page?.write("\(owner.id)/ctl", "comment \(json(what.merging(["id": id]) { $1 }))") }
  var home: WindowView { owner }
  /// Puts the cursor in the field of the comment `id`, or only the words `text` back into it.
  func open(_ id: String, _ text: String?) { if let text { shown[id]?.takes(text) } else if let one = shown[id], !one.folded, one.superview != nil { focus(one) } else { wanted = id; again() } }
  private func focus(_ one: Group) { one.answer.becomeFirstResponder(); shows(one) }
  /// Scrolls the group with the cursor into view, above the keyboard.
  func shows() { if let one = shown.values.first(where: { $0.answer.isFirstResponder }) { shows(one) } }
  private func shows(_ one: Group) { let past = one.frame.maxY + Rooms.below - owner.view.bounds.maxY, over = owner.view.bounds.minY - one.field; if past > 0 { owner.top += past } else if over > 0 { owner.top -= over } }
}

/// The texts of a comment, a field for an answer, and the words `Answer` and `Close`.
final class Group: UIView, UITextViewDelegate {
  /// The height of a word to tap.
  static let row: CGFloat = 32
  private weak var groups: Groups?
  let id: String
  let sign = UIButton(type: .system), answer: Letter
  private let send = UIButton(type: .system), shut = UIButton(type: .system), empty = UILabel(), note = UILabel()
  private var its: Remark, look: Look, texts: [Said] = []
  private var wide: CGFloat = 0
  var folded: Bool { its.folded == true }
  /// The top of the field in the text.
  var field: CGFloat { frame.minY + answer.frame.minY }

  init(_ groups: Groups, _ one: Remark, _ look: Look) {
    self.groups = groups; id = one.id; its = one; self.look = look; answer = Letter(look: look); its.says = []
    super.init(frame: .zero); accessibilityIdentifier = "comment"; layer.borderWidth = 1
    answer.put(one.draft ?? ""); answer.isScrollEnabled = false; answer.delegate = self; answer.accessibilityIdentifier = "answer"; empty.text = "Answer"; empty.isAccessibilityElement = false; note.text = "closed meanwhile"
    for one in [answer, empty, send, shut, note] { addSubview(one) }
    sign.accessibilityIdentifier = "comment sign"; sign.addAction(UIAction { [weak self] _ in self?.folds() }, for: .touchUpInside); sign.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held)))
    send.addAction(UIAction { [weak self] _ in self?.reply() }, for: .touchUpInside); shut.addAction(UIAction { [weak self] _ in self?.reply(closes: true) }, for: .touchUpInside)
  }
  required init?(coder: NSCoder) { fatalError() }
  private func folds(all: Bool = false) { groups?.say(id, ["folded": !folded].merging(all ? ["all": true] : [:]) { $1 }) }
  /// A long press does the same to all comments on the text, as a click with Option does on a Mac.
  @objc private func held(_ press: UILongPressGestureRecognizer) { if press.state == .began { folds(all: true) } }
  /// Puts words back into the field that could not be added. A comment that came back has them already.
  func takes(_ text: String) { if !answer.text.hasPrefix(text) { answer.put(text + answer.text); lay(); groups?.again() } }
  func leave() { sign.removeFromSuperview(); removeFromSuperview() }

  /// Adds what the person typed as an answer, and closes the comment if `closes` is true. The program gives back words that it could not add.
  private func reply(closes: Bool = false) {
    let words = answer.text.trimmingCharacters(in: .whitespacesAndNewlines); if words.isEmpty && !closes { answer.becomeFirstResponder(); return }
    var what: [String: Any] = ["words": words]; if closes { what["closed"] = true }
    groups?.say(id, what); answer.put(""); lay(); groups?.again()
    if closes { answer.resignFirstResponder() }
  }
  /// Enter breaks the line, as in the field for messages.
  func key(_ what: String) -> Bool {
    switch what {
    case "Run", "Now": reply()
    case "All": answer.selectAll(nil)
    case "Undo": answer.undoManager?.undo()
    case "Redo": answer.undoManager?.redo()
    default: return false
    }
    return true
  }

  /// Shows other short forms of the times. A longer one can take another line.
  func tell(_ times: [String: String]) {
    let was = texts.map(\.textHeight); texts.forEach { $0.tell(times) }
    if texts.map(\.textHeight) != was { lay(); groups?.again() }
  }
  /// Shows the present texts of the comment.
  func fill(_ one: Remark, _ look: Look, wide: CGFloat) {
    let other = one.says != its.says, dress = look.style != self.look.style || look.dark != self.look.dark || texts.isEmpty, noted = note.isHidden == (one.closed == true); its = one; self.look = look
    func name(_ one: UIButton, _ words: String) { UIView.performWithoutAnimation { one.setAttributedTitle(NSAttributedString(string: words, attributes: [.font: look.mono, .foregroundColor: look.link]), for: .normal); one.layoutIfNeeded() } }
    sign.alpha = one.pale == true ? 0.5 : 1; name(sign, " \(folded ? "▸" : "▾")\(one.says.count) "); sign.accessibilityLabel = "Comment: \(one.says.first?.text ?? "")"; sign.accessibilityValue = folded ? "closed" : "open"
    if dress {
      backgroundColor = look.tag; layer.borderColor = look.line.cgColor; layer.cornerRadius = look.round; answer.look = look; answer.backgroundColor = look.field; answer.layer.cornerRadius = look.round; edge()
      name(send, "Answer"); name(shut, "Close"); empty.font = look.sans; empty.textColor = look.soft; note.font = look.mono; note.textColor = look.soft
    }
    note.isHidden = one.closed != true
    if one.says.count > texts.count, answer.isFirstResponder { groups?.grown = true }
    if other || dress {
      texts.forEach { $0.removeFromSuperview() }
      texts = one.says.map { said in let text = Said(look: look); text.owner = groups?.home; text.isScrollEnabled = false; text.draw(Rendered(said.html)); addSubview(text); return text }
    }
    if other || dress || noted || wide != self.wide { self.wide = wide; lay() }
  }
  private func edge() { answer.layer.borderColor = (answer.isFirstResponder ? look.link : look.line).cgColor }
  /// Returns the height of `text` in `width` points.
  private func high(_ text: Text, _ width: CGFloat) -> CGFloat {
    if text.bounds.width != width { text.bounds.size.width = width; text.widened() }
    // iOS ends the text at the foot of a view that does not scroll, so the lines below would not count.
    let inset = text.textContainerInset; text.textContainer.size = CGSize(width: width - inset.left - inset.right, height: .greatestFiniteMagnitude)
    return text.textHeight.rounded(.up) + inset.top + inset.bottom
  }
  private func lay() {
    let within = wide - 22; var y: CGFloat = 6
    for (n, one) in texts.enumerated() { if n > 0 { y += 3 }; let high = high(one, within); one.frame = CGRect(x: 11, y: y, width: within, height: high); y += high }
    // The field and the two words are in one row. The words stay at its first line. Without enough room beside them, the field has its own row.
    let first = send.intrinsicContentSize.width, last = shut.intrinsicContentSize.width, beside = within - first - last - 24, own = beside < 120, free = own ? within : beside
    y += 5; let high = high(answer, free); answer.frame = CGRect(x: 11, y: y, width: free, height: high); empty.isHidden = answer.content.length > 0; empty.frame = CGRect(x: 19, y: y + 6, width: free - 16, height: answer.lineHeight)
    send.frame = CGRect(x: own ? 11 : 11 + free + 12, y: own ? y + high : y, width: first, height: Self.row); shut.frame = CGRect(x: send.frame.maxX + 12, y: send.frame.minY, width: last, height: Self.row); y = max(y + high, shut.frame.maxY) + 6
    if !note.isHidden { note.sizeToFit(); note.frame.origin = CGPoint(x: 11, y: y); y += note.frame.height + 6 }
    frame.size = CGSize(width: wide, height: y)
  }
  func textViewDidChange(_: UITextView) { lay(); groups?.grown = true; groups?.say(id, ["draft": answer.text ?? ""]); groups?.again() }
  func textViewDidBeginEditing(_: UITextView) { edge(); groups?.home.choose() }
  func textViewDidEndEditing(_: UITextView) { edge(); groups?.home.page?.rests() }
}

/// The rendered text of a comment.
final class Said: Sheet { override var aside: Bool { true } }
