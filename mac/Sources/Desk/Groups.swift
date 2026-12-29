import AppKit
import Host

/// Shows the open comments on a window: the texts of each and a field for an answer as a group under the line of its words, and a sign at the end of that
/// line, which folds the group and opens it. The program holds the comments (static/home/lib/sheet.tl). This is the native form of static/comments.js.
final class Groups {
  private unowned let owner: WindowView
  private var all: [Remark] = [], shown: [String: Group] = [:], late = false
  /// The comments that another closed while the person types an answer.
  private var closed: Set<String> = []
  private struct Seen: Equatable { let wide: CGFloat, dark: Bool, style: Style }
  /// The width and the look for which the groups have their places.
  private var seen: Seen?
  /// The comment whose field gets the cursor as soon as the window has it.
  private var wanted: String?
  /// The group with the cursor that has got a new text. Its field stays in view.
  fileprivate weak var grown: Group?
  /// The space above a group, and below the last one of a line.
  private static let above: CGFloat = 6, below: CGFloat = 10
  init(_ owner: WindowView) { self.owner = owner }

  /// Takes the comments from the program. One that an agent closed stays while the person types an answer to it.
  func set(_ new: [Remark]) {
    if new.isEmpty && all.isEmpty { return }
    let kept = all.filter { one in !new.contains { $0.id == one.id } && shown[one.id]?.unsent == true }
    closed = Set(kept.map(\.id)); all = new + kept.map { var one = $0; one.folded = nil; return one }; again()
  }
  func edited(at: Int, was: Int, now: Int) { for n in all.indices { all[n].edited(at: at, was: was, now: now) } }
  /// Puts the groups at their places again, with the next layout of the window.
  func again() { if all.isEmpty && shown.isEmpty { return }; late = true; owner.needsLayout = true }
  /// The groups and signs that a window shows, for the tests.
  var visible: [Group] { all.compactMap { shown[$0.id] }.filter { $0.sign.superview != nil } }

  /// The place of a comment: a paragraph of the rendered text, or a line of the source.
  private enum Place: Hashable { case part(Int, Int), line(Int), end }
  private func place(_ one: Remark) -> Place? {
    let body = owner.body, view = owner.view; if one.on.lost { return nil }
    if !owner.rendered {
      let past = min(one.on.to, body.content.length), rest = body.content.range(of: "\n", range: NSRange(location: past, length: body.content.length - past)).location
      if rest == NSNotFound { return body.parts.contains { $0.hides(body.content.length) } ? nil : .end }
      return body.parts.contains { $0.hides(rest) } ? nil : .line(rest)
    }
    let sheet = owner.sheet; var at: Int?
    if one.on.picture == true, let box = one.on.to > one.on.from ? owner.pictures.first(where: { $0.range.location == one.on.from })?.box : owner.picture { at = view.letter(at: NSPoint(x: box.midX, y: box.midY)) }
    else if one.on.to <= one.on.from { return sheet.firstPart.map { .part($0, -1) } }
    else { at = sheet.letters.find(one.on.range).map { NSMaxRange($0) - 1 } }
    return at.flatMap(sheet.paragraph).map { .part($0.part, $0.line) }
  }

