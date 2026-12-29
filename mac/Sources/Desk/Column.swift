import AppKit

/// The tag of a column, above its windows.
final class ColumnView: Plain, Owner {
  let id: String
  weak var page: Page?
  let handle: Handle
  private(set) lazy var tag_ = Tag(look: handle.look, owner: self)
  private let under = Plain()
  /// The letters of the windows above and below those in view. The page places them, because this view is only as high as the tag.
  let above: Others, below: Others
  /// The matches of a completion in the tag.
  let status: Status
  /// The place of the column on the page.
  var place = NSRect.zero
  /// The window where the person was last.
  weak var last: WindowView?

  init(id: String, page: Page) {
    self.id = id; self.page = page; handle = Handle(look: page.look); status = Status(look: page.look); above = Others(look: page.look); below = Others(look: page.look); below.top = false
    super.init(frame: .zero)
    for one in [handle, tag_, status, under] { addSubview(one) }
    handle.pressed = { [weak self] event in if let self { self.page?.drag(self.id, event) } }
    for one in [above, below] { one.go = { [weak page] id in page?.hand.asks(); page?.write("\(id)/ctl", "focus") } }
    status.follow = { [weak self] piece, _ in self?.tag_.press(piece.link!.dropFirst().removingPercentEncoding ?? "") }
    dress()
  }
  required init?(coder: NSCoder) { fatalError() }
  func dress() { guard let look = page?.look else { return }; color = look.column; under.color = look.line; handle.look = look; tag_.look = look; status.look = look; above.look = look; below.look = look }

  var active: Bool { false }
  private var right: CGFloat { min(status.wide, place.width * 0.5) }
  var barHeight: CGFloat { tag_.height(in: max(place.width - 12 - handle.wide - right, 60)) + 1 }
  /// The height that the windows have.
  var free: CGFloat { max(place.height - barHeight - above.high - below.high, 0) }
  /// Takes its place.
  func stand() {
    let high = barHeight
    frame = NSRect(x: place.minX, y: place.minY, width: place.width, height: high)
    handle.frame = NSRect(x: 12, y: 6 + ((handle.look.tall - 14) / 2).rounded(), width: handle.wide, height: 14)
    tag_.setFrameOrigin(NSPoint(x: 12 + handle.wide, y: 0)); status.frame = NSRect(x: place.width - right, y: 0, width: right, height: high - 1); under.frame = NSRect(x: 0, y: high - 1, width: place.width, height: 1)
    above.frame = NSRect(x: place.minX, y: place.minY + high, width: place.width, height: above.high); below.frame = NSRect(x: place.minX, y: place.maxY - below.high, width: place.width, height: below.high)
  }
  override var isHidden: Bool { didSet { above.isHidden = isHidden; below.isHidden = isHidden } }
  override func viewDidMoveToSuperview() { if let superview { superview.addSubview(above); superview.addSubview(below) } else { above.removeFromSuperview(); below.removeFromSuperview() } }
}

/// The line between two columns or two windows. A drag of it divides their space.
final class Edge: NSView {
  var look: Look?, across = false
  /// Starts a drag, and returns what follows the mouse: the distance from the start, in points.
  var begin: () -> ((CGFloat) -> Void) = { { _ in } }
  var end: () -> Void = {}
  private var move: ((CGFloat) -> Void)?, start = NSPoint.zero
  /// Whether the mouse has been on the line for a moment.
  private var over = false { didSet { if over != oldValue { needsDisplay = true } } }
  private var soon: Timer?
  init() { super.init(frame: .zero); addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)) }
  required init?(coder: NSCoder) { fatalError() }
  override func mouseEntered(with event: NSEvent) { soon = .scheduledTimer(withTimeInterval: 0.1, repeats: false) { [weak self] _ in self?.over = true } }
  override func mouseExited(with event: NSEvent) { soon?.invalidate(); over = false }
  override func draw(_ dirty: NSRect) {
    guard let look else { return }
    if move != nil || over { look.link.withAlphaComponent(0.45).setFill(); bounds.fill() } else if across { look.line.setFill(); NSRect(x: 4, y: 0, width: 1, height: bounds.height).fill() }
  }
  override func mouseDown(with event: NSEvent) { start = event.locationInWindow; move = begin(); needsDisplay = true }
  override func mouseDragged(with event: NSEvent) { move?(across ? event.locationInWindow.x - start.x : start.y - event.locationInWindow.y) }
  override func mouseUp(with event: NSEvent) { if held { cancel(); end() } }
  /// Whether a drag goes on.
  var held: Bool { move != nil }
  /// Ends a drag, because the parts beside the line have changed.
  func cancel() { move = nil; needsDisplay = true }
  override func resetCursorRects() { addCursorRect(bounds, cursor: across ? .resizeLeftRight : .resizeUpDown) }
}

