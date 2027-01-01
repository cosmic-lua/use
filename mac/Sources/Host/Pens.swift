import CoreGraphics
import Foundation

/// A window on which the person draws and comments. It knows where its words stand now.
public protocol Canvas: AnyObject {
  /// The source of the text, and whether the window shows the rendered text.
  var text: String { get }
  var rendered: Bool { get }
  /// The picture that is the whole text of the window, if there is one, and the pictures of the rendered text, each with its part of the source.
  var picture: CGRect? { get }
  var pictures: [(range: NSRange, box: CGRect)] { get }
  /// Returns the rectangle of a part of the source in the text, or nil if the window does not show it.
  func box(_ part: NSRange) -> CGRect?
  /// Returns the letter of the shown text that is nearest to a point, and the position in the source of such a letter.
  func nearest(_ point: CGPoint) -> Int
  func source(of letter: Int) -> Int
  /// The width of the text.
  var wide: CGFloat { get }
  /// The colors and the font of the marks.
  var brush: Pens.Brush { get }
  /// Writes a line of `ctl`, and returns the number of its call.
  func tells(_ line: String) -> Int
}

extension Canvas {
  /// Returns the words near the part of the text from `top` to `bottom`.
  public func near(_ top: Double, _ bottom: Double) -> Near {
    let source = text as NSString; if let picture { var one = Near(); one.words = [(NSRange(), picture)]; return one }
    // One word above and one below are enough, but beside a table the nearest letter can be in another row.
    let ends = [CGPoint(x: 0, y: top - 30), CGPoint(x: wide, y: bottom + 30)].map { self.source(of: nearest($0)) }, from = max(ends.min()! - 200, 0), to = min(ends.max()! + 200, source.length)
    return Near(source, NSRange(location: from, length: max(to - from, 0)), pictures: pictures, box: box)
  }
  /// Returns the place of some words, without a size for the start of the text, or nil if the window does not show them.
  public func box(_ spot: Message.Spot) -> CGRect? {
    if spot.lost { return nil }
    if spot.picture == true, let box = spot.to > spot.from ? pictures.first(where: { $0.range.location == spot.from })?.box : picture { return box }
    if spot.to <= spot.from { return .zero }
    // In the source, a program's mark on a picture is on its words.
    let words = spot.picture != true || (!rendered && spot.wide == nil)
    return words ? box(spot.range) : nil
  }
}

/// The marks on a window, and what the person draws there. The program holds them (static/home/lib/drawing.tl). Both apps use this: a view of the app only
/// passes on the pointer and the keys, and has the field for a text.
public final class Pens {
  /// The colors of the marks, and the sizes of the font of their texts. `wide` returns the width of a line.
  public struct Brush {
    public var pen: CGColor, paper: CGColor, ascender, descender, size: CGFloat, wide: (String) -> CGFloat
    public init(pen: CGColor, paper: CGColor, ascender: CGFloat, descender: CGFloat, size: CGFloat, wide: @escaping (String) -> CGFloat) { self.pen = pen; self.paper = paper; self.ascender = ascender; self.descender = descender; self.size = size; self.wide = wide }
    var row: CGFloat { (size * 1.3).rounded() }
  }
  /// The place of a text that the person writes, and the mark that has it already.
  public struct Words { public var at: CGPoint, mark: Mark? }

  private unowned let on: Canvas
  /// How near to a point the pointer must be. A finger is less exact than a mouse.
  private let reach: CGFloat
  public private(set) var marks: [Mark] = [], tool: Message.Shape?
  /// The id of the selected mark.
  public private(set) var chosen: String?
  /// The mark that the pointer draws or moves now, and those that the program has not taken yet, each with the number of its call.
  private var draws: Placed?, asked: [(n: Int, mark: Placed)] = []
  /// Is called when the marks look different.
  public var changed: () -> Void = {}
  public init(_ on: Canvas, reach: CGFloat) { self.on = on; self.reach = reach }

  // MARK: The program

  /// Takes the marks and the name of the tool from the program. Returns whether the tool is another one.
  public func set(_ marks: [Mark], _ tool: Message.Shape?) -> Bool {
    let other = tool != self.tool
    self.marks = marks; if !marks.contains(where: { $0.id == chosen }) { chosen = nil }
    if other && tool == nil { chosen = nil; draws = nil; drag = nil; rubbed = [] }
    self.tool = tool; changed(); return other
  }
  /// The program has done all calls up to the number `n`.
  public func did(_ n: Int) { if !asked.isEmpty { asked.removeAll { $0.n <= n }; changed() } }
  /// Is called when `was` units at `at` of the source become `now` units.
  public func edited(at: Int, was: Int, now: Int) { for n in marks.indices { marks[n].edited(at: at, was: was, now: now) }; changed() }
  /// Whether there is nothing to show and nothing to draw.
  public var rests: Bool { marks.isEmpty && asked.isEmpty && tool == nil }