  /// Makes room for the groups, and puts them and the signs there.
  func place() {
    guard let look = owner.page?.look, !all.isEmpty || !shown.isEmpty else { return }
    // Another width or look moves the lines, also if the texts are the same.
    let view = owner.view, now = Seen(wide: view.bounds.width, dark: look.dark, style: look.style); if !late && now == seen { return }
    let wide = min(view.bounds.width - 2 * look.pad, look.style.number("width", 640)); if wide < 40 { return }
    late = false; seen = now
    for one in all { let its = shown[one.id] ?? Group(self, one, look); shown[one.id] = its; its.fill(one, look, wide: wide, closed: closed.contains(one.id)) }
    for (id, one) in shown where !all.contains(where: { $0.id == id }) { one.leave(); shown[id] = nil }
    // The comments of each line, in the order of their words.
    var lines: [Place: [Group]] = [:]
    for one in all.sorted(by: { $0.on.from < $1.on.from }) { if let at = place(one) { lines[at, default: []].append(shown[one.id]!) } else { shown[one.id]!.leave() } }
    let high = lines.mapValues { all in all.contains { !$0.folded } ? all.reduce(Self.below) { $0 + ($1.folded ? 0 : $1.frame.height + Self.above) } : 0 }
    var parts: [Int: [Int: Double]] = [:], rooms: [Int: CGFloat] = [:], foot: CGFloat = 0
    for (at, high) in high where high > 0 { switch at { case .part(let n, let k): parts[n, default: [:]][k] = Double(high / look.size); case .line(let end): rooms[end] = high; case .end: foot = high } }
    let top = owner.top
    if owner.rendered { owner.sheet.space(parts) } else { owner.body.make(rooms: rooms, foot: foot) }
    late = false
    for (at, its) in lines { put(its, at, view, look) }
    if owner.top != top { owner.top = top }
    if let one = grown, one.superview != nil {
      let foot = one.answer.convert(one.answer.bounds, to: view).maxY, past = owner.seen.maxY; if foot > past { owner.top += Double(foot - past + Self.below) }
    }
    grown = nil
    if let wanted, let one = shown[wanted], !one.folded, one.superview != nil { self.wanted = nil; focus(one) }
  }
  /// Puts the signs at the end of a line, and the open groups below it.
  private func put(_ all: [Group], _ at: Place, _ view: Reader, _ look: Look) {
    let manager = view.layoutManager!, origin = view.textContainerOrigin, length = view.content.length; var x = look.pad, middle = origin.y + view.lineHeight / 2, y = origin.y + view.lineHeight
    func line(_ last: Int, free: Int?) {
      let glyph = manager.glyphIndexForCharacter(at: last), used = manager.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
      // The line break has no width.
      let words = last > 0 && view.content.character(at: last) == 10 && view.line(last).location < last ? view.boxes(NSRange(location: last - 1, length: 1)).last : view.content.character(at: last) == 10 ? nil : view.boxes(NSRange(location: last, length: 1)).last
      x = words?.maxX ?? origin.x + manager.location(forGlyphAt: glyph).x; y = origin.y + (free.map { manager.lineFragmentRect(forGlyphAt: manager.glyphIndexForCharacter(at: $0), effectiveRange: nil).minY } ?? used.maxY)
      middle = words?.midY ?? origin.y + used.midY
      // The sign of a heading that folds its section stands there too.
      if view.signs.contains(where: { $0.after == last - 1 || $0.after == last }) { x += 22 }
    }
    switch at {
    case .part(let n, let k): guard let ends = owner.sheet.ends(n, k) else { return }; line(ends.last, free: ends.free)
    case .line(let end): line(end, free: nil)
    case .end:
      if length > 0, view.content.character(at: length - 1) != 10 { line(length - 1, free: nil) } else { y = origin.y + view.textHeight - view.foot; middle = y - view.lineHeight / 2 }
    }
    y += Self.above
    for one in all {
      if one.sign.superview !== view { view.addSubview(one.sign) }
      let wide = one.sign.wide, tall = look.mono.pointSize * 1.4
      one.sign.frame = NSRect(x: min(x + 6, view.bounds.width - wide), y: (middle - tall / 2).rounded(), width: wide, height: tall); x += wide + 4
      if one.folded { one.removeFromSuperview(); continue }
      if one.superview !== view { view.addSubview(one) }
      one.setFrameOrigin(NSPoint(x: look.pad, y: y.rounded())); y += one.frame.height + Self.above
    }
  }

  func say(_ id: String, _ what: [String: Any]) { owner.page?.write("\(owner.id)/ctl", "comment \(json(what.merging(["id": id]) { $1 }))") }
  func choose() { owner.choose() }
  func leave() { owner.window?.makeFirstResponder(owner.view) }
  var home: WindowView { owner }
  /// Puts the cursor in the field of the comment `id`.
  func open(_ id: String) { if let one = shown[id], !one.folded, one.superview != nil { focus(one) } else { wanted = id; again() } }
  private func focus(_ one: Group) {
    owner.window?.makeFirstResponder(one.answer); let seen = owner.seen
    if one.frame.maxY > seen.maxY { owner.top += Double(min(one.frame.maxY - seen.maxY + Self.below, one.frame.minY - seen.minY - 40)) } else if one.frame.minY < seen.minY { owner.top += Double(one.frame.minY - seen.minY - 40) }
  }
}

/// The texts of a comment, a field for an answer, and the words `Answer` and `Close`.
final class Group: Plain {
  private weak var groups: Groups?
  private let id: String
  let sign = Press(), answer: Answer
  private let send = Press(), shut = Press(), note = NSTextField(labelWithString: "closed meanwhile")
  private var its: Remark, look: Look, texts: [(who: NSTextField, text: Said)] = [], lines: [CGFloat] = []
  /// The words that the program does not have yet, and whether the comment closes with them.
  private var sent: String?, closes = false, wide: CGFloat = 0, closed = false
  var folded: Bool { its.folded == true }

