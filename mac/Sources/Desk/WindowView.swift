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
  let body: Body, sheet: Sheet, scroll = Scroll(), says: Status, status: Status, handle: Handle, wave = Wave()
  private(set) lazy var tag_ = Tag(look: body.look, owner: self)
  /// The marks that are drawn on the text.
  private(set) lazy var ink = Ink(self)
  /// The comments on the text.
  private(set) lazy var groups = Groups(self)
  /// The field for messages to the program of the window, which shows only if that takes them.
  private(set) lazy var writer = Writer(self, body.look)
  let bar = Plain()
  private let under = Plain()
  private var secret: NSSecureTextField?

  private(set) var state = Message.State()
  var name = ""
  /// Whether it shows the output of a line, and not a file.
  var prints = false
  var work = "" { didSet { writes { sheet.working(work == "working") } } }
  /// The selection, and the last one that the program made after a press.
  /// Whether the last cursor in this window was in its text, and not in its tag.
  var inText = false
  private(set) var held: Held?
  var whole: NSRange?
  /// Whether the tag has words that the person types for the text.
  var asking: Bool { tag_.mode == "comment" || tag_.mode == "words" }
  /// The number of the last update of the text by the program, and whether another came while an input method composed a word.
  private(set) var on: Int?
  private var missed = false
  /// For the text of a console: the number of lines that the change in progress ends, whether a completion goes on, and whether the cursor waits for it.
  var ends = 0
  private var completing = false, placed = false
  /// The letters that wait until the text can be edited.
  private var letters: String?
  /// Whether the person set the height of the window, whether it follows the end of its text, and the position for a text that has not come yet.
  var sized = false, how: String?, follows = true, before: Where?
  private var shown = false, last = 0.0, growing = false, pressing = false, looked: NSPoint?, telling: Timer?, dark: Timer?, selecting = false, placing = false, writing = false
  /// Whether the window listens. The end of the last words that were spoken.
  var listens = false, ended: Int?
  /// The marks and the matches, as the program sent them.
  private var marking: [Message.Marked] = [], matches: [[Int]] = []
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
    writer.isHidden = true
    for one in [scroll, ink, writer, bar, wave, handle, tag_, says, status, under] { addSubview(one) }
    wave.isHidden = true
    // A tag with several rows can be higher than a small window.
    clipsToBounds = true
    status.follow = { [weak self] piece, _ in self?.follow(press: piece.press, open: piece.open) }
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
    body.look = look; sheet.look = look; tag_.look = look; says.look = look; status.look = look; handle.look = look; writer.dress(look); wave.ink = look.tag.blended(withFraction: 0.45, of: look.link) ?? look.link; ink.again()
    needsLayout = true
  }

  // MARK: Layout

  /// The widths of the status and of what the program says. If the words of the tag need the room, the latter gets less, down to five letters.
  private var widths: (status: CGFloat, says: CGFloat) {
    // During speech, the status gets more space, so that the buttons after it stay in view.
    let right = min(status.wide, listens ? max(bounds.width - 86, 0) : bounds.width * 0.5), want = min(says.wide, bounds.width * 0.45); if want == 0 { return (right, 0) }
    return (right, max(min(want, bounds.width - 12 - handle.wide - right - tag_.wide), min(want, 5 * (page?.look.mono.pointSize ?? 14) + 12)))
  }
  private var free: CGFloat { let its = widths; return its.status + its.says }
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
  /// The height that the text would take in a window. More than that of the page makes no difference. A window that
  /// follows output lays all of it out, because it must know where the end is.
  var takes: CGFloat { prints ? textHeight : view.textHeight(to: max(page?.area.frame.height ?? 0, 1000)) + 28 }
  /// The height that the window has at most: one with the output of a program is not higher than its text, and one of which only the tag shows is not higher
  /// than that.
  var most: CGFloat {
    let high = tag_.isFocused ? oneRow : barHeight
    return how == "tag" ? high : state.fits && !sized && how != "all" ? high + max(takes, 76) + 1 : .infinity
  }
  /// Takes the width that the window will have, so that the heights are right before the window has its place.
  func widen(_ width: CGFloat) { if bounds.width != width { setFrameSize(NSSize(width: width, height: max(bounds.height, Strip.lowest))); layout() } }
  /// Lays the parts out again if the tag has another height than before.
  func fit() { if bar.frame.height != barHeight { needsLayout = true } }
  override func layout() {
    super.layout()
    guard let look = page?.look else { return }
    let high = barHeight, wide = bounds.width, (right, middle) = widths, below = look.style.tags == "bottom"
    let top = below ? bounds.height - high : 0
    // The program needs the new height of a tag for a window of a fixed height.
    if bar.frame.height != high { page?.room() }
    bar.frame = NSRect(x: 0, y: top, width: wide, height: high); under.frame = NSRect(x: 0, y: below ? top : top + high - 1, width: wide, height: 1)
    handle.frame = NSRect(x: 12, y: top + 6 + ((look.tall - 14) / 2).rounded(), width: handle.wide, height: Handle.high)
    tag_.setFrameOrigin(NSPoint(x: 12 + handle.wide, y: top)); status.frame = NSRect(x: wide - right, y: top, width: right, height: high - 1); says.frame = NSRect(x: wide - right - middle, y: top, width: middle, height: high - 1)
    // The dots of the wave are in the free space above the words of the tag.
    wave.frame = NSRect(x: 0, y: top, width: wide, height: Wave.high)
    // The field for a secret stands below the whole tag, and the text below that.
    let base = secret == nil ? oneRow : high + 48, more: CGFloat = secret == nil ? max(high - oneRow, 0) : 0, over: (top: CGFloat, bottom: CGFloat) = below ? (top: 0, bottom: more) : (top: more, bottom: 0); secret?.frame = NSRect(x: look.pad, y: (below ? 0 : high) + 14, width: max(wide - 2 * look.pad, 0), height: 28)
    let foot = state.input ? writer.high(in: wide, of: bounds.height) : 0, place = NSRect(x: 0, y: below ? 0 : base, width: wide, height: max(bounds.height - base - foot, 0))
    if state.input { writer.frame = NSRect(x: 0, y: place.maxY, width: wide, height: foot) }
    // At the start of a text, it stays in sight below the tag, but not before the person has left the tag.
    let start = !tag_.isFocused && (self.top <= -Double(self.over.top) || left_ && self.top <= 0), another = scroll.frame != place; left_ = false
    if another || over != self.over || start && self.top != -Double(over.top) {
      // AppKit scrolls to the cursor when the width of a text changes. The text stays where it was.
      let was = self.top; placing = true
      scroll.quietly {
        self.over = over; scroll.contentInsets = NSEdgeInsets(top: over.top, left: 0, bottom: over.bottom, right: 0)
        scroll.frame = place; body.minSize = NSSize(width: 0, height: scroll.contentSize.height); sheet.minSize = body.minSize; self.top = start ? -Double(over.top) : was
      }
      placing = false; last = self.top; if another { followEnd() }
    }
    groups.place()
    ink.frame = convert(scroll.contentView.bounds, from: scroll.contentView); ink.again()
  }

  // MARK: The program

  func set(_ text: String, n: Int?) {
    if waits { return }
    on = n; writes { selecting = true; body.put(text); selecting = false; came() }
  }
  func add(_ text: String, n: Int?) {
    if waits { return }
    on = n; writes { selecting = true; body.replace(NSRange(location: body.content.length, length: 0), with: text); selecting = false; came() }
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
  func draw(_ it: Message) { writes { sheet.draw(it, body.sections); if rendered { first(); followEnd() } } }
  /// Does a change that the program makes to the text.
  private func writes(_ change: () -> Void) { let was = writing; writing = true; scroll.quietly(change); writing = was }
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
    if was.asks != state.asks { ask(state.asks) }
    if was.input != state.input {
      writer.isHidden = !state.input; needsLayout = true
      // The cursor goes to the field of a program that has just started, unless the person types in the tag.
      if state.input && tag_.isFocused && tag_.line.isEmpty { window?.makeFirstResponder(writer.field) }
    }
    if was.rendered != state.rendered { turned() }
    followEnd()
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
  /// Shows the marked texts.
  func mark(_ marked: [Message.Marked]) { marking = marked; let all = marked.compactMap { range($0.from, $0.to) }; view.marks = (rendered ? all.compactMap { sheet.letters.shows($0) } : all).sorted { $0.location < $1.location } }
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
      guard range.length > 0, let its = sheet.letters.shows(range) else { if range.length == 0 { held = nil; sheet.setSelectedRange(NSRange(location: NSMaxRange(sheet.selectedRange()), length: 0)) }; return }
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
    guard asking, !rendered, let one = held else { return }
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
    if !asking { hold(NSRange(location: end, length: 0)) }; let view = view, its = from < to ? NSRange(location: from, length: to - from) : nil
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
  /// Runs the word at a position.
  func execute(_ at: Int) { page?.hand.asks(); page?.write("\(id)/ctl", "execute \(at)") }
  /// Follows a link: presses a command, or opens an address.
  func follow(press: String?, open: String?) {
    if let press { page?.hand.asks((id, press)); return tag_.press(press) }
    page?.hand.asks(); if let open { page?.write("\(id)/ctl", "plumb \(open)") }
  }
  /// Requests the next larger unit, or the previous one.
  func grow(_ more: Bool) {
    let at = held?.range ?? (rendered ? NSRange(location: sheet.source(sheet.selectedRange().location), length: 0) : body.selectedRange())
    growing = true; page?.write("\(id)/ctl", more ? "more \(at.location) \(NSMaxRange(at))" : "less")
  }

  // MARK: A console

  /// Reports Enter in the text of a console, or a command that can mean it. The cursor then goes to the end, unless the person has pressed a key since.
  func enters(_ key: String? = nil, here: Bool = false) {
    if let key { placed = true; tag_.enter(key, here: here); return }
    tag_.does("enter", json(["body": true])); body.setSelectedRange(NSRange(location: body.content.length, length: 0))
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

  /// Takes letters that the person typed or pasted in a rendered text. A tag is one line, so there lines become one.
  func begins(_ letters: String) {
    if state.input && held == nil { writer.types(letters) }
    else if state.free && held == nil {
      // In a text that belongs only to the person, typing continues at its end.
      if self.letters == nil { self.letters = ""; page?.write("\(id)/ctl", "edit") }
      self.letters! += letters
    } else { begin(letters.split(whereSeparator: \.isNewline).joined(separator: " ")) }
  }
  /// Makes the tag ready for words, which begin with `text`. The program returns the previous line afterwards.
  func begin(_ text: String = "") { if !asking { tag_.mode = "words" }; tag_.does("words", "{}"); tag_.enters(text) }
  /// The cursor has left the tag.
  func leftTag() {
    left_ = true; needsLayout = true
  }

  /// Writes `Look` in the tag, with the words `given`, the selected words, or those that are there already. The window then shows the matches while the
  /// person types.
  func seek(_ given: String? = nil) {
    let inside = tag_.mode == "look" && tag_.isFocused, words: String
    if let given { words = given } else if !inside, let one = held, !one.text.isEmpty, one.text.count < 200, !one.text.contains("\n") { words = one.text.trimmingCharacters(in: .whitespaces) }
    else { words = tag_.line.firstMatch(of: /^Look\s+(.*)$/).map { String($0.1) } ?? "" }
    if !inside { sought() }
    // The tag gets the cursor first, because a tag that loses it says so.
    window?.makeFirstResponder(tag_); tag_.enters("Look \(words)")
    tag_.setSelectedRange(NSRange(location: tag_.content.length - words.utf16.count, length: words.utf16.count))
  }
  /// Says where a search begins: at the selection, at the cursor, or at the first visible line.
  func sought() {
    let view = view, first = view.source(window?.firstResponder === view ? view.selectedRange().location : view.shown(seen).location)
    tag_.mode = "look"; tag_.does("find", String(held?.start ?? first))
  }

  // MARK: Positions

  /// The part of the text in sight, without what the tag covers.
  var seen: NSRect { let all = scroll.contentView.bounds; return NSRect(x: all.minX, y: all.minY + over.top, width: all.width, height: max(all.height - over.top - over.bottom, 0)) }
  /// The first point of the text in its area. It is below 0 at the start of a text that a tag with several rows covers.
  var top: Double {
    get { Double(scroll.contentView.bounds.minY) }
    set {
      // During a change, the layout manager knows the height of the last lines only after it has laid out all of them. The start needs only what is in sight.
      _ = newValue > 0 ? view.textHeight : view.textHeight(to: scroll.contentSize.height + 1)
      scroll.quietly {
        view.settles(); let most = max(view.frame.height - scroll.contentSize.height, 0) + over.bottom
        scroll.contentView.scroll(to: NSPoint(x: 0, y: max(-over.top, min(CGFloat(newValue), most))))
      }
    }
  }
  /// Whether the end of the text is almost in sight, so that the window follows new text.
  private var near: Bool { let seen = seen; return view.frame.height - seen.maxY <= max(60, seen.height / 3) }
  @objc private func scrolled() {
    if !view.signs.isEmpty { view.needsLayout = true }
    ink.again(); page?.full.stand()
    if !scroll.quiet { scroll.shows() }
    if placing { return }
    // When the program changes the text, AppKit can move it by a part of a point. The person has not scrolled then.
    if near { follows = true } else if top < last && !writing { follows = false }
    last = top; telling?.invalidate()
    telling = .scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in self?.place() }
  }
  /// Reports the position, which the program stores.
  func place() { if page != nil { page?.write("\(id)/where", json(position)) } }
  /// Scrolls to the end if the window follows its text. If text is selected there, or the cursor is between its start and its end, the window does not scroll.
  func followEnd() {
    if follows && prints && held == nil && (window?.firstResponder !== body || [0, body.content.length].contains(body.selectedRange().location)) && !(state.fits && rendered) && textHeight + over.bottom > scroll.contentSize.height { top = .greatestFiniteMagnitude }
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

  /// Asks for the key that a program needs. The app keeps the key, and no program receives it.
  private func ask(_ asks: Message.Ask?) {
    secret?.removeFromSuperview(); secret = nil; needsLayout = true
    guard let asks, let look = page?.look else { return }
    let field = NSSecureTextField(); field.font = look.mono; field.textColor = look.text; field.backgroundColor = look.field
    field.placeholderString = asks.prompt; field.target = self; field.action = #selector(given)
    addSubview(field); secret = field; window?.makeFirstResponder(field)
  }
  @objc private func given() {
    guard let secret, let asks = state.asks else { return }
    let key = secret.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), host = asks.host; if key.isEmpty { return }
    secret.stringValue = ""
    guard key.range(of: "^(?:\(asks.begins))\\S{8,}$", options: .regularExpression) != nil else { secret.placeholderString = asks.wrong; return }
    page?.keep(key, for: host) { [id, weak page] in page?.write("\(id)/ctl", "typed key:\(host)") }
  }

  // The signs of open sections show only below the mouse.
  private func hover(_ now: Bool) { body.over = now; sheet.over = now }
  override func mouseEntered(with event: NSEvent) { hover(true) }
  override func mouseExited(with event: NSEvent) { hover(false) }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { page?.bring(sender.draggingPasteboard, beside: self) ?? false }
}

