import AppKit
import Host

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
final class WindowView: Plain, Owner {
  let id: String
  weak var page: Page?
  let body: Body, sheet: Sheet, scroll = NSScrollView(), says: Status, status: Status, handle: Handle, wave = Wave(), orbit = Orbit()
  private(set) lazy var tag_ = Tag(look: body.look, owner: self)
  /// The marks that are drawn on the text.
  private(set) lazy var ink = Ink(self)
  /// The comments on the text.
  private(set) lazy var groups = Groups(self)
  let bar = Plain()
  private let under = Plain()
  private var secret: NSSecureTextField?

  private(set) var state = Message.State()
  var name = ""
  var work = "" { didSet { sheet.working(work == "working"); if orbit.isHidden != (work != "working") { orbit.isHidden = work != "working"; needsLayout = true } } }
  /// The selection, and the last one that the program made after a press.
  /// Whether the last cursor in this window was in its text, and not in its tag.
  var inText = false
  private(set) var held: Held? { didSet { told() } }
  var whole: NSRange?
  /// The line of the tag before it asked for words, and whether the words are a comment. The line before a search, and the position at which the search starts.
  var asking: (line: String, comment: Bool)? { didSet { told() } }
  var seeking: (line: String, from: Int)?
  /// The number of the last update of the text by the program, and whether another came while an input method composed a word.
  private(set) var on: Int?
  private var missed = false
  /// For the text of a console: the number of lines that the change in progress ends, whether a completion goes on, and whether the cursor waits for it.
  var ends = 0
  private var completing = false, placed = false
  /// The text when the person pressed the keys that can send it.
  var sent = ""
  /// The letters that wait until the text can be edited.
  private var letters: String?
  /// Whether the person set the height of the window, whether it follows the end of its text, and the position for a text that has not come yet.
  var sized = false, how: String?, follows = true, before: Where?
  private var shown = false, last = 0.0, growing = false, pressing = false, looked: NSPoint?, telling: Timer?, dark: Timer?, selecting = false, placing = false
  /// Whether the window listens. The end of the last words that were spoken.
  var listens = false, ended: Int?
  /// The marks and the matches, as the program sent them.
  private var marking = "", matches: [[Int]] = []
  /// The sections of a text that has not come yet, and its length.
  private var coming: (sections: [Section], units: Int)?

  init(id: String, page: Page) {
    self.id = id; self.page = page
    body = Body(look: page.look); sheet = Sheet(look: page.look); says = Status(look: page.look); status = Status(look: page.look); handle = Handle(look: page.look)
    super.init(frame: .zero)
    body.owner = self; sheet.owner = self
    scroll.documentView = body; scroll.hasVerticalScroller = true; scroll.drawsBackground = false; scroll.automaticallyAdjustsContentInsets = false; scroll.autohidesScrollers = true; body.autoresizingMask = .width; sheet.autoresizingMask = .width
    scroll.contentView.postsBoundsChangedNotifications = true
    NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
    for one in [scroll, ink, bar, wave, handle, tag_, orbit, says, status, under] { addSubview(one) }
    wave.isHidden = true; orbit.isHidden = true
    // A tag with several rows can be higher than a small window.
    clipsToBounds = true
    status.follow = { [weak self] piece, _ in self?.follow(piece.link!, open: piece.open) }
    handle.pressed = { [weak self] event in if let self { self.page?.drag(self.id, event) } }
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    registerForDraggedTypes([.fileURL, .png, .tiff]); dress()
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
    color = look.paper; bar.color = look.tag; under.color = look.line
    body.look = look; sheet.look = look; tag_.look = look; says.look = look; status.look = look; handle.look = look; orbit.dress(look, behind: look.tag, side: (look.mono.pointSize * 1.15).rounded()); wave.ink = look.tag.blended(withFraction: 0.45, of: look.link) ?? look.link; ink.again()
    needsLayout = true
  }

  // MARK: Layout