  // MARK: The shapes

  private func placed(_ mark: Mark) -> Placed? {
    guard let its = on.box(mark.on) else { return nil }
    guard let to = mark.to else { return mark.placed(on: its) }
    return on.box(to).map { mark.placed(on: its, end: $0) }
  }
  /// All marks as they are now, also those that the program does not have yet.
  public var all: [Placed] {
    let late = asked.map(\.mark) + (draws.map { [$0] } ?? [])
    return marks.compactMap { one in late.contains { $0.id == one.id } ? nil : placed(one) } + late.enumerated().filter { n, one in one.id == nil || !late[(n + 1)...].contains { $0.id == one.id } }.map(\.element)
  }
  private func path(_ mark: Placed, _ brush: Brush) -> CGPath {
    let out = CGMutablePath()
    switch mark.kind {
    case .pen: for line in mark.strokes where !line.isEmpty { out.addLines(between: line) }
    case .arrow: out.addLines(between: mark.points); out.addLines(between: mark.head)
    case .box: if mark.points.count == 2 { let box = CGRect(x: mark.points[0].x, y: mark.points[0].y, width: mark.points[1].x - mark.points[0].x, height: mark.points[1].y - mark.points[0].y), round = min(4, box.width / 2, box.height / 2); out.addRoundedRect(in: box, cornerWidth: round, cornerHeight: round) }
    case .text: out.addRect(paper(mark, brush))
    case .comment, .erase: break
    }
    return out
  }
  /// The lines of a text, and the paper behind them, so that they can be read over other text.
  private func words(_ mark: Placed) -> [String] { mark.lines.isEmpty ? [mark.text] : mark.lines }
  private func paper(_ mark: Placed, _ brush: Brush) -> CGRect {
    let all = words(mark), at = mark.points.first ?? .zero
    return CGRect(x: at.x - 5, y: at.y - brush.ascender - 3, width: (all.map(brush.wide).max() ?? 0) + 10, height: brush.ascender - brush.descender + brush.row * CGFloat(all.count - 1) + 6)
  }
  /// Draws the marks. The context counts from the start of the text. `write` draws a line of a text, whose top left is at a point.
  public func draw(in context: CGContext, write: (String, CGPoint) -> Void) {
    let brush = on.brush; context.setLineCap(.round); context.setLineJoin(.round)
    for mark in all {
      context.saveGState(); defer { context.restoreGState() }
      let mine = mark.id != nil && mark.id == chosen, path = path(mark, brush)
      if mark.pale { context.setAlpha(0.4); context.setLineDash(phase: 0, lengths: [2, 6]) }
      if let id = mark.id, rubbed.contains(id) { context.setAlpha(0.25) }
      context.setStrokeColor(brush.pen); context.setFillColor(brush.paper)
      if mine { context.saveGState(); context.setShadow(offset: .zero, blur: 6, color: brush.pen) }
      context.addPath(path)
      if mark.kind == .text {
        context.setLineWidth(1); context.drawPath(using: .fillStroke); let at = mark.points.first ?? .zero
        if mine { context.restoreGState() }
        for (n, line) in words(mark).enumerated() { write(line, CGPoint(x: at.x, y: at.y - brush.ascender + CGFloat(n) * brush.row)) }
      } else { context.setLineWidth(2.5); context.strokePath(); if mine { context.restoreGState() } }
      if mine { context.setLineDash(phase: 0, lengths: []); context.setLineWidth(2); for end in mark.ends { context.addEllipse(in: CGRect(x: end.x - 5, y: end.y - 5, width: 10, height: 10)); context.drawPath(using: .fillStroke) } }
    }
  }
  /// Returns the mark at a point of the text, the last one first.
  private func under(_ point: CGPoint) -> Placed? {
    let brush = on.brush
    return all.last { mark in let path = path(mark, brush); return mark.id != nil && ((mark.kind == .text && path.contains(point)) || path.copy(strokingWithWidth: 1.5 * reach, lineCap: .round, lineJoin: .round, miterLimit: 1).contains(point)) }
  }

  // MARK: The person

  /// Removes the selected mark.
  public func erases() { if let chosen { _ = on.tells("erase \(chosen)") } }
  /// Ends the selection, or else the drawing.
  public func escapes() { if chosen != nil { chosen = nil; changed() } else { _ = on.tells("draw done") } }

  /// Shows a mark until the program has taken it.
  private func ask(_ mark: Placed, _ stroke: [String: Any]) { let n = on.tells("stroke \(json(stroke))"); asked.append((n, mark)); changed() }
  private func send(_ mark: Placed, end: Int? = nil) {
    let span = mark.span, was = end.flatMap { end in marks.first { $0.id == mark.id }.flatMap { end == 0 ? $0.to : $0.on } }
    ask(mark, mark.stroke(near: on.near(span.top, span.bottom), moved: end.map { $0 + 1 }, stays: was.flatMap { on.box($0) }))
  }

