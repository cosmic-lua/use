import CoreGraphics
import Foundation

/// An open comment on words of a window (`Remark` in static/home/lib/host.tl).
public typealias Remark = Message.Remark

extension Message.Remark {
  /// Moves the words behind a change of the text, as those of a mark.
  public mutating func edited(at: Int, was: Int, now: Int) { on.edited(at: at, was: was, now: now) }
}

/// The place of a comment: a paragraph of the rendered text, by its element and its number, a line of the source, by its line break, or the end of the source.
public enum Seat: Hashable { case part(Int, Int), line(Int), end }

/// The free space that the groups of comments need below their lines.
public struct Rooms {
  /// The space above a group, and below the last one of a line.
  public static let above: CGFloat = 6, below: CGFloat = 10
  /// The space below paragraphs, in the size of the text, by their element and their number.
  public private(set) var parts: [Int: [Int: Double]] = [:]
  /// The space below lines of the source, by their line break, and below all of it.
  public private(set) var lines: [Int: CGFloat] = [:], foot: CGFloat = 0
  /// `groups` has the heights of the open groups of each place, and `size` is that of the text.
  public init(_ groups: [Seat: [CGFloat]], size: CGFloat) {
    for (at, all) in groups where !all.isEmpty {
      let high = all.reduce(Self.below) { $0 + $1 + Self.above }
      switch at { case .part(let n, let k): parts[n, default: [:]][k] = Double(high / size); case .line(let end): lines[end] = high; case .end: foot = high }
    }
  }
}

/// An element of a rendered text that an app has put on the screen.
public protocol Laid { var node: Node { get }; var paper: Paper { get } }

extension Array where Element: Laid {
  /// Returns the element that has the letter `at`, and the number of the paragraph below which a comment on it stands, or -1 for below the whole element.
  public func paragraph(_ at: Int) -> Seat? {
    var start = 0
    for (n, part) in enumerated() {
      let past = start + part.paper.text.length; if at >= past { start = past; continue }
      let lines = part.paper.lines.filter { !$0.free }; guard let k = lines.firstIndex(where: { NSLocationInRange(at - start, $0.range) }) else { return nil }
      return .part(n, part.node.has("block") || lines[k].boxes.contains { $0.kind != .quote } ? -1 : k)
    }
    return nil
  }
  /// The place of a comment on the whole text: below the first element in sight.
  public var head: Seat? { firstIndex { $0.paper.text.length > 0 }.map { .part($0, -1) } }
  /// Returns the last letter of a paragraph, and that of the free space below it.
  public func ends(_ n: Int, _ k: Int) -> (last: Int, free: Int?)? {
    guard indices.contains(n) else { return nil }
    let start = self[..<n].reduce(0) { $0 + $1.paper.text.length }, all = self[n].paper.lines, own = all.indices.filter { !all[$0].free }; guard let at = k < 0 ? own.last : own.indices.contains(k) ? own[k] : nil else { return nil }
    return (start + NSMaxRange(all[at].range) - 1, at + 1 < all.count && all[at + 1].free ? start + all[at + 1].range.location : nil)
  }
}

extension Canvas {
  /// Returns the place of a comment, or nil if the window does not show its words. `closed` are the closed sections of the source, `letters` the rendered text,
  /// `head` the place of a comment on the whole text, and `paragraph` returns the place of one on a letter.
  public func seat(_ one: Remark, closed: [Section], letters: Letters?, head: Seat?, paragraph: (Int) -> Seat?) -> Seat? {
    if one.on.lost { return nil }
    guard let letters else {
      let source = text as NSString, past = min(one.on.to, source.length), rest = source.range(of: "\n", range: NSRange(location: past, length: source.length - past)).location, end = rest == NSNotFound
      return closed.contains { $0.hides(end ? source.length : rest) } ? nil : end ? .end : .line(rest)
    }
    if one.on.picture == true, let box = one.on.to > one.on.from ? pictures.first(where: { $0.range.location == one.on.from })?.box : picture { return paragraph(nearest(CGPoint(x: box.midX, y: box.midY))) }
    if one.on.to <= one.on.from { return head }
    return letters.shows(one.on.range).flatMap { paragraph(NSMaxRange($0) - 1) }
  }
}