  /// The widths of the status and of the state of the program. If the words of the tag need the room, the state gets less, down to five letters.
  private var widths: (status: CGFloat, says: CGFloat, orbit: CGFloat) {
    // During speech, the status gets more space, so that the buttons after it stay in view.
    let right = min(status.wide, listens ? max(bounds.width - 86, 0) : bounds.width * 0.5), want = min(says.wide, bounds.width * 0.45), sign = orbit.isHidden ? 0 : orbit.side + 7; if want == 0 { return (right, 0, sign) }
    return (right, max(min(want, bounds.width - 12 - handle.wide - right - sign - tag_.wide), min(want, 5 * (page?.look.mono.pointSize ?? 14) + 12)), sign)
  }
  private var free: CGFloat { let its = widths; return its.status + its.says + its.orbit }
  /// The height of the tag for the present width, with the line under it.
  var barHeight: CGFloat { tag_.height(in: max(bounds.width - 12 - handle.wide - free, 60)) + 1 }
  /// The height of a tag with one row. The rows below the first one lie over the text, which does not move when they come and go.
  private var oneRow: CGFloat { (page?.look.tall ?? 0) + 13 }
  /// The height of the text that the tag covers, at the top and at the bottom. The person can scroll that much further.
  private var over: (top: CGFloat, bottom: CGFloat) = (0, 0)
  /// Whether the cursor has left the tag since the last layout.
  private var left_ = false
  /// The height of the whole text, with the space around it.
  var textHeight: CGFloat { view.textHeight + 28 }
  /// The height that the window has at most: one with the output of a program is not higher than its text, and one of which only the tag shows is not higher
  /// than that.
  var most: CGFloat {
    let high = tag_.isFocused ? oneRow : barHeight
    return how == "tag" ? high : state.fits && !sized && how != "all" ? high + max(textHeight, 76) + 1 : .infinity
  }
  /// Takes the width that the window will have, so that the heights are right before the window has its place.
  func widen(_ width: CGFloat) { if bounds.width != width { setFrameSize(NSSize(width: width, height: max(bounds.height, Strip.lowest))); layout() } }
  /// Lays the parts out again if the tag has another height than before.
  func fit() { if bar.frame.height != barHeight { needsLayout = true } }
  override func layout() {
    super.layout()
    guard let look = page?.look else { return }
    let high = barHeight, wide = bounds.width, (right, middle, sign) = widths, below = look.style.tags == "bottom"
    let top = below ? bounds.height - high : 0
    bar.frame = NSRect(x: 0, y: top, width: wide, height: high); under.frame = NSRect(x: 0, y: below ? top : top + high - 1, width: wide, height: 1)
    handle.frame = NSRect(x: 12, y: top + 6 + ((look.tall - 14) / 2).rounded(), width: handle.wide, height: 14)
    tag_.setFrameOrigin(NSPoint(x: 12 + handle.wide, y: top)); status.frame = NSRect(x: wide - right, y: top, width: right, height: high - 1); if sign > 0 { orbit.frame = NSRect(x: wide - right - middle - sign, y: top + 6 + (look.mono.pointSize * 0.175).rounded(), width: orbit.side, height: orbit.side) }; says.frame = NSRect(x: wide - right - middle, y: top, width: middle, height: high - 1)
    // The dots of the wave are in the free space above the words of the tag.
    wave.frame = NSRect(x: 0, y: top, width: wide, height: Wave.high)
    // The field for a secret stands below the whole tag, and the text below that.
    let base = secret == nil ? oneRow : high + 48, more: CGFloat = secret == nil ? max(high - oneRow, 0) : 0, over: (top: CGFloat, bottom: CGFloat) = below ? (top: 0, bottom: more) : (top: more, bottom: 0); secret?.frame = NSRect(x: look.pad, y: (below ? 0 : high) + 14, width: max(wide - 2 * look.pad, 0), height: 28)
    let place = NSRect(x: 0, y: below ? 0 : base, width: wide, height: max(bounds.height - base, 0))
    // At the start of a text, it stays in sight below the tag, but not before the person has left the tag.
    let start = !tag_.isFocused && (self.top <= -Double(self.over.top) || left_ && self.top <= 0), another = scroll.frame != place; left_ = false
    if another || over != self.over || start && self.top != -Double(over.top) {
      // AppKit scrolls to the cursor when the width of a text changes. The text stays where it was.
      let was = self.top; placing = true
      self.over = over; scroll.contentInsets = NSEdgeInsets(top: over.top, left: 0, bottom: over.bottom, right: 0)
      scroll.frame = place; body.minSize = NSSize(width: 0, height: scroll.contentSize.height); sheet.minSize = body.minSize; self.top = start ? -Double(over.top) : was
      placing = false; last = self.top; if another { followEnd() }
    }
    groups.place()
    ink.frame = convert(scroll.contentView.bounds, from: scroll.contentView); ink.again()
  }

