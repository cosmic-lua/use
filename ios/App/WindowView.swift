import Host
import UIKit

/// A selection in a window: a part of its text. `jumped` is true if the program selected it, to show it.
struct Held: Equatable {
  var text: String, start: Int, end: Int, jumped = false
  var range: NSRange { NSRange(location: start, length: end - start) }
  var json: [String: Any] { ["text": text, "start": start, "end": end].merging(jumped ? ["jumped": true] : [:]) { $1 } }
}
/// A position in a window: the selection and the visible part. The program stores it, and does not read it.
struct Where: Decodable {
  struct Part: Decodable { var text: String?, start: Int?, end: Int? }
  var held: Part?, top: Double?, follows: Bool?
}

/// A window: a tag, and a body that shows the source of its text or the rendered text.
final class WindowView: UIView, Owner {
  let id: String
  weak var page: Page?
  let body: Body, sheet: Sheet, status: Status, says: Status, handle: Handle
  private(set) lazy var tag_ = Tag(look: body.look, owner: self)
  private let bar = UIView(), under = UIView()
  private var secret: UITextField?

  private(set) var state = Message.State()
  var name = "" { didSet { accessibilityIdentifier = "window \(name)" } }
  var work = "" { didSet { sheet.working(work == "working") } }
  /// The selection.
  private(set) var held: Held?
  /// The line of the tag before it asked for words, and whether the words are a comment, or an answer to the one with the `id`.
  var asking: (line: String, comment: Bool, id: String?)?
  /// The line of the tag before a search, and where the search began.
  var seeking: (line: String, from: Int)?
  /// The number of the last update of the text by the program, and whether another came while the keyboard composed a word.
  private(set) var on: Int?
  private var missed = false
  /// For the text of a console: the number of lines that the change in progress ends, and whether a completion goes on.
  var ends = 0
  private var completing = false
  /// The text when the person pressed the keys that can send it.
  var sent = ""
  /// What the program gives the window: `all` the space, only its `tag`, or nothing. Whether it follows the end of its text, and the position for a text that has not come yet.
  var how: String?, follows = true, before: Where?
  private var shown = false, last = 0.0, telling: Timer?, dark: Timer?, selecting = false
  /// The marks and the matches, as the program sent them.
  private var marking = "", matches: [[Int]] = []
  /// The sections of a text that has not come yet, and its length.
  private var coming: (sections: [Section], units: Int)?

  init(id: String, page: Page) {
    self.id = id; self.page = page
    body = Body(look: page.look); sheet = Sheet(look: page.look); status = Status(look: page.look); says = Status(look: page.look); handle = Handle(look: page.look)
    super.init(frame: .zero)
    body.owner = self; sheet.owner = self; clipsToBounds = true
    for one in [bar, handle, tag_, says, status, body, sheet, under] { addSubview(one) }
    handle.addAction(UIAction { [weak self] _ in if let self { self.choose(); self.page?.write("\(self.id)/ctl", "size") } }, for: .touchUpInside)
    sheet.isHidden = true
    for one in [status, says] { one.follow = { [weak self] piece in self?.follow(piece.link!, open: piece.open) } }
    dress()
  }
  required init?(coder: NSCoder) { fatalError() }

  var active: Bool { page?.current === self }
  /// The source of the text. All positions that the program knows are positions in it.
  var text: String { body.content as String }
  var rendered: Bool { state.rendered }
  /// What the window shows now.
  var view: Reader { rendered ? sheet : body }

  func dress() {
    guard let look = page?.look else { return }
    backgroundColor = look.paper; bar.backgroundColor = look.tag; under.backgroundColor = look.line
    body.look = look; sheet.look = look; tag_.look = look; status.look = look; says.look = look; handle.look = look; setNeedsLayout()
  }

  // MARK: Layout