  /// A press of the pointer: the mark under it, the selected mark and its end that it moves, and the points to which it went.
  private struct Drag { var over: Placed?, from: Placed?, end: Int?, trail: [CGPoint], moves = false }
  private var drag: Drag?
  /// The marks that the eraser has crossed since the press, in this order.
  private var rubbed: [String] = []
  private func rubs(from: CGPoint, to: CGPoint) {
    // A fast pointer jumps, so the points between are crossed too.
    let steps = max(Int((hypot(to.x - from.x, to.y - from.y) / 4).rounded(.up)), 1)
    for n in 0...steps {
      let part = CGFloat(n) / CGFloat(steps)
      if let id = under(CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part))?.id, !rubbed.contains(id) { rubbed.append(id) }
    }
  }
  /// The pointer is down at a point of the text. A drag draws, or moves the selected mark or one of its ends. A click selects the mark there.
  public func begins(_ first: CGPoint) {
    let over = under(first), mine = all.first { $0.id != nil && $0.id == chosen }
    // Between the ends of a small mark there is room to move it. Beside a flat box the ends still reach far along its long side.
    let room = mine?.room ?? .zero, far = (mine?.ends ?? []).map { ($0.x - first.x, $0.y - first.y) }
    let near = far.indices.filter { abs(far[$0].0) < min(reach, room.width) && abs(far[$0].1) < min(reach, room.height) && hypot(far[$0].0, far[$0].1) < reach }
    let end = near.min { hypot(far[$0].0, far[$0].1) < hypot(far[$1].0, far[$1].1) }
    drag = Drag(over: over, from: end != nil || (over != nil && over?.id == chosen) ? mine : nil, end: end, trail: [first])
    if tool == .erase && drag?.from == nil { chosen = nil; rubs(from: first, to: first); changed() }
  }
  public func moves(_ to: CGPoint) {
    guard var its = drag else { return }
    its.trail.append(to); its.moves = its.moves || hypot(to.x - its.trail[0].x, to.y - its.trail[0].y) > reach / 3; drag = its
    if tool == .erase && its.from == nil { rubs(from: its.trail[its.trail.count - 2], to: to); changed(); return }
    if its.moves { draws = drawn(its); changed() }
  }
  /// The pointer does something else, such as a scroll.
  public func drops() { drag = nil; rubbed = []; draws = nil; changed() }
  /// The pointer is up, after a second quick click if `twice` is true. Returns the place of the text that the person writes now, if there is one.
  public func ends(twice: Bool) -> Words? {
    guard let its = drag else { return nil }; let first = its.trail[0]
    let gone = rubbed; drag = nil; draws = nil; rubbed = []; if tool == nil { changed(); return nil }
    if tool == .erase && its.from == nil { if !gone.isEmpty { _ = on.tells("erase \(gone.joined(separator: " "))") }; changed(); return nil }
    if its.moves, let mark = drawn(its) { send(mark, end: its.from?.kind == .arrow ? its.end : nil); return nil }
    if twice, let over = its.over, over.kind == .text, let at = over.points.first { return Words(at: at, mark: marks.first { $0.id == over.id }) }
    chosen = its.over?.id; changed()
    return tool == .text && its.over == nil ? Words(at: CGPoint(x: first.x, y: first.y + 5), mark: nil) : nil
  }
  /// Returns the mark for the present place of the pointer.
  private func drawn(_ its: Drag) -> Placed? {
    let first = its.trail[0], to = its.trail.last!
    if let from = its.from { return from.dragged(to.x - first.x, to.y - first.y, end: its.end) }
    switch tool {
    case .pen: var one = Placed(.pen); one.strokes = [its.trail]; return one
    case .arrow: return Placed(.arrow, [first, to])
    case .box: return Placed(.box, [CGPoint(x: min(first.x, to.x), y: min(first.y, to.y)), CGPoint(x: max(first.x, to.x), y: max(first.y, to.y))])
    case .text, .comment, .erase, nil: return nil
    }
  }
  /// Takes what the person wrote at `words`. An empty text removes its mark.
  public func takes(_ text: String, _ words: Words) {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if let mark = words.mark, text == mark.text?.trimmingCharacters(in: .whitespacesAndNewlines) { return }
    if let mark = words.mark { if text.isEmpty { _ = on.tells("erase \(mark.id)") } else if text != mark.text, var now = placed(mark) { now.text = text; now.lines = []; ask(now, ["id": mark.id, "kind": "text", "text": text]) } }
    else if !text.isEmpty { var new = Placed(.text, [words.at]); new.text = text; send(new) }
  }
}
