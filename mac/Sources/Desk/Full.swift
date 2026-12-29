import AppKit

/// The small box over the page with the full time of a relative one. It is there while the mouse is on the time, or after a click until the next one.
/// Nothing moves for it, and it goes when the time moves.
final class Full: Plain {
  private weak var sheet: Sheet?
  private var range = NSRange(), place = NSRect.zero, words = NSAttributedString()
  /// Whether a click opened it, and the time whose box the present press has closed.
  private(set) var stays = false
  private var closed: (sheet: Sheet, range: NSRange)?
  /// The time under the mouse whose box the person has closed.
  private var shut: (sheet: Sheet, range: NSRange)?

  func show(_ range: NSRange, of sheet: Sheet, _ title: String, stays: Bool = false) {
    guard let page = sheet.owner?.page, let box = sheet.boxes(range).first else { return }
    let same = self.sheet === sheet && self.range == range
    if !stays && (same || shut.map { $0.sheet === sheet && $0.range == range } == true) { return }
    self.sheet = sheet; self.range = range; self.stays = stays; place = sheet.convert(box, to: page)
    let look = sheet.look, edge = sheet.owner!.convert(sheet.owner!.bounds, to: page)
    words = NSAttributedString(string: title, attributes: [.font: look.face(look.style.rendered("time") * look.size, bold: false, mono: false), .foregroundColor: look.text])
    let size = words.size(), wide = min(size.width.rounded(.up) + 18, edge.width - 8), high = size.height.rounded(.up) + 8, above = place.minY - 4 - high
    frame = NSRect(x: max(edge.minX + 4, min(place.minX, edge.maxX - wide - 4)), y: above < edge.minY + 4 ? place.maxY + 4 : above, width: wide, height: high)
    if shadow == nil { floats() }; page.addSubview(self, positioned: .above, relativeTo: nil); needsDisplay = true
  }
  func hide() { if superview != nil { removeFromSuperview() }; sheet = nil; stays = false }
  /// Closes the box for the person. It comes again when the mouse has left the time.
  func shuts() { if let sheet { shut = (sheet, range) }; hide() }
  /// Goes if the time is not where it was.
  func stand() {
    guard superview != nil else { return }
    guard let sheet, let page = sheet.owner?.page, sheet.owner?.view === sheet, sheet.window != nil, !sheet.isHiddenOrHasHiddenAncestor, NSMaxRange(range) <= sheet.content.length, case let box = sheet.boxes(range).first.map({ sheet.convert($0, to: page) }), box?.minX == place.minX, box?.maxY == place.maxY else { return hide() }
  }
  /// A press anywhere closes a box that a click opened.
  func pressed() { closed = stays ? sheet.map { ($0, range) } : nil; shuts() }
  /// A click on a time opens its box, or leaves it closed if the same press has closed it.
  func click(_ range: NSRange, of sheet: Sheet, _ title: String) {
    if let closed, closed.sheet === sheet, closed.range == range { return }
    shut = nil; show(range, of: sheet, title, stays: true)
  }
  /// The mouse is on no time.
  func leave() { shut = nil; if !stays { hide() } }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func draw(_ dirty: NSRect) {
    guard let look = sheet?.look else { return }
    let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: look.round, yRadius: look.round); look.paper.setFill(); edge.fill(); look.line.setStroke(); edge.stroke()
    words.draw(with: bounds.insetBy(dx: 9, dy: 4), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
  }
  /// The words, and whether the box is in the window, for a test.
  var said: (words: String, inside: Bool)? { superview == nil ? nil : (words.string, sheet.map { $0.owner!.convert($0.owner!.bounds, to: superview!).contains(frame) } == true) }
}
