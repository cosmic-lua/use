import CoreGraphics
import Foundation

/// A mark that the person or a program drew on a window, as the program sends it: `Host.Mark` in static/home/lib/host.tl. The program decides on which words
/// a mark is. Only a host knows where these words stand, so it gives the mark its place.
public typealias Mark = Message.Mark

extension Message.Spot {
  public var range: NSRange { NSRange(location: max(from, 0), length: max(to - from, 0)) }
  /// Whether the words are gone, until the program sends the mark again.
  public var lost: Bool { from < 0 }
  mutating func edited(at: Int, was: Int, now: Int) {
    if to <= from { return }
    (from, to) = moved((from, to), at: at, was: was, now: now); if to <= from { (from, to) = (-1, -1) }
  }
}

extension Message.Mark {
  /// Moves the words behind a change of the text. If that is not enough, the program sends the marks again.
  public mutating func edited(at: Int, was: Int, now: Int) {
    on.edited(at: at, was: was, now: now); to?.edited(at: at, was: was, now: now)
  }

  /// Returns the shape of the mark. `on` and `end` are the present rectangles of its words and of those at the end of an arrow.
  public func placed(on: CGRect, end: CGRect? = nil) -> Placed {
    let end = end ?? on
    func scale(_ spot: Message.Spot, _ box: CGRect) -> Double { if let wide = spot.wide, wide > 0, box.width > 0 { return Double(box.width) / wide }; return 1 }
    var out = Placed(kind, id: id); out.text = text ?? ""; out.lines = lines ?? []; out.pale = pale == true
    if let path { let part = scale(self.on, on); out.strokes = Placed.strokes(path).map { $0.map { CGPoint(x: on.minX + $0.x * part, y: on.minY + $0.y * part) } }; return out }
    if let points {
      out.points = points.filter { $0.count == 4 }.enumerated().map { (n, one) -> CGPoint in
        let last = n > 0 && kind == .arrow, box = last ? end : on, part = scale(last ? to ?? self.on : self.on, box)
        let x = Double(box.minX) + one[0] * Double(box.width) + one[2] * part, y = Double(box.minY) + one[1] * Double(box.height) + one[3] * part
        return CGPoint(x: x, y: y)
      }
      if kind == .box, out.points.count == 2 { out.points[1] = CGPoint(x: max(out.points[1].x, out.points[0].x + 6), y: max(out.points[1].y, out.points[0].y + 6)) }
      return out
    }
    // Without points, the arrow goes from the side of the one words to the near side of the others.
    let right = end.minX > on.maxX, down = end.minY > on.maxY, level = !down && end.maxY > on.minY
    out.points = level ? [CGPoint(x: right ? on.maxX + 3 : on.minX - 3, y: on.midY), CGPoint(x: right ? end.minX - 5 : end.maxX + 5, y: end.midY)]
      : [CGPoint(x: on.midX, y: down ? on.maxY : on.minY), CGPoint(x: end.midX, y: down ? end.minY - 3 : end.maxY + 3)]
    return out
  }
}

/// A mark with a place on a window. All numbers are points from the start of the text, before a scroll.
public struct Placed: Sendable {
  public var id: String?, kind: Message.Shape, points: [CGPoint] = [], strokes: [[CGPoint]] = [], text = "", lines: [String] = [], pale = false
  public init(_ kind: Message.Shape, id: String? = nil, _ points: [CGPoint] = []) { self.kind = kind; self.id = id; self.points = points }

