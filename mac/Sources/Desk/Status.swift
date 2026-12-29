import AppKit
import Host

/// The words at the right end of a tag. A link in them that begins with `!` runs a command, and looks like a button.
final class Status: Plain {
  var pieces: [Piece] = [] { didSet { if pieces != oldValue { needsDisplay = true } } }
  var look: Look { didSet { needsDisplay = true } }
  /// Whether the word `comment` stands at the end: the tag has the words of a comment.
  var comment = false { didSet { needsDisplay = true } }
  private var all: [Piece] { comment ? pieces + [Piece(text: pieces.isEmpty ? "comment" : "  comment")] : pieces }
  /// Whether it lists the matches of a completion.
  var completes: Bool { pieces.contains { $0.link?.hasPrefix("!Complete") == true } }
  /// Follows a link.
  var follow: (Piece, NSEvent) -> Void = { _, _ in }
  init(look: Look) { self.look = look; super.init(frame: .zero) }
  required init?(coder: NSCoder) { fatalError() }

  private func string(_ piece: Piece, comment: Bool = false) -> NSAttributedString {
    NSAttributedString(string: piece.text, attributes: [.font: look.mono, .foregroundColor: comment ? look.link : piece.link == nil || piece.link!.hasPrefix("!") ? look.ink : look.link])
  }
  private var boxes: [NSRect] {
    var x = 0.0
    return all.map { let gap = $0.link?.hasPrefix("!") == true ? 7.0 : 0, width = string($0).size().width.rounded(.up) + 2 * gap; defer { x += width }; return NSRect(x: x, y: 6, width: width, height: look.tall) }
  }
  /// The width of all words, with the space at their right.
  var wide: CGFloat { all.isEmpty ? 0 : boxes.last!.maxX + 12 }
  override func draw(_ dirty: NSRect) {
    super.draw(dirty)
    for (n, (piece, box)) in zip(all, boxes).enumerated() {
      let button = piece.link?.hasPrefix("!") == true, words = string(piece, comment: comment && n == pieces.count)
      if button { look.tag.setFill(); look.line.setStroke(); let edge = NSBezierPath(rect: box.insetBy(dx: 0.5, dy: 0.5)); edge.fill(); edge.stroke() }
      let high = words.size().height, at = NSPoint(x: box.minX + (button ? 7 : 0), y: box.minY + (box.height - high) / 2)
      if button || box.maxX <= bounds.width { words.draw(at: at); continue }
      // Words that do not fit end with an ellipsis, and nothing comes after them.
      let short = NSMutableAttributedString(attributedString: words), style = NSMutableParagraphStyle(); style.lineBreakMode = .byTruncatingTail
      short.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: short.length)); short.draw(in: NSRect(x: at.x, y: at.y, width: max(bounds.width - 12 - at.x, 0), height: high + 1)); break
    }
  }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    if let (piece, _) = zip(pieces, boxes).first(where: { $0.0.link != nil && $0.1.contains(point) }) { follow(piece, event) }
  }
  override func resetCursorRects() { for (piece, box) in zip(pieces, boxes) where piece.link != nil { addCursorRect(box, cursor: .pointingHand) } }
}