  private var free: CGFloat { min(status.wide, bounds.width * 0.5) + min(says.wide, bounds.width * 0.45) }
  /// The height of the tag for the present width, with the line under it.
  var barHeight: CGFloat { tag_.height(in: max(bounds.width - free - Handle.wide, 60)) + 1 + foot }
  /// The space at the end of the screen, and the part of it that a tag below the text takes.
  private var floor = 0.0
  private var foot: CGFloat { page?.look.style.tags == "bottom" ? floor : 0 }
  /// The height of the whole text, with the space around it.
  var textHeight: CGFloat { view.textHeight + 28 }
  /// The height that the window has at most: one with the output of a program is not higher than its text.
  var most: CGFloat { how == "tag" ? barHeight : state.fits && how == nil ? barHeight + max(textHeight, 76) + 1 : .infinity }
  /// Takes the width that the window will have, so that the heights are right before the window has its place.
  func widen(_ width: CGFloat) { if bounds.width != width { frame.size = CGSize(width: width, height: max(bounds.height, Strip.lowest)); layoutSubviews() } }
  override func layoutSubviews() {
    super.layoutSubviews()
    let high = barHeight, row = high - 1 - foot, wide = bounds.width, right = min(status.wide, wide * 0.5), middle = min(says.wide, wide * 0.45), below = page?.look.style.tags == "bottom", top = below ? max(bounds.height - high, 0) : 0, line = below ? 1.0 : 0
    bar.frame = CGRect(x: 0, y: top, width: wide, height: high); under.frame = CGRect(x: 0, y: below ? top : high - 1, width: wide, height: 1)
    handle.frame = CGRect(x: 0, y: top + line, width: Handle.wide, height: row); tag_.frame = CGRect(x: Handle.wide, y: top + line, width: max(wide - right - middle - Handle.wide, 60), height: row)
    says.frame = CGRect(x: wide - right - middle, y: top + line, width: max(middle - 8, 0), height: row); status.frame = CGRect(x: wide - right, y: top + line, width: max(right - 8, 0), height: row)
    let gap = secret == nil ? 0 : 54.0, start = below ? 0 : high; secret?.frame = CGRect(x: 16, y: start + 10, width: max(wide - 32, 0), height: 38)
    let place = CGRect(x: 0, y: start + gap, width: wide, height: max(bounds.height - high - gap, 0))
    for one in [body, sheet] where one.frame != place { let was = one.contentOffset; let wide = one.frame.width != place.width; one.frame = place; one.contentOffset = was; if wide { one.renewed() }; one.widened(); if wide { page?.full?.removeFromSuperview() } }
    followEnd()
  }

  /// Leaves `floor` points free below the end of the text. Without `bounces`, a swipe past the end of the text moves the page.
  func rest(_ floor: CGFloat, bounces: Bool) {
    if self.floor != floor { self.floor = floor; setNeedsLayout() }
    let floor = floor - foot
    for one in [body, sheet] { one.contentInset.bottom = 24 + floor; one.verticalScrollIndicatorInsets.bottom = floor; one.bounces = bounces }
  }

  // MARK: The program