/// Numbers of columns or letters of windows in a row, which look like buttons under the mouse. The state of a program has a form and not only a color.
class Signs: Plain, NSViewToolTipOwner {
  /// The states of the programs that a sign shows, the most urgent one first, and their words.
  static let states = [("blocked", "waits for you"), ("error", "failed"), ("working", "works"), ("done", "is done")]
  var look: Look { didSet { changed() } }
  /// The sign under the mouse, from 0.
  private var over: Int? { didSet { if over != oldValue { needsDisplay = true } } }
  init(look: Look) {
    self.look = look; super.init(frame: .zero)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
  }
  required init?(coder: NSCoder) { fatalError() }
  var words: [String] { [] }
  /// The place of the first sign.
  var origin: NSPoint { .zero }
  func about(_ n: Int) -> String { "" }
  func string(_ word: String, _ color: NSColor, bold: Bool = false) -> NSAttributedString { NSAttributedString(string: word, attributes: [.font: bold ? look.face(look.mono.pointSize, bold: true, mono: true) : look.mono, .foregroundColor: color]) }
  var boxes: [NSRect] {
    var x = origin.x
    return words.map { let width = max(24, string($0, look.ink).size().width + 12); defer { x += width + 3 }; return NSRect(x: x, y: origin.y, width: width, height: look.tall) }
  }
  /// Draws a sign. `here` is true if a drag is on it.
  func draw(_ n: Int, _ word: String, in box: NSRect, state: String?, color: NSColor, here: Bool = false) {
    let round = { (box: NSRect) in NSBezierPath(roundedRect: box, xRadius: self.look.round, yRadius: self.look.round).fill() }, bright = here || over == n, waits = state == "blocked"
    if bright { look.link.setFill(); round(box) }
    // A filled sign waits for the person.
    if waits { look.gone.setFill(); round(box.insetBy(dx: 4, dy: 3)) }
    let words = string(word, bright || waits ? look.paper : color, bold: waits), size = words.size()
    words.draw(at: NSPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2))
    // Below it, a dashed line means that a program works, a full line that it is done, and a wave that it failed.
    let line = NSBezierPath(), left = box.midX - 6.5, low = box.maxY - 3; (state == "error" ? look.gone : bright ? look.paper : look.link).setStroke(); line.lineWidth = state == "error" ? 1.5 : 2
    switch state {
    case "working": line.setLineDash([3, 2], count: 2, phase: 0); line.move(to: NSPoint(x: left, y: low)); line.line(to: NSPoint(x: left + 13, y: low)); line.stroke()
    case "done": line.move(to: NSPoint(x: box.minX + 5, y: low)); line.line(to: NSPoint(x: box.maxX - 5, y: low)); line.stroke()
    case "error": line.move(to: NSPoint(x: left, y: low)); for step in 1...4 { line.line(to: NSPoint(x: left + 3.25 * CGFloat(step), y: low + (step % 2 == 1 ? -2 : 0))) }; line.stroke()
    default: break
    }
  }
  /// Returns the number of the sign at a point of this view, from 1.
  func number(at point: NSPoint) -> Int? { boxes.firstIndex { $0.contains(point) }.map { $0 + 1 } }
  func pressed(_ n: Int) {}
  /// The signs have changed.
  func changed() { needsDisplay = true; removeAllToolTips(); for box in boxes { addToolTip(box, owner: self, userData: nil) }; window?.invalidateCursorRects(for: self) }
  func view(_: NSView, stringForToolTip: NSView.ToolTipTag, point: NSPoint, userData: UnsafeMutableRawPointer?) -> String { number(at: point).map { about($0 - 1) } ?? "" }
  override func mouseMoved(with event: NSEvent) { over = number(at: convert(event.locationInWindow, from: nil)).map { $0 - 1 } }
  override func mouseExited(with event: NSEvent) { over = nil }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) { if let n = number(at: convert(event.locationInWindow, from: nil)) { pressed(n) } }
  override func resetCursorRects() { for box in boxes { addCursorRect(box, cursor: .pointingHand) } }
}

