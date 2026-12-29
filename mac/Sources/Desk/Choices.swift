import AppKit
import Host

/// The list below `Go` and `Do` in a tag. The program makes it, and says which line is chosen. The view draws it, and reports a click.
final class Choices: Plain {
  /// The tag whose list is in sight.
  private(set) weak var tag_: Tag?
  private var all: [Message.Choice] = [], chosen = 0
  private var over: Int? { didSet { if over != oldValue { needsDisplay = true } } }
  private var look: Look? { tag_?.look }
  private var row: CGFloat { (look?.tall ?? 0) + 6 }

  /// Shows the list of `tag`, or takes it away.
  func show(_ tag: Tag, _ all: [Message.Choice], _ chosen: Int) {
    if all.isEmpty { if tag === tag_ { tag_ = nil; removeFromSuperview() }; return }
    guard let page = tag.owner?.page else { return }
    tag_ = tag; self.all = all; self.chosen = chosen; over = nil
    if superview !== page { page.addSubview(self) } else if page.subviews.last !== self { page.addSubview(self, positioned: .above, relativeTo: nil) }
    if shadow == nil { floats() }; stand(); needsDisplay = true
  }
  /// Takes its place below the first letter of the line, or above the tag if there is no room below.
  func stand() {
    guard let page = superview, let tag_ else { return }
    let its = tag_.convert(tag_.bounds, to: page), low = its.minY + tag_.high
    let want = all.map { words($0.text, tag_.look.ink).size().width + ($0.note.map { words($0, tag_.look.ink).size().width + 24 } ?? 0) + 26 }.max() ?? 0
    let wide = min(max(want.rounded(.up), 340), 640, page.bounds.width - 8), tall = CGFloat(all.count) * row + 10
    frame = NSRect(x: max(4, min(its.minX - 1, page.bounds.width - wide - 4)), y: low + 2 + tall > page.bounds.height ? max(4, its.minY - tall) : low + 2, width: wide, height: tall)
  }
  private func words(_ text: String, _ color: NSColor) -> NSAttributedString {
    let style = NSMutableParagraphStyle(); style.lineBreakMode = .byTruncatingTail
    return NSAttributedString(string: text, attributes: [.font: look!.mono, .foregroundColor: color, .paragraphStyle: style])
  }
  private func box(_ n: Int) -> NSRect { NSRect(x: 5, y: 5 + CGFloat(n) * row, width: bounds.width - 10, height: row) }
  override func draw(_ dirty: NSRect) {
    guard let look else { return }
    let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: look.round, yRadius: look.round); look.paper.setFill(); edge.fill(); look.line.setStroke(); edge.stroke()
    for (n, one) in all.enumerated() {
      let box = box(n), here = n + 1 == chosen
      if here || n == over { (here ? look.pick : look.tag).setFill(); NSBezierPath(roundedRect: box, xRadius: look.round, yRadius: look.round).fill() }
      let text = words(one.text, here ? look.ink : one.here == true ? look.link : look.text), room = box.width - 16, wide = min(text.size().width.rounded(.up), room), y = box.minY + ((row - text.size().height) / 2).rounded()
      text.draw(in: NSRect(x: box.minX + 8, y: y, width: wide, height: row))
      guard let note = one.note, room - wide > 40 else { continue }
      let end = words(note, look.soft), its = min(end.size().width.rounded(.up), room - wide - 24)
      end.draw(in: NSRect(x: box.maxX - 8 - its, y: y, width: its, height: row))
    }
  }

  private func line(at event: NSEvent) -> Int? { let point = convert(event.locationInWindow, from: nil); return all.indices.first { box($0).contains(point) } }
  override func updateTrackingAreas() {
    super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
  }
  override func mouseMoved(with event: NSEvent) { over = line(at: event); NSCursor.pointingHand.set() }
  override func mouseExited(with event: NSEvent) { over = nil }
  // A press leaves the cursor in the tag.
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) { if let n = line(at: event) { take(n) } }
  /// Takes a line, as a click on it does.
  func take(_ n: Int) { tag_?.picks(String(n + 1)) }

  /// The lines, for a test.
  var said: (lines: [String], chosen: Int) { (all.map { [$0.text, $0.note ?? ""].joined(separator: "\t") }, chosen) }
}