  /// Returns the mark after a drag by `x` and `y`, of the whole mark or of the one point that `end` names: a corner of a box (0 to 3, from the top left
  /// around it) or an end of an arrow.
  public func dragged(_ x: Double, _ y: Double, end: Int? = nil) -> Placed {
    var out = self; let move = { (at: CGPoint) in CGPoint(x: at.x + x, y: at.y + y) }
    guard let end, points.count == 2 else { out.points = points.map(move); out.strokes = strokes.map { $0.map(move) }; return out }
    if kind == .arrow { out.points[end] = move(points[end]); return out }
    var (a, b) = (points[0], points[1])
    if end == 0 || end == 3 { a.x += x } else { b.x += x }
    if end < 2 { a.y += y } else { b.y += y }
    out.points = [CGPoint(x: min(a.x, b.x), y: min(a.y, b.y)), CGPoint(x: max(a.x, b.x), y: max(a.y, b.y))]; return out
  }
  /// The points by which the person can drag a part of the mark.
  public var ends: [CGPoint] {
    guard points.count == 2 else { return [] }; let (a, b) = (points[0], points[1])
    return kind == .arrow ? points : kind == .box ? [a, CGPoint(x: b.x, y: a.y), b, CGPoint(x: a.x, y: b.y)] : []
  }
  /// How far each end of the mark reaches: a third of the sides of a box, or of the length of an arrow.
  public var room: CGSize {
    guard points.count == 2 else { return .zero }; let x = abs(points[1].x - points[0].x), y = abs(points[1].y - points[0].y), long = hypot(x, y)
    return kind == .arrow ? CGSize(width: long / 3, height: long / 3) : CGSize(width: x / 3, height: y / 3)
  }
  /// The two lines at the end of an arrow, as one from side to side.
  public var head: [CGPoint] {
    guard kind == .arrow, points.count == 2 else { return [] }
    let (a, b) = (points[0], points[1]), turn = atan2(b.y - a.y, b.x - a.x), long = min(12, hypot(b.x - a.x, b.y - a.y) / 2)
    func side(_ by: CGFloat) -> CGPoint { let x = b.x - long * cos(turn + by), y = b.y - long * sin(turn + by); return CGPoint(x: x, y: y) }
    return [side(0.5), b, side(-0.5)]
  }
  /// The first and the last height of the mark.
  public var span: (top: Double, bottom: Double) { let all = (points + strokes.joined()).map { Double($0.y) }; return (all.min() ?? 0, all.max() ?? 0) }

  private static func number(_ value: Double) -> Double { (value * 10).rounded() / 10 }
  /// Reads the lines of a pen, `M1 2L3 4`.
  static func strokes(_ path: String) -> [[CGPoint]] {
    path.split(separator: "M").map { line in
      let all = line.split { !($0.isNumber || $0 == "." || $0 == "-") }.compactMap { Double($0) }
      return stride(from: 0, to: all.count - 1, by: 2).map { CGPoint(x: all[$0], y: all[$0 + 1]) }
    }
  }
  /// Returns what the program gets: `Host.Stroke`. `near` has the words around the mark, and `moved` is the end of an arrow that the person moved, 1 or 2. The
  /// words of the other end have the rectangle `stays`.
  public func stroke(near: Near, moved: Int? = nil, stays: CGRect? = nil) -> [String: Any] {
    var out: [String: Any] = ["kind": kind.rawValue, "near": near.json]
    if let id { out["id"] = id }
    if kind == .text { out["text"] = text }
    if kind == .pen { out["path"] = strokes.map { "M" + $0.map { "\(Self.number($0.x)) \(Self.number($0.y))" }.joined(separator: "L") }.joined() } else { out["points"] = points.flatMap { [Self.number($0.x), Self.number($0.y)] } }
    if let moved { out["moved"] = moved; if let stays { out[moved == 1 ? "to" : "on"] = [stays.minX, stays.minY, stays.width, stays.height].map { Self.number($0) } } }
    return out
  }
}

/// A part of the source, from the position `at`, and the words of it that a window shows, each with its rectangle.
public struct Near {
  public var at = 0, text = "", words: [(range: NSRange, box: CGRect)] = []
  public init() {}
  private static let word = try! NSRegularExpression(pattern: "[\\p{L}\\p{N}_]+")
  /// Takes the words of a part of `source`, and `pictures`, each with its place in the source. `box` returns the rectangle of a part, or nil if it is not visible.
  public init(_ source: NSString, _ part: NSRange, pictures: [(range: NSRange, box: CGRect)] = [], box: (NSRange) -> CGRect?) {
    let part = source.rangeOfComposedCharacterSequences(for: part), own = pictures.filter { NSIntersectionRange($0.range, part) == $0.range }
    at = part.location; text = source.substring(with: part)
    words = Self.word.matches(in: source as String, range: part).compactMap { one in own.contains { NSLocationInRange(one.range.location, $0.range) } ? nil : box(one.range).map { (one.range, $0) } } + own
    words.sort { $0.range.location < $1.range.location }
  }
  var json: [String: Any] {
    ["at": at, "text": text, "words": words.map { ["from": $0.range.location - at, "to": NSMaxRange($0.range) - at, "x": $0.box.minX, "y": $0.box.minY, "w": $0.box.width, "h": $0.box.height] }]
  }
}