  // MARK: The program

  func set(_ text: String, n: Int?) {
    if waits { return }
    on = n; selecting = true; body.put(text); selecting = false
    came()
  }
  func add(_ text: String, n: Int?) {
    if waits { return }
    on = n; selecting = true; body.replace(NSRange(location: body.content.length, length: 0), with: text); selecting = false
    came()
  }
  /// Another text would end the word that an input method composes. The program sends the text again after the next change.
  private var waits: Bool { if body.hasMarkedText() { missed = true; return true }; return false }
  /// The input method has ended its word.
  func composed() { if missed && !body.hasMarkedText() { missed = false; page?.write("\(id)/body", text) } }
  private func came() {
    if let coming { outline(coming.sections, units: coming.units) }
    // The rendered text follows in its own message.
    ink.again(); groups.again(); if rendered { return }
    if let one = held, NSMaxRange(one.range) > body.content.length || body.content.substring(with: one.range) != one.text { held = nil }
    first(); followEnd()
  }
  /// Scrolls a stored window to its previous position when it receives its first text.
  private func first() { if view.content.length > 0 && !shown { shown = true; if let before { restore(before, cursor: false) } } }
  /// Shows the rendered text.
  func draw(_ html: String, _ places: [[Int]]) { sheet.draw(html, source: text, places: places, body.sections); if rendered { first(); followEnd() } }
  /// Changes a text without a change of what the person selected.
  func quietly(_ change: () -> Void) { let was = selecting; selecting = true; change(); selecting = was }
  /// Takes the sections of the text that has `units` letters. An input method must keep its text while it composes a word, so they wait for its end.
  func outline(_ sections: [Section], units: Int?) {
    guard let units, units == body.content.length, !body.hasMarkedText() else { coming = (sections, units ?? 0); return }
    coming = nil; refold(sections)
  }
  private func refold(_ sections: [Section]) {
    let same = sections == body.sections, at = top
    quietly { body.outline(sections); if rendered && !same { sheet.outline(sections) } }
    // The text can be shorter now.
    if !same { top = at; groups.again(); page?.room() }
  }
  /// Opens the sections that hide the position `at` of the source.
  private func reveal(_ at: Int) {
    if !body.sections.contains(where: { $0.hides(at) }) { return }
    refold(body.sections.map { var one = $0; if one.hides(at) { one.closed = false }; return one }); page?.write("\(id)/ctl", "reveal \(at)")
  }
  /// Is called when the rendered text has changed.
  func drawn() {
    ink.again(); groups.again(); page?.full.stand()
    if !rendered { return }
    if let one = held {
      let range = sheet.selectedRange(), its = sheet.letters.source(range)
      held = its.flatMap { sheet.letters.words(range) == one.text ? Held(text: one.text, start: $0.location, end: NSMaxRange($0), jumped: one.jumped) : nil }
      if held == nil { hold(NSRange(location: one.end, length: 0)) }
    }
    mark(marking); found(matches); page?.room()
  }
  func take(_ state: Message.State) {
    let was = self.state; self.state = state
    if was.hidden != state.hidden { ask(state.hidden) }
    if was.rendered != state.rendered { turned() }
    told(); followEnd()
    if !state.rendered, let typed = letters {
      letters = nil; let all = body.content, gap = all.length == 0 || text.hasSuffix("\n\n") ? "" : text.hasSuffix("\n") ? "\n" : "\n\n"
      window?.makeFirstResponder(body); body.insertText(gap + typed, replacementRange: NSRange(location: all.length, length: 0)); body.scrollToEndOfDocument(nil)
    }
  }
  /// Shows the source in place of the rendered text, or the other way round.
  private func turned() {
    let had = window?.firstResponder === body || window?.firstResponder === sheet
    let part = held; held = nil; placing = true; view.setFrameSize(NSSize(width: scroll.contentSize.width, height: view.frame.height)); scroll.documentView = view; placing = false; if rendered { sheet.outline(body.sections) }; groups.again()
    mark(marking); found(matches); if had { window?.makeFirstResponder(view) }
    // The same part of the source stays selected.
    if let part, let range = range(part.start, part.end) { hold(range, jumped: part.jumped) }
    ink.again(); page?.room()
  }
  func color(_ colors: [String: [Int]]?, units: Int?) {
    guard let colors else { body.colors = Colors(); return }
    if units == body.content.length { body.colors = Colors(colors) }
  }
  /// Shows the marks: texts with an empty line between them. A text can have its position before it: `#120,#140 the text`.
  func mark(_ marks: String) {
    marking = marks; var all: [NSRange] = []
    for mark in marks.replacing(/\n{2,}/, with: "\u{0}").split(separator: "\u{0}") {
      if let found = mark.firstMatch(of: /^#(\d+),#(\d+) ([\s\S]*)$/), let start = Int(found.1), let end = Int(found.2), let one = find(String(found.3), start, end) { all.append(one) }
      else if let one = find(String(mark), nil, nil) { all.append(one) }
    }
    view.marks = all.sorted { $0.location < $1.location }
  }
  /// Returns the range in the view that shows `start` to `end` of the source if it has `text`, or else the nearest one that does.
  private func find(_ text: String, _ start: Int?, _ end: Int?) -> NSRange? {
    if rendered { return sheet.letters.find(start.flatMap { from in end.flatMap { range(from, $0) } }, text) }
    let all = body.content, near = min(start ?? 0, all.length)
    if let start, let end, start <= end, end <= all.length, all.substring(with: NSRange(location: start, length: end - start)) == text { return NSRange(location: start, length: end - start) }
    guard !text.isEmpty else { return nil }
    let after = all.range(of: text, range: NSRange(location: near, length: all.length - near)), before = all.range(of: text, options: .backwards, range: NSRange(location: 0, length: near))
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
    hold(range, jumped: true); view.sight(view.selectedRange())
  }
  /// The place for the pointer: on the first letter of the selection, or if that is not in sight, at the start of the text in sight.
  var spot: NSPoint {
    let seen = seen, at = view.selectedRange().location
    let box = view.boxes(NSRange(location: at, length: at < view.content.length ? 1 : 0)).first { seen.contains(NSPoint(x: $0.midX, y: $0.midY)) }
    let start = NSPoint(x: seen.minX + body.look.pad + 4, y: seen.minY + min(10 + body.look.high, seen.height / 2))
    let point = box.map { NSPoint(x: $0.minX + 4, y: $0.maxY - 4) } ?? start
    return view.convert(point, to: nil)
  }
  /// Selects a part of the source, or nothing if it is empty.
  func hold(_ range: NSRange, jumped: Bool = false) {
    selecting = true; defer { selecting = false }
    if rendered {
      guard range.length > 0, let its = sheet.letters.find(range) else { if range.length == 0 { held = nil; sheet.setSelectedRange(NSRange(location: NSMaxRange(sheet.selectedRange()), length: 0)) }; return }
      sheet.setSelectedRange(its); held = Held(text: sheet.letters.words(its), start: range.location, end: NSMaxRange(range), jumped: jumped); return
    }
    body.setSelectedRange(range)
    held = range.length == 0 ? nil : Held(text: body.content.substring(with: range), start: range.location, end: NSMaxRange(range), jumped: jumped)
  }
  /// Applies a selection from the program. The answer to a press is ignored if the person did something else since.
  func chosen(_ start: Int, _ end: Int, mine: Bool) {
    guard !mine || pressing || growing, let range = range(start, end) else { return }
    growing = false; whole = range; reveal(start)
    if !tag_.isFocused { window?.makeFirstResponder(view) }
    hold(range)
  }
  /// The selection stays on its words while the person types a comment on them. `length` letters replace the part `range` of the source.
  func shift(_ range: NSRange, _ length: Int) {
    guard asking != nil, !rendered, let one = held else { return }
    let (from, to) = moved((one.start, one.end), at: range.location, was: range.length, now: length); held = Held(text: one.text, start: from, end: to, jumped: one.jumped)
  }
  /// Lights up a change by someone else for a moment: the new words, or a line at the position of a deletion.
  func light(_ start: Int, _ end: Int) {
    if range(start, end) == nil { return }; reveal(start)
    let all = body.content, space = CharacterSet.whitespacesAndNewlines, word = { (n: Int) in UnicodeScalar(all.character(at: n)).map { !space.contains($0) } ?? true }
    var from = start, to = end
    if from < to {
      while from > 0 && word(from - 1) && word(from) { from -= 1 }
      while to < all.length && word(to) && word(to - 1) { to += 1 }
    }
    if asking == nil { hold(NSRange(location: end, length: 0)) }; let view = view, its = from < to ? NSRange(location: from, length: to - from) : nil
    view.lighted = rendered ? its.flatMap { sheet.reveal($0) } : its
    // A rendered text shows a deletion at the next letter that it has.
    let next = rendered ? sheet.letters.shows(NSRange(location: start, length: all.length - start))?.location ?? max(sheet.content.length - 1, 0) : start
    view.gone = from < to ? nil : next; view.sight(view.lighted ?? NSRange(location: next, length: 0)); dark?.invalidate()
    dark = .scheduledTimer(withTimeInterval: 2, repeats: false) { [weak view] _ in view?.lighted = nil; view?.gone = nil }
  }

  // MARK: The person

  /// If the person types during speech, they continue without it.
  func types() { if let talk = page?.talk, talk.hears(self) { talk.quit() } }
  /// Makes this window active.
  func choose() { page?.choose(self) }
  /// Reports that the person has seen the result of the program.
  func saw() { if work == "done" || work == "error" { tag_.does("seen", "") } }
  func typed() {
    held = nil; body.lighted = nil; pressing = false
    if !body.hasMarkedText() { missed = false }
    body.sign(); groups.again()
    // The program opens the section that hides the new words.
    page?.write("\(id)/body", text, lines: ends, at: body.sections.contains { $0.closed } ? NSMaxRange(body.selectedRange()) : nil); ends = 0; page?.room()
    if let coming { outline(coming.sections, units: coming.units) }
  }
  func selected(_ from: Reader, _ range: NSRange) {
    guard !selecting, from === view else { return }
    if rendered { held = range.length == 0 ? nil : sheet.letters.source(range).map { Held(text: sheet.letters.words(range), start: $0.location, end: NSMaxRange($0)) } }
    else if held?.range != range { held = range.length == 0 ? nil : Held(text: body.content.substring(with: range), start: range.location, end: NSMaxRange(range)) }
    pressing = false
  }
  /// Asks the program for the selection of a press.
  func pressed(_ command: String) { page?.write("\(id)/ctl", command); pressing = true }
  /// Returns the selection for the program, or the cursor of a window that can be edited, and the selected mark.
  var dot: [String: Any] {
    let at = NSMaxRange(body.selectedRange()), dot: [String: Any] = held?.json ?? (rendered ? [:] : ["text": "", "start": at, "end": at])
    return dot.merging(ink.chosen.map { ["mark": $0] } ?? [:]) { $1 }
  }
  /// Follows the word at a position, or the selection if it contains the position. Reports `again` if the pointer has not moved since the last time.
  func look(_ at: Int, _ event: NSEvent) {
    page?.hand.asks()
    let point = event.locationInWindow, again = page?.hand.came != true && looked.map { hypot($0.x - point.x, $0.y - point.y) < 4 } == true; looked = point
    page?.write("\(id)/ctl", "held \(json(held?.json ?? [:]))\nlook \(at)\(again ? " again" : "")")
  }
  /// Returns the address of a link without its escapes, as one line. A web address stays as it is.
  static func address(_ to: String) -> String {
    if to.firstMatch(of: /^(https?|mailto):/) != nil { return to }
    let part = to.firstIndex(of: "#") ?? to.endIndex, path = to[..<part]
    return plain(path.hasPrefix("./") ? String(path.dropFirst(2)) : String(path)) + to[part...]
  }
  private static func plain(_ text: String) -> String { (text.removingPercentEncoding ?? text).replacing(/\s*\n\s*/, with: " ") }
  /// Follows a link, or runs its command.
  func follow(_ to: String, open: String?) {
    if to.hasPrefix("!") { let what = Self.plain(String(to.dropFirst())); page?.hand.asks((id, what)); return tag_.press(what) }
    page?.hand.asks()
    page?.write("\(id)/ctl", "plumb \(open ?? Self.address(to))")
  }
  /// Requests the next larger unit, or the previous one.
  func grow(_ more: Bool) {
    let at = held?.range ?? (rendered ? NSRange(location: sheet.source(sheet.selectedRange().location), length: 0) : body.selectedRange())
    growing = true; page?.write("\(id)/ctl", more ? "more \(at.location) \(NSMaxRange(at))" : "less")
  }
  /// Says in the tag whether its words are a comment. If nothing is selected and the program takes lines, they go to the program.
  private func told() {
    let now = asking.map { $0.comment || held?.text.isEmpty == false || !state.input } == true
    if status.comment != now { status.comment = now; needsLayout = true }
  }

  // MARK: A console

  /// Enter in a console. It sends the line at the end, wherever the cursor is in it. A line above goes to the program again, and does not change. Then the
  /// cursor is at the end.
  func enters() {
    let all = body.content, at = NSMaxRange(body.selectedRange()), past = all.range(of: "\n", range: NSRange(location: at, length: all.length - at)).location
    write()
    if past == NSNotFound { ends = 1; body.insertText("\n", replacementRange: body.selectedRange()) }
    else { page?.write("\(id)/ctl", "again \(json(["line": all.substring(with: all.lineRange(for: NSRange(location: past, length: 0))).trimmingCharacters(in: .newlines)]))") }
    follows = true; top = .greatestFiniteMagnitude
  }
  /// Whether the last line of a console has the text from `at`.
  func isLast(_ at: Int) -> Bool { state.console && body.content.range(of: "\n", range: NSRange(location: at, length: body.content.length - at)).location == NSNotFound }
  /// Whether the right end of the tag lists the matches of a completion.
  var completes: Bool { status.completes }
  /// Completes the word at the cursor in the last line of a console, as Tab does in a tag: the `next` or the `last` match, `back` to the typed word, or `end`.
  func complete(_ how: String) {
    completing = how == "next" || how == "last"; placed = true
    // As with typing, the completion replaces selected text.
    if completing && body.selectedRange().length > 0 { body.insertText("", replacementRange: body.selectedRange()) }
    let all = body.content, start = all.range(of: "\n", options: .backwards).location, from = start == NSNotFound ? 0 : start + 1
    page?.write("\(id)/ctl", "complete \(json(["at": max(body.selectedRange().location - from, 0), "how": how, "tag": all.substring(from: from), "body": true]))")
  }
  /// The cursor goes to the end of a completion, unless the person has pressed a key since.
  func places(_ to: Int) { if placed && window?.firstResponder === body { body.setSelectedRange(NSRange(location: min(to, body.content.length), length: 0)) } }
  func keyed() { placed = false }
  /// The cursor has left the text.
  func left() { if state.console && (completing || completes) { complete("end") } }

  /// Runs the selection, or the line at the cursor.
  func run() {
    let all = body.content, line = (held?.text ?? (rendered ? "" : all.substring(with: all.lineRange(for: body.selectedRange())))).trimmingCharacters(in: .whitespacesAndNewlines)
    if !line.isEmpty { tag_.does("runs", json(["text": line])) }
  }
  /// Sends the selection, or else the whole text, to the program that reads it. A text that belongs only to the person is emptied at once, so that later
  /// typing is not part of the message. `before` is the text at the time of the shortcut: what the person typed since then stays.
  func send(_ how: String, before: String? = nil) {
    if let talk = page?.talk, talk.hears(self) { return talk.stop { [weak self] in self?.send(how) } }
    if let one = held {
      page?.write("\(id)/ctl", "\(how) \(json(["text": one.text, "start": one.start, "end": one.end]))"); hold(NSRange(location: one.end, length: 0)); return
    }
    let now = text, before = before ?? now, free = state.free && !rendered && !now.isEmpty, more = free && now.hasPrefix(before) ? String(now.dropFirst(before.count)) : ""
    if !more.isEmpty { page?.write("\(id)/body", before) }
    if free { on = nil; selecting = true; body.put(more); selecting = false }
    page?.write("\(id)/ctl", how)
    if !more.isEmpty { page?.write("\(id)/body", more) }
  }
  /// Takes letters that the person typed in a rendered text.
  func begins(_ letters: String) {
    if state.free && held == nil {
      // In a text that belongs only to the person, typing continues at its end.
      if self.letters == nil { self.letters = ""; page?.write("\(id)/ctl", "edit") }
      self.letters! += letters
    } else { begin(letters) }
  }
  /// Makes the tag ready for words, which begin with `text`. The previous line returns afterwards.
  private func begin(_ text: String = "", comment: Bool = false) {
    asking = (asking?.line ?? tag_.line, asking?.comment == true || comment); tag_.enters(text)
  }
  /// Handles the answer of the program to Enter. `run`: the line runs. `comment`: a comment was added, and `line` returns to the tag. `ask`: the tag waits for
  /// the words of a comment.
  func entered(_ how: String, _ line: String) {
    if how == "ask" { return begin(comment: true) }
    // The bar is empty since Enter, and its words can be the next ones.
    if asking != nil || how != "run" { tag_.fresh = false }; asking = nil
    if how != "comment" { return }
    hold(NSRange(location: held?.end ?? body.selectedRange().location, length: 0)); tag_.enters(line, cursor: false)
    window?.makeFirstResponder(view)
  }
  /// The cursor has left the tag. If the person typed no words, the previous line returns.
  func leftTag() {
    left_ = true; needsLayout = true
    if seeking != nil { tag_.does("find", "end") }
    if let line = asking?.line, tag_.line.isEmpty, page?.talk.hears(self) != true { asking = nil; tag_.enters(line, cursor: false) }
  }

  /// Writes `Look` in the tag, with the words `given`, the selected words, or those that are there already. The window then shows the matches while the
  /// person types.
  func seek(_ given: String? = nil) {
    let inside = seeking != nil && tag_.isFocused, words: String
    if let given { words = given } else if !inside, let one = held, !one.text.isEmpty, one.text.count < 200, !one.text.contains("\n") { words = one.text.trimmingCharacters(in: .whitespaces) }
    else { words = tag_.line.firstMatch(of: /^Look\s+(.*)$/).map { String($0.1) } ?? "" }
    sought()
    // The tag gets the cursor first, because a tag that loses it ends the search.
    window?.makeFirstResponder(tag_); tag_.enters("Look \(words)"); seeks()
    tag_.setSelectedRange(NSRange(location: tag_.content.length - words.utf16.count, length: words.utf16.count))
  }
  /// Begins a search: at the selection, at the cursor, or at the first visible line.
  func sought() {
    let view = view, first = view.source(window?.firstResponder === view ? view.selectedRange().location : view.shown(seen).location)
    // The person can have typed `Look` over the line that was there.
    let line = seeking?.line ?? asking?.line ?? (tag_.line.firstMatch(of: /^Look\b/) != nil ? tag_.was : tag_.line)
    if !tag_.isFocused || seeking == nil { seeking = (line, held?.start ?? first) }
    asking = nil
  }
  /// Searches for the words after `Look`: from the start of the search, or for the `next` or the `last` match before it.
  func seeks(_ how: String? = nil) {
    guard let from = seeking?.from else { return }
    guard let words = tag_.line.wholeMatch(of: /Look(?:\s+(.*))?/) else { seeking = nil; return tag_.does("find", "end") }
    tag_.does("find", "\(how ?? String(from)) \(words.1 ?? "")")
  }
  /// Ends the search. The match stays selected.
  func unseek() {
    guard let line = seeking?.line else { return }
    seeking = nil; tag_.enters(line, cursor: false); tag_.does("find", "end"); window?.makeFirstResponder(view)
  }

  // MARK: Positions

  /// The part of the text in sight, without what the tag covers.
  var seen: NSRect { let all = scroll.contentView.bounds; return NSRect(x: all.minX, y: all.minY + over.top, width: all.width, height: max(all.height - over.top - over.bottom, 0)) }
  /// The first point of the text in its area. It is below 0 at the start of a text that a tag with several rows covers.
  var top: Double {
    get { Double(scroll.contentView.bounds.minY) }
    set {
      let most = max(textHeight - scroll.contentSize.height, 0) + over.bottom
      scroll.contentView.scroll(to: NSPoint(x: 0, y: max(-over.top, min(CGFloat(newValue), most)))); scroll.reflectScrolledClipView(scroll.contentView)
    }
  }
  /// Whether the end of the text is almost in sight, so that the window follows new text.
  private var near: Bool { let seen = seen; return view.frame.height - seen.maxY <= max(60, seen.height / 3) }
  @objc private func scrolled() {
    if !view.signs.isEmpty { view.needsLayout = true }
    ink.again(); page?.full.stand()
    if placing { return }
    if near { follows = true } else if top < last { follows = false }
    last = top; telling?.invalidate()
    telling = .scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in self?.place() }
  }
  /// Reports the position, which the program stores.
  func place() { if page != nil { page?.write("\(id)/where", json(position)) } }
  /// Scrolls to the end if the window follows its text. If text is selected there, the window does not scroll.
  func followEnd() {
    let prints = name.firstMatch(of: /(^|\/)\+[^\/]*$/) != nil
    if follows && prints && held == nil && (window?.firstResponder !== body || state.console && body.selectedRange().location == body.content.length) && !(state.fits && rendered) && textHeight + over.bottom > scroll.contentSize.height { top = .greatestFiniteMagnitude }
  }
  var position: [String: Any] {
    var out: [String: Any] = ["id": id, "name": name, "top": max(top, 0), "follows": follows]
    if let held { out["held"] = ["text": held.text, "start": held.start, "end": held.end] }
    return out
  }
  /// Goes to such a position.
  func restore(_ place: Where, cursor: Bool = true) {
    if place.follows == false { follows = false }
    if cursor { window?.makeFirstResponder(view); choose() }
    if let part = place.held, let start = part.start, let end = part.end, let range = range(start, end), rendered || body.content.substring(with: range) == part.text { hold(range) } else if held != nil { hold(NSRange(location: held!.start, length: 0)) }
    if let top = place.top { self.top = top > 0 ? top : -Double(over.top) }
  }
  /// Follows the end of the text from now on.
  func latest() { follows = true; followEnd() }
  /// Moves the cursor to the end of the text.
  func write() { reveal(body.content.length); if rendered { top = .greatestFiniteMagnitude; return }; hold(NSRange(location: body.content.length, length: 0)); top = .greatestFiniteMagnitude }

