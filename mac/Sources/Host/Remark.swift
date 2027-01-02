import CoreGraphics
import Foundation

/// An open comment on words of a window (`Remark` in static/home/lib/host.tl).
public typealias Remark = Message.Remark

extension Message.Remark {
  /// Moves the words behind a change of the text, as those of a mark.
  public mutating func edited(at: Int, was: Int, now: Int) { on.edited(at: at, was: was, now: now) }
}

/// The view of an app that shows one comment: a line such as `◂ you: is this still true? (2)`, of which a press opens the comment in a window.
public protocol RemarkSign: AnyObject {
  /// The place in the text, or nil if the window does not show it.
  var place: CGRect? { get }
  /// Shows a comment with its left end at `left` and its middle at `middle`. With `wide`, the line has at most that width, and without it, only the sign stands there.
  func shows(_ one: Remark, left: CGFloat, middle: CGFloat, tall: CGFloat, wide: CGFloat?)
  /// Is called when the window does not show the comment.
  func leaves()
}

/// Shows the open comments on a window beside their words. The program holds the comments (static/home/lib/sheet.tl). This is the native form of
/// static/comments.js, for both apps.
public final class Remarks<Sign: RemarkSign> {
  /// The space before a comment, and the least width that its words need. With less, only its sign shows.
  private static var before: CGFloat { 10 }
  private static var least: CGFloat { 90 }
  private let waits: () -> Void
  private var all: [Remark] = [], signs: [String: Sign] = [:]
  /// `waits` asks for a new layout of the window.
  public init(_ waits: @escaping () -> Void) { self.waits = waits }

  /// Takes the comments from the program.
  public func set(_ new: [Remark]) { if new.isEmpty && all.isEmpty { return }; all = new; waits() }
  public func edited(at: Int, was: Int, now: Int) { for n in all.indices { all[n].edited(at: at, was: was, now: now) } }
  /// Puts the comments at their places again, with the next layout of the window.
  public func again() { if !all.isEmpty { waits() } }
  /// The comments that the window shows, in the order of their words, and whether one is at a point of the text.
  public var visible: [(id: String, sign: Sign)] { order.compactMap { one in signs[one.id].flatMap { $0.place == nil ? nil : (one.id, $0) } } }
  public func holds(_ point: CGPoint) -> Bool { signs.values.contains { $0.place?.contains(point) == true } }
  private var order: [Remark] { all.sorted { $0.on.from < $1.on.from } }

  /// Puts each comment after the end of the line of its words, where `seat` and `end` have that line, and `edge` is the end of its space. If the line has no
  /// space there, the comment stands at the edge. `step` is the width of a sign without words, and `tall` the height of a line.
  public func place(edge: CGFloat, step: CGFloat, tall: CGFloat, seat: (Remark) -> Int?, end: (Int) -> CGPoint, make: () -> Sign) {
    if all.isEmpty && signs.isEmpty { return }
    for (id, sign) in signs where !all.contains(where: { $0.id == id }) { sign.leaves(); signs[id] = nil }
    var lines: [(at: Int, all: [Remark])] = []
    for one in order {
      guard let at = seat(one) else { signs[one.id]?.leaves(); continue }
      if let n = lines.firstIndex(where: { $0.at == at }) { lines[n].all.append(one) } else { lines.append((at, [one])) }
    }
    let ends = lines.map { end($0.at) }
    for (n, line) in lines.enumerated() {
      let from = min(ends[n].x + Self.before, edge - step), each = (edge - from) / CGFloat(line.all.count), short = each < Self.least
      // A press on a comment is not for the one of a line near it.
      let tall = ends.indices.reduce(tall) { $1 == n || ends[$1].y == ends[n].y ? $0 : min($0, abs(ends[$1].y - ends[n].y)) }
      for (k, one) in line.all.enumerated() {
        let sign = signs[one.id] ?? make(); signs[one.id] = sign
        sign.shows(one, left: from + CGFloat(k) * (short ? step : each), middle: ends[n].y, tall: tall, wide: short ? nil : each - Self.before)
      }
    }
  }
}

extension Array where Element: Laid {
  /// Returns the last letter of the paragraph with the letter `at`, after which a comment on that letter stands. In a table, a code block and other boxes, that
  /// is the last one of the whole element.
  public func paragraph(_ at: Int) -> Int? {
    var start = 0
    for part in self {
      let past = start + part.paper.text.length; if at >= past { start = past; continue }
      let lines = part.paper.lines; guard let line = lines.first(where: { NSLocationInRange(at - start, $0.range) }) else { return nil }
      return start + NSMaxRange((part.node.has("block") || line.boxes.contains { $0.kind != .quote } ? lines.last! : line).range) - 1
    }
    return nil
  }
  /// The last letter of the first element in sight, after which a comment on the whole text stands.
  public var head: Int? {
    var start = 0
    for part in self { if let last = part.paper.lines.last { return start + NSMaxRange(last.range) - 1 }; start += part.paper.text.length }
    return nil
  }
}

extension Canvas {
  /// Returns the letter of the shown text after which a comment stands, or its length for the end, or nil if the window does not show the words. `closed` are the
  /// closed sections of the source, `letters` the rendered text, `head` the place of a comment on the whole text, and `paragraph` returns that of one on a letter.
  public func seat(_ one: Remark, closed: [Section], letters: Letters?, head: Int?, paragraph: (Int) -> Int?) -> Int? {
    if one.on.lost { return nil }
    guard let letters else {
      let source = text as NSString, past = min(one.on.to, source.length), rest = source.range(of: "\n", range: NSRange(location: past, length: source.length - past)).location, end = rest == NSNotFound ? source.length : rest
      return closed.contains { $0.hides(end) } ? nil : end
    }
    if one.on.picture == true, let box = one.on.to > one.on.from ? pictures.first(where: { $0.range.location == one.on.from })?.box : picture { return paragraph(nearest(CGPoint(x: box.midX, y: box.midY))) }
    if one.on.to <= one.on.from { return head }
    return letters.shows(one.on.range).flatMap { paragraph(NSMaxRange($0) - 1) }
  }
}