  func set(_ text: String, n: Int?) { if waits { return }; on = n; quietly { body.put(text) }; came() }
  func add(_ text: String, n: Int?) { if waits { return }; on = n; quietly { body.replace(NSRange(location: body.content.length, length: 0), with: NSAttributedString(string: text, attributes: body.attributes)) }; came() }
  /// Another text would end the word that the keyboard composes. The program sends the text again after the next change.
  private var waits: Bool { if body.markedTextRange != nil { missed = true; return true }; return false }
  private func came() {
    if let coming { outline(coming.sections, units: coming.units) }
    // The rendered text follows in its own message.
    if rendered { return }
    if let one = held, NSMaxRange(one.range) > body.content.length || body.content.substring(with: one.range) != one.text { held = nil }
    first(); followEnd()
  }
  /// Scrolls a stored window to its previous position when it receives its first text.
  private func first() { if view.content.length > 0 && !shown { shown = true; if let before { restore(before, cursor: false) } } }
  /// Shows the rendered text.
  func draw(_ html: String, _ places: [[Int]]) { sheet.draw(html, source: text, places: places, body.sections); if rendered { first(); followEnd() } }
  /// Changes a text without a change of what the person selected.
  func quietly(_ change: () -> Void) { let was = selecting; selecting = true; change(); selecting = was }
  /// Is called when the rendered text has changed.
  func drawn() {
    if !rendered { return }
    if let one = held, sheet.letters.source(sheet.selectedRange).map({ $0.location != one.start }) ?? true { held = nil }
    mark(marking); found(matches); page?.room()
  }
  func take(_ state: Message.State) {
    let was = self.state; self.state = state
    if was.hidden != state.hidden { ask(state.hidden) }
    if was.rendered != state.rendered {
      let part = held, had = body.isFirstResponder; held = nil; body.isHidden = state.rendered; sheet.isHidden = !state.rendered
      if state.rendered { sheet.outline(body.sections) }
      if had && state.rendered { body.resignFirstResponder() }
      mark(marking); found(matches); if let part, let range = range(part.start, part.end) { hold(range, jumped: part.jumped) }; page?.room()
    }
    followEnd()
  }
  /// Takes the sections of the text that has `units` letters. The keyboard must keep its text while it composes a word, so they wait for its end.
  func outline(_ sections: [Section], units: Int?) {
    guard let units, units == body.content.length, body.markedTextRange == nil else { coming = (sections, units ?? 0); return }
    coming = nil; refold(sections)
  }
  private func refold(_ sections: [Section]) {
    let same = sections == body.sections, at = top
    quietly { body.outline(sections); if rendered && !same { sheet.outline(sections) } }
    // The text can be shorter now.
    if !same { top = at; page?.room() }
  }
  /// Opens the sections that hide the position `at` of the source.
  private func reveal(_ at: Int) {
    if !body.sections.contains(where: { $0.hides(at) }) { return }
    refold(body.sections.map { var one = $0; if one.hides(at) { one.closed = false }; return one }); page?.write("\(id)/ctl", "reveal \(at)")
  }
  func color(_ colors: [String: [Int]]?, units: Int?) {
    guard let colors else { body.colors = Colors(); return }
    if units == body.content.length { body.colors = Colors(colors) }
  }
  /// Shows the marks: texts with an empty line between them. A text can have its position before it: `#120,#140 the text`.
  func mark(_ marks: String) {
    marking = marks; var all: [NSRange] = []
    for mark in marks.replacing(/\n{2,}/, with: "\u{0}").split(separator: "\u{0}") {
      let found = mark.firstMatch(of: /^#(\d+),#(\d+) ([\s\S]*)$/), words = found.map { String($0.3) } ?? String(mark), part = found.flatMap { found in Int(found.1).flatMap { from in Int(found.2).flatMap { range(from, $0) } } }
      if let one = rendered ? sheet.letters.find(part, words) : find(words, part) { all.append(one) }
    }
    view.marks = all.sorted { $0.location < $1.location }
  }
  /// Returns the place of `text` in the source: `part` if it has it, or else the nearest one.
  private func find(_ text: String, _ part: NSRange?) -> NSRange? {
    let all = body.content, near = part?.location ?? 0
    if let part, all.substring(with: part) == text { return part }
    guard !text.isEmpty else { return nil }
    let after = all.range(of: text, range: NSRange(location: near, length: all.length - near)), before = all.range(of: text, options: .backwards, range: NSRange(location: 0, length: min(near + text.utf16.count, all.length)))
    if after.location == NSNotFound || before.location == NSNotFound { let one = after.location == NSNotFound ? before : after; return one.location == NSNotFound ? nil : one }
    return near - before.location < after.location - near ? before : after
  }
  func found(_ ranges: [[Int]]) { matches = ranges; let all = ranges.compactMap { range($0[0], $0[1]) }; view.finds = rendered ? all.compactMap { sheet.letters.shows($0) } : all }
  /// Returns the part of the text from `start` to `end`, if the text has it.
  private func range(_ start: Int, _ end: Int) -> NSRange? { start >= 0 && start <= end && end <= body.content.length ? NSRange(location: start, length: end - start) : nil }

  /// Selects a part of the text and scrolls to it.
  func show(_ start: Int, _ end: Int) {
    guard let range = range(start, end) else { return }
    reveal(start); if rendered && sheet.reveal(range) == nil { return }
    hold(range, jumped: true); view.sight(view.selectedRange)
  }
  /// Selects a part of the source, or nothing if it is empty.
  func hold(_ range: NSRange, jumped: Bool = false) {
    if range.length == 0 { view.lighted = nil }
    quietly {
      if rendered {
        guard range.length > 0, let its = sheet.letters.find(range) else { if range.length == 0 { held = nil; sheet.selectedRange = NSRange(location: NSMaxRange(sheet.selectedRange), length: 0) }; return }
        sheet.selectedRange = its; held = Held(text: sheet.letters.words(its), start: range.location, end: NSMaxRange(range), jumped: jumped); return
      }
      body.selectedRange = range
      held = range.length == 0 ? nil : Held(text: body.content.substring(with: range), start: range.location, end: NSMaxRange(range), jumped: jumped)
    }
    // iOS shows a selection only in the view that has the keys.
    if range.length > 0 { view.lighted = view.isFirstResponder ? nil : view.selectedRange }
  }
  func chosen(_ start: Int, _ end: Int, mine: Bool) {
    // Each tap has an answer. It is ignored if the person has tapped beside the selection since.
    if mine && tapping > 0 { tapping -= 1; if dropped > 0 { dropped -= 1; return } }
    if let range = range(start, end) { reveal(start); hold(range); if range.length > 0 { view.offers() } }
  }
  /// Lights up a change by someone else for a moment: the new words, or the position of a deletion.
  func light(_ start: Int, _ end: Int) {
    guard let part = range(start, end) else { return }; reveal(start)
    let view = view, its = part.length > 0 ? (rendered ? sheet.reveal(part) : part) : nil
    view.lighted = its; if let its { view.sight(its) }; dark?.invalidate()
    dark = .scheduledTimer(withTimeInterval: 2, repeats: false) { [weak view] _ in view?.lighted = nil }
  }

  // MARK: The person

  /// Makes this window active.
  func choose() { page?.choose(self) }
  /// Reports that the person has seen the result of the program.
  func saw() { if work == "done" || work == "error" { tag_.does("seen", "") } }
  func typed() {
    held = nil; body.lighted = nil; if body.markedTextRange == nil { missed = false }
    body.sign()
    // The program opens the section that hides the new words.
    page?.write("\(id)/body", text, lines: ends, at: body.sections.contains { $0.closed } ? NSMaxRange(body.selectedRange) : nil); ends = 0; page?.room()
    if let coming { outline(coming.sections, units: coming.units) }
  }
  /// The cursor has left the text.
  func left() {
    if completing { complete("end") }
    if missed { missed = false; page?.write("\(id)/body", text) }
  }
  /// Selects again what a tap selected, after iOS has removed it. Returns whether there is such a selection, or whether its answer is still to come.
  func keeps() -> Bool {
    if selecting { return false }
    if let held { if !rendered, range(held.start, held.end).map({ body.content.substring(with: $0) }) != held.text { return false }; hold(held.range) }
    return held != nil || waiting
  }
  func selected(_ from: Reader) {
    let range = from.selectedRange; guard !selecting, from === view else { return }
    dropped = tapping
    if from.lighted != nil && dark?.isValid != true { from.lighted = nil }
    if rendered { held = range.length == 0 ? nil : sheet.letters.source(range).map { Held(text: sheet.letters.words(range), start: $0.location, end: NSMaxRange($0)) } }
    else if held?.range != range { held = range.length == 0 ? nil : Held(text: body.content.substring(with: range), start: range.location, end: NSMaxRange(range)) }
  }
  /// Returns the selection for the program, or the cursor of a window that can be edited.
  var dot: [String: Any] { held?.json ?? (rendered ? [:] : { let at = NSMaxRange(body.selectedRange); return ["text": "", "start": at, "end": at] }()) }
  /// Follows the selection, as a click with Cmd does on a Mac.
  func open() { let at = rendered ? sheet.letters.from(sheet.selectedRange.location) : body.selectedRange.location; page?.write("\(id)/ctl", "held \(json(held?.json ?? [:]))\nlook \(at)") }
  /// Returns the address of a link without its escapes, as one line. A web address stays as it is.
  static func address(_ to: String) -> String {
    if to.firstMatch(of: /^(https?|mailto):/) != nil { return to }
    let part = to.firstIndex(of: "#") ?? to.endIndex, path = to[..<part]
    return plain(path.hasPrefix("./") ? String(path.dropFirst(2)) : String(path)) + to[part...]
  }
  private static func plain(_ text: String) -> String { (text.removingPercentEncoding ?? text).replacing(/\s*\n\s*/, with: " ") }
  /// Follows a link, or runs its command.
  func follow(_ to: String, open: String?) {
    choose()
    if to.hasPrefix("!") { return tag_.press(Self.plain(String(to.dropFirst()))) }
    page?.write("\(id)/ctl", "plumb \(open ?? Self.address(to))")
  }
  /// Reports a tap that selects, at a letter of the text in view. `was` is the selection when it began: in a text to edit, iOS can select the word itself at the
  /// second of two quick taps, before this one is known.
  func tap(_ at: Int, _ was: (held: Held?, waits: Bool)) {
    // Until the program answers, it knows the selection better than the view.
    page?.write("\(id)/ctl", (was.waits ? "" : "held \(json(was.held?.json ?? [:]))\n") + "tap \(rendered ? sheet.letters.from(at) : at)"); tapping += 1
  }
  /// Removes the selection `was`, if it is still there, after a tap beside it.
  func drop(_ was: (held: Held?, waits: Bool)) { dropped = tapping; if let held, was.waits || was.held?.range == held.range { hold(NSRange()) } }
  var waiting: Bool { tapping > dropped }
  /// The number of taps without an answer yet, and how many of the next answers are too late.
  private var tapping = 0, dropped = 0
  /// Requests the next larger unit, or the previous one.
  func grow(_ more: Bool) {
    let at = held?.range ?? NSRange(location: rendered ? sheet.letters.from(sheet.selectedRange.location) : body.selectedRange.location, length: 0)
    page?.write("\(id)/ctl", more ? "more \(at.location) \(NSMaxRange(at))" : "less")
  }
  /// Enter in a console. It sends the line at the end, wherever the cursor is in it. A line above goes to the program again, and does not change. Then the
  /// cursor is at the end.
  func enters() {
    let all = body.content, at = NSMaxRange(body.selectedRange), past = all.range(of: "\n", range: NSRange(location: at, length: all.length - at)).location
    body.selectedRange = NSRange(location: all.length, length: 0); completing = false
    if past == NSNotFound { ends = 1; body.insertText("\n") }
    else { page?.write("\(id)/ctl", "again \(json(["line": all.substring(with: all.lineRange(for: NSRange(location: past, length: 0))).trimmingCharacters(in: .newlines)]))") }
    follows = true; top = .greatestFiniteMagnitude
  }
  /// Whether the last line of a console has the text from `at`.
  func isLast(_ at: Int) -> Bool { state.console && body.content.range(of: "\n", range: NSRange(location: at, length: body.content.length - at)).location == NSNotFound }
  /// Completes the word at the cursor in the last line of a console, as Tab does in a tag: the `next` match, or `end`.
  func complete(_ how: String) {
    completing = how == "next"
    // As with typing, the completion replaces selected text.
    if completing && body.selectedRange.length > 0 { body.insertText("") }
    let all = body.content, start = all.range(of: "\n", options: .backwards).location, from = start == NSNotFound ? 0 : start + 1
    page?.write("\(id)/ctl", "complete \(json(["at": max(body.selectedRange.location - from, 0), "how": how, "tag": all.substring(from: from), "body": true]))")
  }
  /// Runs the line at the cursor, or the selection.
  func run() {
    let all = body.content, line = (held?.text ?? (rendered ? "" : all.substring(with: all.lineRange(for: body.selectedRange)))).trimmingCharacters(in: .whitespacesAndNewlines)
    if !line.isEmpty { tag_.does("runs", json(["text": line])) }
  }
  /// Sends the selection, or else the whole text, to the program that reads it. A text that belongs only to the person is emptied at once, so that later
  /// typing is not part of the message. `before` is the text at the time of the shortcut: what the person typed since then stays.
  func send(_ how: String, before: String? = nil) {
    if let one = held { page?.write("\(id)/ctl", "\(how) \(json(["text": one.text, "start": one.start, "end": one.end]))"); return hold(NSRange(location: one.end, length: 0)) }
    let now = text, before = before ?? now, free = state.free && !rendered && !now.isEmpty, more = free && now.hasPrefix(before) ? String(now.dropFirst(before.count)) : ""
    if !more.isEmpty { page?.write("\(id)/body", before) }
    if free { quietly { body.put(more) } }
    page?.write("\(id)/ctl", how)
    if !more.isEmpty { page?.write("\(id)/body", more) }
  }
  /// Makes the tag ready for an answer to the comment `id`.
  func answers(_ id: String) { asking = (asking?.line ?? tag_.line, true, id); tag_.enters("") }
  /// Handles the answer of the program to Enter. `run`: the line runs. `comment`: a comment was added, and `line` returns to the tag. `ask`: the tag waits for
  /// the words of a comment.
  func entered(_ how: String, _ line: String) {
    if how == "ask" { asking = (asking?.line ?? tag_.line, true, asking?.id); return tag_.enters("") }
    asking = nil; tag_.fresh = false
    if how != "comment" { return }
    hold(NSRange(location: held?.end ?? body.selectedRange.location, length: 0)); tag_.enters(line, cursor: false); tag_.resignFirstResponder()
  }
  /// The cursor has left the tag. If the person typed no words, the previous line returns.
  func leftTag() {
    if seeking != nil { tag_.does("find", "end") }
    if let line = asking?.line, tag_.line.isEmpty { asking = nil; tag_.enters(line, cursor: false) }
  }
  /// Writes `Look` in the tag, with the words `given`, the selected words, or those that are there already. The window then shows the matches while the person types.
  func seek(_ given: String? = nil) {
    let here = tag_.isFirstResponder, words: String
    if let given { words = given } else if !here || seeking == nil, let one = held, !one.text.isEmpty, one.text.count < 200, !one.text.contains("\n") { words = one.text.trimmingCharacters(in: .whitespaces) }
    else { words = tag_.line.firstMatch(of: /^Look\s+(.*)$/).map { String($0.1) } ?? "" }
    if !here || seeking == nil { seeking = (seeking?.line ?? asking?.line ?? tag_.line, held?.start ?? (rendered ? sheet.letters.from(sheet.selectedRange.location) : body.selectedRange.location)) }
    asking = nil; tag_.enters("Look \(words)"); seeks()
    tag_.selectedRange = NSRange(location: tag_.content.length - words.utf16.count, length: words.utf16.count)
  }
  /// Searches for the words after `Look`: from the start of the search, or for the `next` match.
  func seeks(_ how: String? = nil) {
    guard let from = seeking?.from else { return }
    guard let words = tag_.line.wholeMatch(of: /Look(?:\s+(.*))?/) else { seeking = nil; return tag_.does("find", "end") }
    tag_.does("find", "\(how ?? String(from)) \(words.1 ?? "")")
  }
  /// Ends the search. The match stays selected.
  func unseek() {
    guard let line = seeking?.line else { return }
    seeking = nil; tag_.enters(line, cursor: false); tag_.does("find", "end"); tag_.resignFirstResponder()
  }

  // MARK: Positions

  /// The first point of the text in sight.
  var top: Double {
    get { view.contentOffset.y }
    // The free space below the end is only for a text that is higher than the window.
    set { let room = view.bounds.height, high = textHeight; view.contentOffset.y = max(0, min(newValue, high <= room + 1 ? 0 : high + view.contentInset.bottom - room)) }
  }
  func scrolled() {
    if page?.full?.superview === self && top != last { page?.full?.removeFromSuperview() }
    if view.isDragging || view.isDecelerating {
      let left = view.contentSize.height - view.bounds.maxY
      if left <= max(60, view.bounds.height / 3) { follows = true } else if top < last { follows = false }
    }
    last = top; telling?.invalidate(); telling = .scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in self?.place() }
  }
  /// Reports the position, which the program stores.
  func place() { page?.write("\(id)/where", json(position)) }
  /// Scrolls to the end if the window follows its text. If text is selected there, the window does not scroll.
  func followEnd() {
    let prints = name.firstMatch(of: /(^|\/)\+[^\/]*$/) != nil
    if follows && prints && held == nil && (!body.isFirstResponder || state.console && body.selectedRange.location == body.content.length) && !(state.fits && rendered) && !view.isTracking { top = .greatestFiniteMagnitude }
  }
  var position: [String: Any] {
    var out: [String: Any] = ["id": id, "name": name, "top": top, "follows": follows]
    if let held { out["held"] = ["text": held.text, "start": held.start, "end": held.end] }
    return out
  }
  /// Goes to such a position.
  func restore(_ place: Where, cursor: Bool = true) {
    if place.follows == false { follows = false }
    if cursor { page?.sees(self); choose() }
    if let part = place.held, let start = part.start, let end = part.end, let range = range(start, end), rendered || body.content.substring(with: range) == part.text { hold(range) }
    if let top = place.top { self.top = top }
  }
  /// Follows the end of the text from now on.
  func latest() { follows = true; followEnd() }
  /// Moves the cursor to the end of the text.
  func write() { reveal(body.content.length); if !rendered { hold(NSRange(location: body.content.length, length: 0)); body.becomeFirstResponder() }; top = .greatestFiniteMagnitude }

