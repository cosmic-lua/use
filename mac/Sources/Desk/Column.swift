import AppKit

/// The tag of a column, above its windows.
final class ColumnView: Plain, Owner {
  let id: String
  weak var page: Page?
  let handle: Handle
  private(set) lazy var tag_ = Tag(look: handle.look, owner: self)
  private let under = Plain()
  /// The matches of a completion in the tag.
  let status: Status
  /// The place of the column on the page.
  var place = NSRect.zero
  /// The window where the person was last.
  weak var last: WindowView?

  init(id: String, page: Page) {
    self.id = id; self.page = page; handle = Handle(look: page.look); status = Status(look: page.look)
    super.init(frame: .zero)
    for one in [handle, tag_, status, under] { addSubview(one) }
    handle.pressed = { [weak self] event in if let self { self.page?.drag(self.id, event) } }
    status.follow = { [weak self] piece, _ in self?.tag_.press(piece.link!.dropFirst().removingPercentEncoding ?? "") }
    dress()
  }
  required init?(coder: NSCoder) { fatalError() }
  func dress() { guard let look = page?.look else { return }; color = look.column; under.color = look.line; handle.look = look; tag_.look = look; status.look = look }

  var active: Bool { true }
  private var right: CGFloat { min(status.wide, place.width * 0.5) }
  var barHeight: CGFloat { tag_.height(in: max(place.width - 34 - right, 60)) + 1 }
  /// Takes its place.
  func stand() {
    let high = barHeight
    frame = NSRect(x: place.minX, y: place.minY, width: place.width, height: high)
    let wide = max(16, handle.label.count * 7 + 8)
    handle.frame = NSRect(x: 12, y: 6 + ((handle.look.tall - 14) / 2).rounded(), width: CGFloat(wide), height: 14)
    tag_.setFrameOrigin(NSPoint(x: 12 + CGFloat(wide), y: 0)); status.frame = NSRect(x: place.width - right, y: 0, width: right, height: high - 1); under.frame = NSRect(x: 0, y: high - 1, width: place.width, height: 1)
  }
}

/// The line between two columns or two windows. A drag of it divides their space.
final class Edge: NSView {
  var look: Look?, across = false
  /// Starts a drag, and returns what follows the mouse: the distance from the start, in points.
  var begin: () -> ((CGFloat) -> Void) = { { _ in } }
  var end: () -> Void = {}
  private var move: ((CGFloat) -> Void)?, start = NSPoint.zero
  override func draw(_ dirty: NSRect) {
    guard let look else { return }
    if move != nil { look.link.withAlphaComponent(0.45).setFill(); bounds.fill() } else if across { look.line.setFill(); NSRect(x: 4, y: 0, width: 1, height: bounds.height).fill() }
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

/// The numbers of the columns, with one frame around those in view. A press goes to a column, and a window that is dropped on a number moves to that column.
final class Numbers: Plain, NSViewToolTipOwner {
  struct One: Equatable { let state: String?, seen: Bool, empty: Bool, about: String }
  /// The states of the programs of a column that its number shows, the most urgent one first, and their words.
  static let states = [("blocked", "waits for you"), ("error", "failed"), ("working", "works"), ("done", "is done")]
  var look: Look { didSet { needsDisplay = true } }
  var all: [One] = [] { didSet { if all != oldValue { needsDisplay = true; removeAllToolTips(); if wide > 0 { for box in boxes { addToolTip(box, owner: self, userData: nil) } } } } }
  func view(_: NSView, stringForToolTip: NSView.ToolTipTag, point: NSPoint, userData: UnsafeMutableRawPointer?) -> String { number(at: point).flatMap { all.indices.contains($0 - 1) ? all[$0 - 1].about : "A new column" } ?? "" }
  /// Whether a window is dragged, for which there is also the number of a new column, and the number under it.
  var dragging = false { didSet { needsDisplay = true } }
  var onto: Int? { didSet { needsDisplay = true } }
  var go: (Int) -> Void = { _ in }
  init(look: Look) { self.look = look; super.init(frame: .zero) }
  required init?(coder: NSCoder) { fatalError() }

  private var words: [String] { all.indices.map { String($0 + 1) } + (dragging ? ["\(all.count + 1)"] : []) }
  private func string(_ word: String, _ color: NSColor) -> NSAttributedString { NSAttributedString(string: word, attributes: [.font: look.mono, .foregroundColor: color]) }
  private var boxes: [NSRect] {
    var x = 1.0
    return words.map { let width = max(24, string($0, look.ink).size().width.rounded(.up) + 12); defer { x += width + 3 }; return NSRect(x: x, y: 6, width: width, height: look.tall) }
  }
  var wide: CGFloat { all.count > 1 || dragging ? (boxes.last?.maxX ?? 0) + 8 : 0 }
  /// Returns the number at a point of this view, from 1.
  func number(at point: NSPoint) -> Int? { boxes.firstIndex { $0.contains(point) }.map { $0 + 1 } }
  /// The frames around the numbers in view: one, or two while the last columns stand beside the first ones.
  var frames: [NSRect] {
    var out: [NSRect] = [], next = -1
    for (n, one) in all.enumerated() where one.seen { let box = boxes[n].insetBy(dx: -1, dy: -2); if n == next { out[out.count - 1] = out.last!.union(box) } else { out.append(box) }; next = n + 1 }
    return out
  }
  override func draw(_ dirty: NSRect) {
    super.draw(dirty)
    let round = { (box: NSRect) in NSBezierPath(roundedRect: box, xRadius: self.look.round, yRadius: self.look.round) }
    for frame in frames { look.tag.setFill(); look.soft.setStroke(); let edge = round(frame.insetBy(dx: 0.5, dy: 0.5)); edge.fill(); edge.stroke() }
    for (n, (word, box)) in zip(words, boxes).enumerated() {
      let one = all.indices.contains(n) ? all[n] : nil, here = onto == n + 1, waits = one?.state == "blocked"
      // A filled number waits for the person.
      if here { look.link.setFill(); round(box).fill() } else if waits { look.gone.setFill(); round(box.insetBy(dx: 4, dy: 3)).fill() }
      let words = string(word, here || waits ? look.paper : one?.seen == true ? look.ink : one?.empty == true ? look.soft.withAlphaComponent(0.5) : look.soft), size = words.size()
      words.draw(at: NSPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2))
      // Below it, a dashed line means that a program works, a full line that it is done, and a wave that it failed.
      let line = NSBezierPath(), left = box.midX - 6.5, low = box.maxY - 3; (here ? look.paper : one?.state == "error" ? look.gone : look.link).setStroke(); line.lineWidth = one?.state == "error" ? 1.5 : 2
      switch one?.state {
      case "working": line.setLineDash([3, 2], count: 2, phase: 0); line.move(to: NSPoint(x: left, y: low)); line.line(to: NSPoint(x: left + 13, y: low)); line.stroke()
      case "done": line.move(to: NSPoint(x: box.minX + 5, y: low)); line.line(to: NSPoint(x: box.maxX - 5, y: low)); line.stroke()
      case "error": line.move(to: NSPoint(x: left, y: low)); for step in 1...4 { line.line(to: NSPoint(x: left + 3.25 * CGFloat(step), y: low + (step % 2 == 1 ? -2 : 0))) }; line.stroke()
      default: break
      }
    }
  }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) { if let n = number(at: convert(event.locationInWindow, from: nil)) { go(n) } }
}