/// The numbers of the columns, with one frame around those in view. A press goes to a column, and a window that is dropped on a number moves to that column.
final class Numbers: Signs {
  struct One: Equatable { let state: String?, seen: Bool, empty: Bool, about: String }
  var all: [One] = [] { didSet { if all != oldValue { changed() } } }
  /// Whether a window is dragged, for which there is also the number of a new column, and the number under it.
  var dragging = false { didSet { needsDisplay = true } }
  var onto: Int? { didSet { needsDisplay = true } }
  var go: (Int) -> Void = { _ in }
  /// A number was dragged onto another one: the two columns change their places.
  var swaps: (Int, Int) -> Void = { _, _ in }
  private var held: Int?
  override func mouseDown(with event: NSEvent) { held = number(at: convert(event.locationInWindow, from: nil)) }
  override func mouseDragged(with event: NSEvent) { if let held { let to = number(at: convert(event.locationInWindow, from: nil)); onto = to == held ? nil : to } }
  override func mouseUp(with event: NSEvent) {
    defer { held = nil; onto = nil }
    if let held, let onto { return swaps(held, onto) }; super.mouseUp(with: event)
  }
  /// The frame that shows now, which moves to its next place.
  private var frame_: NSRect?, glide = Glide()
  override var look: Look { didSet { glide.stop(); frame_ = frames.first } }
  override func changed() {
    super.changed(); guard let to = frames.first, frames.count == 1, let from = frame_, from != to else { if !glide.goes || frames.count != 1 { glide.stop(); frame_ = frames.first }; return }
    glide.run(in: self) { [weak self] part in self?.frame_ = NSRect(x: from.minX + (to.minX - from.minX) * part, y: to.minY, width: from.width + (to.width - from.width) * part, height: to.height); self?.needsDisplay = true }
  }

  override var words: [String] { all.count < 2 && !dragging ? [] : all.indices.map { String($0 + 1) } + (dragging ? ["\(all.count + 1)"] : []) }
  override var origin: NSPoint { NSPoint(x: 1, y: 6) }
  override func about(_ n: Int) -> String { all.indices.contains(n) ? all[n].about : "A new column" }
  override func pressed(_ n: Int) { go(n) }
  var wide: CGFloat { (boxes.last?.maxX).map { ($0 + 8).rounded(.up) } ?? 0 }
  /// The frames around the numbers in view.
  var frames: [NSRect] {
    var out: [NSRect] = [], next = -1
    for (n, (one, box)) in zip(all, boxes).enumerated() where one.seen { let box = box.insetBy(dx: -1, dy: -2); if n == next { out[out.count - 1] = out.last!.union(box) } else { out.append(box) }; next = n + 1 }
    return out
  }
  override func draw(_ dirty: NSRect) {
    super.draw(dirty)
    for frame in frames.count == 1 ? [frame_ ?? frames[0]] : frames { look.tag.setFill(); look.frame.setStroke(); let edge = NSBezierPath(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), xRadius: look.round, yRadius: look.round); edge.fill(); edge.stroke() }
    for (n, (word, box)) in zip(words, boxes).enumerated() {
      let one = all.indices.contains(n) ? all[n] : nil
      draw(n, word, in: box, state: one?.state, color: one?.empty == true ? look.frame : one?.seen == true ? look.ink : look.soft, here: onto == n + 1)
    }
  }
}

/// A thin bar with the letters of windows out of view. A press on one goes to its window.
final class Others: Signs {
  struct One: Equatable { let id: String, letter: String, state: String?, about: String }
  var all: [One] = [] { didSet { if all != oldValue { changed() } } }
  var go: (String) -> Void = { _ in }
  override var words: [String] { all.map(\.letter) }
  override var origin: NSPoint { NSPoint(x: 8, y: top ? 3 : 4) }
  override func about(_ n: Int) -> String { all[n].about }
  override func pressed(_ n: Int) { go(all[n - 1].id) }
  /// Whether it is above the windows, so that its line is below it.
  var top = true
  var high: CGFloat { all.isEmpty ? 0 : look.tall + 7 }
  override func draw(_ dirty: NSRect) {
    color = look.column; super.draw(dirty)
    look.line.setFill(); NSRect(x: 0, y: top ? bounds.height - 1 : 0, width: bounds.width, height: 1).fill()
    for (n, (one, box)) in zip(all, boxes).enumerated() { draw(n, one.letter, in: box, state: one.state, color: look.soft) }
  }
}