  // MARK: Keys

  /// Asks for the key that `hidden` describes: its host, the start of the key, and a prompt. The app keeps the key, and no program receives it.
  private func ask(_ hidden: String) {
    secret?.removeFromSuperview(); secret = nil; setNeedsLayout()
    guard let found = hidden.wholeMatch(of: /(\S+) (\S+) (.*)/), let look = page?.look else { return }
    let field = UITextField(); field.isSecureTextEntry = true; field.font = look.mono; field.textColor = look.text; field.backgroundColor = look.field; field.borderStyle = .roundedRect; field.returnKeyType = .done; field.autocorrectionType = .no; field.autocapitalizationType = .none
    field.attributedPlaceholder = NSAttributedString(string: "\(found.3). The key goes only to \(found.1)", attributes: [.foregroundColor: look.soft]); field.accessibilityIdentifier = "key"
    field.addAction(UIAction { [weak self] _ in self?.given() }, for: .editingDidEndOnExit); field.addAction(UIAction { [weak self] _ in self?.page?.rests() }, for: .editingDidEnd)
    addSubview(field); secret = field
  }
  private func given() {
    guard let secret, let found = state.hidden.wholeMatch(of: /(\S+) (\S+) (.*)/) else { return }
    let key = (secret.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines), host = String(found.1); if key.isEmpty { return }
    secret.text = ""
    guard key.range(of: "^(?:\(found.2))\\S{8,}$", options: .regularExpression) != nil else { secret.placeholder = "This is not a valid key. \(found.3)"; return }
    page?.keep(key, for: host) { [id, weak page] in page?.write("\(id)/ctl", "typed key:\(host)") }
  }
}