  init(_ groups: Groups, _ one: Remark, _ look: Look) {
    self.groups = groups; id = one.id; its = one; self.look = look; answer = Answer(look: look); its.says = []
    super.init(frame: .zero); setAccessibilityElement(true); setAccessibilityRole(.group); setAccessibilityLabel("Comment")
    for one in [answer, send, shut, note] { addSubview(one) }
    sign.does = { [weak self] event in if let self { self.groups?.say(self.id, ["folded": !self.folded].merging(event?.modifierFlags.contains(.option) == true ? ["all": true] : [:]) { $1 }) } }
    send.does = { [weak self] _ in self?.reply() }; shut.does = { [weak self] _ in self?.reply(closes: true) }
    answer.enters = { [weak self] in self?.reply() }; answer.leaves = { [weak groups] in groups?.leave() }; answer.comes = { [weak groups] in groups?.choose() }; answer.grows = { [weak self, weak groups] in self?.lay(); groups?.again() }
  }
  required init?(coder: NSCoder) { fatalError() }
  private var words: String { answer.string.trimmingCharacters(in: .whitespacesAndNewlines) }
  /// Whether the field has words that the person did not close the comment with.
  var unsent: Bool { !words.isEmpty && !(closes && words == sent) }
  func leave() { sign.removeFromSuperview(); removeFromSuperview() }

  /// Adds what the person typed as an answer, and closes the comment if `closes` is true. The words stay in the field until they are in the comment.
  private func reply(closes: Bool = false) {
    let words = words; if words.isEmpty && !closes { window?.makeFirstResponder(answer); return }
    var what: [String: Any] = ["words": words]; if closes { what["closed"] = true } else if closed { what["closed"] = false }
    groups?.say(id, what); sent = words; self.closes = closes
    if closes { groups?.leave() }
  }

  private static let time: DateFormatter = { let one = DateFormatter(); one.dateStyle = .medium; one.timeStyle = .short; return one }()
  private static func time(_ at: String) -> String {
    let whole = ISO8601DateFormatter(), part = ISO8601DateFormatter(); part.formatOptions.insert(.withFractionalSeconds)
    return (whole.date(from: at) ?? part.date(from: at)).map(time.string) ?? at
  }
  /// Shows the present texts of the comment.
  func fill(_ one: Remark, _ look: Look, wide: CGFloat, closed: Bool) {
    let other = one.says != its.says, dress = look.style != self.look.style || look.dark != self.look.dark || texts.isEmpty; its = one; self.look = look; self.closed = closed
    sign.side = 3; sign.round = look.round; sign.turned = look.paper; sign.alphaValue = one.pale == true ? 0.5 : 1
    sign.set("\(folded ? "▸" : "▾")\(one.says.count)", look.mono, look.link); sign.name = "Comment: \(one.says.first?.text ?? "")"; sign.toolTip = one.says.first?.text
    if dress { color = nil; answer.look = look; send.set("Answer", look.mono, look.link); shut.set("Close", look.mono, look.link); send.name = "Answer"; shut.name = "Close"; note.font = look.mono; note.textColor = look.soft; needsDisplay = true }
    note.isHidden = !closed
    // The field stays in view below a new text.
    if other, window?.firstResponder === answer { groups?.grown = self }
    if other || dress {
      if let sent, one.says.contains(where: { $0.by == nil && $0.text == sent }) {
        let now = answer.string.drop { $0.isWhitespace }; if now.hasPrefix(sent) { answer.string = String(now.dropFirst(sent.count).drop { $0.isWhitespace }); answer.undoes.removeAllActions() }; self.sent = nil
      }
      texts.forEach { $0.who.removeFromSuperview(); $0.text.removeFromSuperview() }
      texts = one.says.map { said in
        let who = NSTextField(labelWithString: ""), line = NSMutableAttributedString(string: said.by ?? "you", attributes: [.font: look.face(look.mono.pointSize, bold: true, mono: true), .foregroundColor: look.ink])
        line.append(NSAttributedString(string: " \(Self.time(said.at))", attributes: [.font: look.mono, .foregroundColor: look.soft])); who.attributedStringValue = line; who.lineBreakMode = .byTruncatingTail
        let text = Said(look: look); text.owner = groups?.home; text.draw(said.html, source: said.text); addSubview(who); addSubview(text); return (who, text)
      }
    }
    if other || dress || wide != self.wide { self.wide = wide; lay() }
  }
  private func lay() {
    let within = wide - 26, tall = look.mono.pointSize * 1.4; var y: CGFloat = 9; lines = []
    for (n, one) in texts.enumerated() {
      if n > 0 { y += 8; lines.append(y); y += 9 }
      one.who.frame = NSRect(x: 11, y: y, width: within + 4, height: tall); y += tall + 4
      one.text.setFrameSize(NSSize(width: within, height: 10)); let high = one.text.textHeight; one.text.frame = NSRect(x: 13, y: y, width: within, height: high); y += high
    }
    y += 8; answer.setFrameSize(NSSize(width: within, height: 10)); let high = answer.textHeight + 14; answer.frame = NSRect(x: 13, y: y, width: within, height: high); y += high + 6
    let row = (look.mono.pointSize * 1.5).rounded(); send.frame = NSRect(x: 13, y: y, width: send.wide, height: row); shut.frame = NSRect(x: send.frame.maxX + 14, y: y, width: shut.wide, height: row)
    note.sizeToFit(); note.setFrameOrigin(NSPoint(x: 13 + within - note.frame.width, y: y + (row - note.frame.height) / 2)); y += row + 9
    setFrameSize(NSSize(width: wide, height: y)); needsDisplay = true
  }
  override func draw(_ dirty: NSRect) {
    let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: look.round, yRadius: look.round)
    look.tag.setFill(); edge.fill(); look.line.setStroke(); edge.stroke(); look.line.setFill()
    for y in lines { NSRect(x: 13, y: y, width: wide - 26, height: 1).fill() }
  }
  // What the person does in a group is not for the text around it.
  override func mouseDown(with event: NSEvent) { groups?.choose() }
  override func mouseDragged(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {}
  override func resetCursorRects() { addCursorRect(bounds, cursor: .arrow) }
  /// The texts, for the tests: who wrote each, and its words.
  var said: [String] { zip(its.says, texts).map { "\($0.by ?? "you"): \($1.text.content.trimmingCharacters(in: .whitespacesAndNewlines))" } }
  func press(_ what: String) { switch what { case "Answer": send.does(nil); case "Close": shut.does(nil); default: sign.does(nil) } }
}

