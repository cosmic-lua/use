import AppKit

/// The tag of a column. Only a strip of it is in sight. All of it appears while the mouse is on the strip or the cursor is in the tag, and covers the tag of
/// the page, so that no window moves. The tag of a column without windows is always in sight.
final class ColumnView: Plain, Owner {
  static let strip: CGFloat = 8
  let id: String
  weak var page: Page?
  let handle: Handle
  private(set) lazy var tag_ = Tag(look: handle.look, owner: self)
  private let under = Plain()
  private var over = false, wait: Timer?
  /// The place of the column on the page, and whether it has windows.
  var place = NSRect.zero, full = false
  /// The window where the person was last.
  weak var last: WindowView?

  init(id: String, page: Page) {
    self.id = id; self.page = page; handle = Handle(look: page.look)
    super.init(frame: .zero)
    for one in [handle, tag_, under] { addSubview(one) }
    handle.pressed = { [weak self] event in if let self { self.page?.drag(self.id, event) } }
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    dress()
  }
  required init?(coder: NSCoder) { fatalError() }
  func dress() { guard let look = page?.look else { return }; color = look.column; under.color = look.line; handle.look = look; tag_.look = look }

  var active: Bool { true }
  var open: Bool { !full || over || tag_.isFocused }
  var barHeight: CGFloat { tag_.height(in: max(place.width - 34, 60)) + 1 }
  /// Takes its place: at the top of the column, or over the tag of the page.
  func stand() {
    let high = open ? barHeight : Self.strip
    frame = NSRect(x: place.minX, y: full ? place.minY + Self.strip - high : place.minY, width: place.width, height: high)
    handle.isHidden = !open; tag_.isHidden = !open
    let wide = max(16, handle.label.count * 7 + 8)
    handle.frame = NSRect(x: 12, y: 6 + ((handle.look.tall - 14) / 2).rounded(), width: CGFloat(wide), height: 14)
    tag_.setFrameOrigin(NSPoint(x: 12 + CGFloat(wide), y: 0)); under.frame = NSRect(x: 0, y: high - 1, width: place.width, height: 1)
  }
  override func mouseEntered(with event: NSEvent) { wait = .scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in self?.over = true; self?.stand() } }
  override func mouseExited(with event: NSEvent) { wait?.invalidate(); over = false; stand() }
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

/// The numbers of the columns. Those in view stand out. A press goes to a column, and a window that is dropped on a number moves to that column.
final class Numbers: Plain {
  struct One: Equatable { let state: String?, seen: Bool }
  /// The sign for a column out of view, by the most urgent state of its programs.
  static let signs = [("blocked", "?"), ("error", "!"), ("done", "✓"), ("working", "…")]
  var look: Look { didSet { needsDisplay = true } }
  var all: [One] = [] { didSet { if all != oldValue { needsDisplay = true } } }
  /// Whether a window is dragged, for which there is also the number of a new column, and the number under it.
  var dragging = false { didSet { needsDisplay = true } }
  var onto: Int? { didSet { needsDisplay = true } }
  var go: (Int) -> Void = { _ in }
  init(look: Look) { self.look = look; super.init(frame: .zero) }
  required init?(coder: NSCoder) { fatalError() }

  private var words: [String] { all.enumerated().map { n, one in "\(n + 1)\(one.seen ? "" : Self.signs.first { $0.0 == one.state }?.1 ?? "")" } + (dragging ? ["\(all.count + 1)"] : []) }
  private func string(_ word: String, _ color: NSColor) -> NSAttributedString { NSAttributedString(string: word, attributes: [.font: look.mono, .foregroundColor: color]) }
  private var boxes: [NSRect] {
    var x = 0.0
    return words.map { let width = max(22, string($0, look.ink).size().width.rounded(.up) + 12); defer { x += width }; return NSRect(x: x, y: 6, width: width, height: look.tall) }
  }
  var wide: CGFloat { all.count > 1 || dragging ? (boxes.last?.maxX ?? 0) + 8 : 0 }
  /// Returns the number at a point of this view, from 1.
  func number(at point: NSPoint) -> Int? { boxes.firstIndex { $0.contains(point) }.map { $0 + 1 } }
  override func draw(_ dirty: NSRect) {
    super.draw(dirty)
    for (n, (word, box)) in zip(words, boxes).enumerated() {
      let seen = n < all.count && all[n].seen, here = onto == n + 1, words = string(word, here ? look.paper : seen ? look.ink : look.soft), edge = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
      if here { look.link.setFill(); edge.fill() } else if seen { look.tag.setFill(); edge.fill(); look.line.setStroke(); edge.stroke() }
      let size = words.size(); words.draw(at: NSPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2))
    }
  }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) { if let n = number(at: convert(event.locationInWindow, from: nil)) { go(n) } }
}