  // MARK: Keys, files

  /// Asks for the key that `hidden` describes: its host, the start of the key, and a prompt. The app keeps the key, and no program receives it.
  private func ask(_ hidden: String) {
    secret?.removeFromSuperview(); secret = nil; needsLayout = true
    guard let found = hidden.wholeMatch(of: /(\S+) (\S+) (.*)/), let look = page?.look else { return }
    let field = NSSecureTextField(); field.font = look.mono; field.textColor = look.text; field.backgroundColor = look.field
    field.placeholderString = "\(found.3). The key goes only to \(found.1)"; field.target = self; field.action = #selector(given)
    addSubview(field); secret = field; window?.makeFirstResponder(field)
  }
  @objc private func given() {
    guard let secret, let found = state.hidden.wholeMatch(of: /(\S+) (\S+) (.*)/) else { return }
    let key = secret.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), host = String(found.1); if key.isEmpty { return }
    secret.stringValue = ""
    guard key.range(of: "^(?:\(found.2))\\S{8,}$", options: .regularExpression) != nil else { secret.placeholderString = "This is not a valid key. \(found.3). The key goes only to \(host)"; return }
    page?.keep(key, for: host) { [id, weak page] in page?.write("\(id)/ctl", "typed key:\(host)") }
  }

  // The signs of open sections show only below the mouse.
  private func hover(_ now: Bool) { body.over = now; sheet.over = now }
  override func mouseEntered(with event: NSEvent) { hover(true) }
  override func mouseExited(with event: NSEvent) { hover(false) }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { page?.bring(sender.draggingPasteboard, beside: self) ?? false }
}

/// The box at the left of a tag, with the number of its column or the letter of its window. It drags them, and a click on it gives them another size.
final class Handle: NSView {
  var look: Look { didSet { needsDisplay = true } }
  var label = "" { didSet { if label != oldValue { needsDisplay = true; superview?.needsLayout = true } } }
  var pressed: (NSEvent) -> Void = { _ in }
  private var over = false { didSet { needsDisplay = true } }
  var wide: CGFloat { max(16, (words(look.ink).size().width + 8).rounded(.up)) }
  init(look: Look) {
    self.look = look; super.init(frame: .zero)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
  }
  required init?(coder: NSCoder) { fatalError() }
  private func words(_ color: NSColor) -> NSAttributedString { NSAttributedString(string: label, attributes: [.font: look.bold, .foregroundColor: color]) }
  override func draw(_ dirty: NSRect) {
    look.paper.setFill(); bounds.fill(); (over ? look.link : look.frame).setStroke()
    let edge = NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5)); edge.stroke()
    let words = words(look.ink), size = words.size()
    words.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
  }
  override func mouseEntered(with event: NSEvent) { over = true }
  override func mouseExited(with event: NSEvent) { over = false }
  override func mouseDown(with event: NSEvent) { pressed(event) }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}