/// The scroll of a text. Its scrollbar follows the scrolls of the person. When the program changes the text, it moves only once, after the whole change,
/// and if macOS shows it only during a scroll, it does not come into sight.
final class Scroll: NSScrollView {
  /// The number of changes of the program that go on now, one in the other.
  private var changes = 0
  /// Whether the person scrolls now, and when they last did.
  private var live = false, last = -Double.infinity
  var quiet: Bool { changes > 0 }
  init() {
    super.init(frame: .zero)
    NotificationCenter.default.addObserver(self, selector: #selector(starts), name: NSScrollView.willStartLiveScrollNotification, object: self)
    NotificationCenter.default.addObserver(self, selector: #selector(ends), name: NSScrollView.didEndLiveScrollNotification, object: self)
  }
  @objc private func starts() { live = true; shows() }
  @objc private func ends() { live = false; shows() }
  required init?(coder: NSCoder) { fatalError() }
  /// Does a change of the program.
  func quietly(_ change: () -> Void) {
    if changes == 0, scrollerStyle == .overlay, !live, ProcessInfo.processInfo.systemUptime - last > 1, let bar = verticalScroller, !holds(bar) { bar.alphaValue = 0 }
    changes += 1; change(); changes -= 1
    if changes == 0 { reflectScrolledClipView(contentView) }
  }
  /// Whether the pointer is on a scrollbar that is in sight, so that the person can take it.
  private func holds(_ bar: NSScroller) -> Bool {
    guard bar.alphaValue > 0, let window else { return false }
    return bar.bounds.contains(bar.convert(window.mouseLocationOutsideOfEventStream, from: nil))
  }
  /// The person has scrolled.
  func shows() { last = ProcessInfo.processInfo.systemUptime; verticalScroller?.alphaValue = 1 }
  override func reflectScrolledClipView(_ view: NSClipView) { if changes == 0 { super.reflectScrolledClipView(view) } }
  // The person can choose in the settings of macOS that scrollbars always show.
  override var scrollerStyle: NSScroller.Style { didSet { if scrollerStyle != .overlay { verticalScroller?.alphaValue = 1 } } }
}

/// The box at the left of a tag, with the number of its column or the letter of its window. It drags them, and a click on it gives them another size. That of a
/// window shows the state of its program, with the forms of static/style.css.
final class Handle: NSView {
  var look: Look { didSet { needsDisplay = true } }
  var label = "" { didSet { if label != oldValue { needsDisplay = true; superview?.needsLayout = true } } }
  /// The state of the program, and the words for it.
  var state: String? { didSet { if state != oldValue { needsDisplay = true } } }
  var about = "" { didSet { if about != oldValue { toolTip = about.isEmpty ? nil : about; setAccessibilityLabel(about); setAccessibilityElement(!about.isEmpty) } } }
  var pressed: (NSEvent) -> Void = { _ in }
  /// The height of the box, and one point below it for the line of the state.
  static let high = 15.0
  private var over = false { didSet { needsDisplay = true } }
  var wide: CGFloat { max(16, (words(look.ink).size().width + 8).rounded(.up)) }
  init(look: Look) {
    self.look = look; super.init(frame: .zero); setAccessibilityRole(.image)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
  }
  required init?(coder: NSCoder) { fatalError() }
  private func words(_ color: NSColor) -> NSAttributedString { NSAttributedString(string: label, attributes: [.font: look.bold, .foregroundColor: color]) }
  override func draw(_ dirty: NSRect) {
    let box = NSRect(x: 0, y: bounds.height - 14, width: bounds.width, height: 14), waits = state == "blocked"
    (waits ? look.gone : look.paper).setFill(); box.fill(); (over ? look.link : waits || state == "error" ? look.gone : look.frame).setStroke()
    let edge = NSBezierPath(rect: box.insetBy(dx: 0.5, dy: 0.5)); edge.stroke()
    let words = words(waits ? look.paper : look.ink), size = words.size()
    words.draw(at: NSPoint(x: (box.width - size.width) / 2, y: box.midY - size.height / 2))
    // The line lies on the lower edge, because there is no room below the letter: with gaps while the program works, full after its end, and as teeth after an error.
    let line = NSRect(x: 0, y: 0, width: box.width, height: 3)
    switch state {
    case "working": look.tag.setFill(); line.fill(); look.link.setFill(); for x in stride(from: 0, to: box.width, by: 6) { NSRect(x: x, y: 0, width: min(4, box.width - x), height: 3).fill() }
    case "done": look.link.setFill(); line.fill()
    case "error":
      look.tag.setFill(); line.fill(); look.gone.setFill(); let teeth = NSBezierPath()
      for x in stride(from: 0, to: box.width, by: 6) { teeth.move(to: NSPoint(x: x, y: 0)); teeth.line(to: NSPoint(x: x + 3, y: 3)); teeth.line(to: NSPoint(x: x + 6, y: 0)); teeth.close() }
      NSGraphicsContext.saveGraphicsState(); line.clip(); teeth.fill(); NSGraphicsContext.restoreGraphicsState()
    default: break
    }
  }
  override func mouseEntered(with event: NSEvent) { over = true }
  override func mouseExited(with event: NSEvent) { over = false }
  override func mouseDown(with event: NSEvent) { pressed(event) }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}