/// The rendered text of a comment.
final class Said: Sheet { override var aside: Bool { true } }

/// The field for an answer. It is as high as its words.
final class Answer: Text {
  var enters: () -> Void = {}, leaves: () -> Void = {}, comes: () -> Void = {}, grows: () -> Void = {}
  let undoes = UndoManager()
  /// Does `Undo` or `Redo`. The other shortcuts are not for this field.
  func undo(_ does: String) -> Bool { if does == "Undo" { undoes.undo() } else if does == "Redo" { undoes.redo() } else { return false }; return true }
  override init(look: Look) { super.init(look: look); allowsUndo = true; setAccessibilityLabel("Answer"); dressed() }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }
  override var undoManager: UndoManager? { undoes }
  override var lineHeight: CGFloat { look.size * 1.45 }
  override var baseFont: NSFont { look.sans }
  override var attributes: [NSAttributedString.Key: Any] { [.font: look.sans, .foregroundColor: look.text] }
  override func dressed() { super.dressed(); font = look.sans; typingAttributes = attributes; textContainerInset = NSSize(width: 9, height: 7) }
  override func drawBackground(in rect: NSRect) {
    let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: look.round, yRadius: look.round)
    look.field.setFill(); edge.fill(); (window?.firstResponder === self ? look.link : look.line).setStroke(); edge.stroke()
    if content.length == 0 { NSAttributedString(string: "Answer", attributes: [.font: look.sans, .foregroundColor: look.soft]).draw(with: NSRect(x: 9, y: 7 + base, width: 0, height: 0), options: []) }
    super.drawBackground(in: rect)
  }
  override func didChangeText() { super.didChangeText(); needsDisplay = true; grows() }
  override func becomeFirstResponder() -> Bool { let did = super.becomeFirstResponder(); if did { comes(); needsDisplay = true }; return did }
  override func resignFirstResponder() -> Bool { let did = super.resignFirstResponder(); if did { needsDisplay = true }; return did }
  override func doCommand(by selector: Selector) {
    switch selector {
    case #selector(insertNewline(_:)): if NSApp.currentEvent?.type == .keyDown, NSApp.currentEvent?.modifierFlags.contains(.shift) == true { insertText("\n", replacementRange: selectedRange()) } else { enters() }
    case #selector(cancelOperation(_:)): leaves()
    default: super.doCommand(by: selector)
    }
  }
  override func paste(_ sender: Any?) { pasteAsPlainText(sender) }
}
