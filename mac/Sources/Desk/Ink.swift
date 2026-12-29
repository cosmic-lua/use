import AppKit
import Host

/// Shows the marks on a window, and reports what the person draws. The program holds them (static/home/lib/drawing.tl). This is the native form of
/// static/drawing.js: only what needs the screen. It lies over the text, and lets the mouse through except while the person draws.
final class Ink: NSView, NSTextFieldDelegate {
  private unowned let owner: WindowView
  private(set) var marks: [Mark] = [], tool: Message.Shape?
  /// The id of the selected mark.
  private(set) var chosen: String?
  /// The mark that the pointer draws or moves now, and those that the program has not taken yet, each with the number of its call.
  private var draws: Placed?, asked: [(n: Int, mark: Placed)] = []
  /// The field for a text, its place, and the mark whose text it has.
  private(set) var field: NSTextField?
  private var place_ = CGPoint.zero, mark: Mark?

  init(_ owner: WindowView) { self.owner = owner; super.init(frame: .zero); isHidden = true; clipsToBounds = true }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { tool != nil }
  private var look: Look { owner.body.look }

  // MARK: The program

  /// Takes the marks and the tool from the program.
  func set(_ marks: [Mark], _ name: String?) {
    let tool = name.flatMap(Message.Shape.init(rawValue:)), other = tool != self.tool
    self.marks = marks; if !marks.contains(where: { $0.id == chosen }) { chosen = nil }
    if other && tool == nil { keep(); chosen = nil; draws = nil }
    let had = window?.firstResponder === self
    self.tool = tool; again()
    if other {
      window?.invalidateCursorRects(for: self); owner.tag_.needsDisplay = true
      // The keys are for the marks, also after a click on a tool in the tag.
      if tool != nil, field == nil, owner.page?.current === owner { window?.makeFirstResponder(self) } else if tool == nil, had { window?.makeFirstResponder(owner.view) }
    }
  }
  /// The program has done all calls up to the number `n`.
  func did(_ n: Int) { if !asked.isEmpty { asked.removeAll { $0.n <= n }; again() } }
  /// Is called when `was` units at `at` of the source become `now` units.
  func edited(at: Int, was: Int, now: Int) { for n in marks.indices { marks[n].edited(at: at, was: was, now: now) }; again() }
  /// Draws the marks again, for a text, a size or a scroll that has changed.
  func again() { isHidden = marks.isEmpty && asked.isEmpty && tool == nil; needsDisplay = true; stand() }

  // MARK: Where the marks are

  /// The start of the text in this view.
  private var start: CGPoint { convert(NSPoint.zero, from: owner.view) }
  private func box(_ spot: Message.Spot) -> CGRect? {
    if spot.lost { return nil }
    if spot.picture == true, let box = spot.to > spot.from ? owner.pictures.first(where: { $0.range.location == spot.from })?.box : owner.picture { return box }
    if spot.to <= spot.from { return .zero }
    // In the source, a program's mark on a picture is on its words.
    let words = spot.picture != true || (!owner.rendered && spot.wide == nil)
    return words ? owner.box(spot.range) : nil
  }
  private func placed(_ mark: Mark) -> Placed? {
    guard let on = box(mark.on) else { return nil }
    guard let to = mark.to else { return mark.placed(on: on) }
    return box(to).map { mark.placed(on: on, end: $0) }
  }
  /// All marks as they are now, also those that the program does not have yet.
  var all: [Placed] {
    let late = asked.map(\.mark) + (draws.map { [$0] } ?? [])
    return marks.compactMap { one in late.contains { $0.id == one.id } ? nil : placed(one) } + late.enumerated().filter { n, one in one.id == nil || !late[(n + 1)...].contains { $0.id == one.id } }.map(\.element)
  }

  // MARK: The shapes

  private func path(_ mark: Placed) -> CGPath {
    let out = CGMutablePath()
    switch mark.kind {
    case .pen: for line in mark.strokes where !line.isEmpty { out.addLines(between: line) }
    case .arrow: out.addLines(between: mark.points); out.addLines(between: mark.head)
    case .box: if mark.points.count == 2 { let box = CGRect(x: mark.points[0].x, y: mark.points[0].y, width: mark.points[1].x - mark.points[0].x, height: mark.points[1].y - mark.points[0].y), round = min(4, box.width / 2, box.height / 2); out.addRoundedRect(in: box, cornerWidth: round, cornerHeight: round) }
    case .text: out.addRect(paper(mark))
    case .comment: break
    }
    return out
  }
  private var row: CGFloat { (look.mono.pointSize * 1.3).rounded() }
  /// The lines of a text, and the paper behind them, so that they can be read over other text.
  private func words(_ mark: Placed) -> [NSAttributedString] { (mark.lines.isEmpty ? [mark.text] : mark.lines).map { NSAttributedString(string: $0, attributes: [.font: look.mono, .foregroundColor: look.pen]) } }
  private func paper(_ mark: Placed) -> CGRect {
    let all = words(mark), at = mark.points.first ?? .zero, font = look.mono
    return CGRect(x: at.x - 5, y: at.y - font.ascender - 3, width: (all.map { $0.size().width }.max() ?? 0) + 10, height: font.ascender - font.descender + row * CGFloat(all.count - 1) + 6)
  }
  override func draw(_ dirty: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let start = start; context.translateBy(x: start.x, y: start.y); context.setLineCap(.round); context.setLineJoin(.round)
    for mark in all {
      context.saveGState(); defer { context.restoreGState() }
      let mine = mark.id != nil && mark.id == chosen, path = path(mark)
      if mark.pale { context.setAlpha(0.4); context.setLineDash(phase: 0, lengths: [2, 6]) }
      context.setStrokeColor(look.pen.cgColor); context.setFillColor(look.paper.cgColor)
      if mine { context.saveGState(); context.setShadow(offset: .zero, blur: 6, color: look.pen.cgColor) }
      context.addPath(path)
      if mark.kind == .text {
        context.setLineWidth(1); context.drawPath(using: .fillStroke); let at = mark.points.first ?? .zero
        if mine { context.restoreGState() }
        for (n, line) in words(mark).enumerated() { line.draw(at: NSPoint(x: at.x, y: at.y - look.mono.ascender + CGFloat(n) * row)) }
      } else { context.setLineWidth(2.5); context.strokePath(); if mine { context.restoreGState() } }
      if mine { context.setLineDash(phase: 0, lengths: []); context.setLineWidth(2); for end in mark.ends { context.addEllipse(in: CGRect(x: end.x - 5, y: end.y - 5, width: 10, height: 10)); context.drawPath(using: .fillStroke) } }
    }
  }
  /// Returns the mark at a point of the text, the last one first.
  private func under(_ point: CGPoint) -> Placed? {
    all.last { mark in let path = path(mark); return mark.id != nil && ((mark.kind == .text && path.contains(point)) || path.copy(strokingWithWidth: 14, lineCap: .round, lineJoin: .round, miterLimit: 1).contains(point)) }
  }

  // MARK: The person

  override func hitTest(_ point: NSPoint) -> NSView? { tool == nil ? nil : super.hitTest(point) }
  override func resetCursorRects() { if tool != nil { addCursorRect(bounds, cursor: .crosshair) } }
  override func scrollWheel(with event: NSEvent) { owner.scroll.scrollWheel(with: event) }
  override func keyDown(with event: NSEvent) {
    switch event.keyCode {
    case _ where !event.modifierFlags.intersection([.command, .control, .option]).isEmpty: super.keyDown(with: event)
    case 51, 117: if let chosen { write("erase \(chosen)") }
    case 53: if chosen != nil { chosen = nil; again() } else { write("draw done") }
    default: super.keyDown(with: event)
    }
  }
  private func write(_ line: String) { owner.page?.write("\(owner.id)/ctl", line) }
  /// Shows a mark until the program has taken it.
  private func ask(_ mark: Placed, _ stroke: [String: Any]) { write("stroke \(json(stroke))"); asked.append((owner.page?.calls ?? 0, mark)); again() }
  private func send(_ mark: Placed, end: Int? = nil) {
    let span = mark.span, was = end.flatMap { end in marks.first { $0.id == mark.id }.flatMap { end == 0 ? $0.to : $0.on } }
    ask(mark, mark.stroke(near: owner.near(span.top, span.bottom), moved: end.map { $0 + 1 }, stays: was.flatMap(box)))
  }

  /// Follows the pointer: a drag draws, or moves the selected mark or one of its ends. A click selects the mark there.
  override func mouseDown(with event: NSEvent) {
    guard let tool, let page = owner.page else { return }
    // The program can close the window while the button is down.
    let owner = owner, point = { (event: NSEvent) in owner.view.convert(event.locationInWindow, from: nil) }
    keep(); owner.choose(); window?.makeFirstResponder(self)
    let first = point(event), over = under(first), mine = all.first { $0.id != nil && $0.id == chosen }
    let end = mine?.ends.firstIndex { hypot($0.x - first.x, $0.y - first.y) < 9 }, from = end != nil || (over != nil && over?.id == chosen) ? mine : nil
    var trail = [first], moves = false
    /// Returns the mark for the present place of the pointer.
    func drawn() -> Placed? {
      let to = trail.last!
      if let from { return from.dragged(to.x - first.x, to.y - first.y, end: end) }
      switch tool {
      case .pen: var one = Placed(.pen); one.strokes = [trail]; return one
      case .arrow: return Placed(.arrow, [first, to])
      case .box: return Placed(.box, [CGPoint(x: min(first.x, to.x), y: min(first.y, to.y)), CGPoint(x: max(first.x, to.x), y: max(first.y, to.y))])
      case .text, .comment: return nil
      }
    }
    // The pen needs each point between two frames.
    let joins = NSEvent.isMouseCoalescingEnabled; NSEvent.isMouseCoalescingEnabled = false; defer { NSEvent.isMouseCoalescingEnabled = joins }
    while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
      trail.append(point(next)); moves = moves || hypot(trail.last!.x - first.x, trail.last!.y - first.y) > 3
      if next.type == .leftMouseUp { break }
      if moves { draws = drawn(); again() }
    }
    draws = nil
    // The window can be gone, or the drawing can have ended, while the button was down.
    guard page.windows[owner.id] === owner, self.tool != nil else { return again() }
    if moves, let mark = drawn() { return send(mark, end: from?.kind == .arrow ? end : nil) }
    if event.clickCount > 1, let over, over.kind == .text, let at = over.points.first { return ask(at, marks.first { $0.id == over.id }) }
    chosen = over?.id; again()
    if tool == .text && over == nil { ask(CGPoint(x: first.x, y: first.y + 5), nil) }
  }

  /// Opens a field for a text at a point, or for the text of `mark`.
  private func ask(_ at: CGPoint, _ mark: Mark?) {
    let field = NSTextField(string: mark?.text ?? ""); field.font = look.mono; field.textColor = look.pen; field.backgroundColor = look.paper; field.focusRingType = .none; field.delegate = self; field.setAccessibilityLabel("Text on the window")
    field.usesSingleLineMode = true; self.field = field; self.mark = mark; place_ = at; addSubview(field); stand(); window?.makeFirstResponder(field)
  }
  private func stand() { if let field { field.frame = NSRect(x: place_.x + start.x - 5, y: place_.y + start.y - look.mono.ascender - 5, width: 260, height: field.intrinsicContentSize.height) } }
  /// Takes the text of an open field.
  func keep() {
    guard let field else { return }
    let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), had = field.currentEditor() != nil; self.field = nil; field.delegate = nil; field.removeFromSuperview()
    if had, tool != nil { window?.makeFirstResponder(self) }
    if let mark { if text.isEmpty { write("erase \(mark.id)") } else if text != mark.text, var now = placed(mark) { now.text = text; now.lines = []; ask(now, ["id": mark.id, "kind": "text", "text": text]) } }
    else if !text.isEmpty { var new = Placed(.text, [place_]); new.text = text; send(new) }
  }
  func controlTextDidEndEditing(_ note: Notification) { keep() }
  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    if selector == #selector(cancelOperation(_:)) { field?.stringValue = mark?.text ?? "" } else if selector != #selector(insertNewline(_:)) { return false }
    keep(); return true
  }
}

extension Text {
  /// Returns the rectangle of the letters of a part of the text, without the space between the lines.
  func tight(_ range: NSRange) -> NSRect? {
    guard range.length > 0, NSMaxRange(range) <= content.length else { return nil }
    let manager = layoutManager!, glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil), origin = textContainerOrigin; var out: NSRect?
    manager.enumerateLineFragments(forGlyphRange: glyphs) { line, _, container, part, _ in
      let its = NSIntersectionRange(part, glyphs), letters = manager.characterRange(forGlyphRange: its, actualGlyphRange: nil)
      // The space at which a line breaks can reach to the end of the line.
      let last = self.content.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted, options: .backwards, range: letters)
      guard its.length > 0, last.location != NSNotFound, let font = self.textStorage!.attribute(.font, at: letters.location, effectiveRange: nil) as? NSFont else { return }
      let words = manager.glyphRange(forCharacterRange: NSRange(location: letters.location, length: NSMaxRange(last) - letters.location), actualCharacterRange: nil), wide = manager.boundingRect(forGlyphRange: words, in: container)
      let one = NSRect(x: origin.x + wide.minX, y: origin.y + line.minY + manager.location(forGlyphAt: its.location).y - font.ascender, width: wide.width, height: font.ascender - font.descender)
      out = out?.union(one) ?? one
    }
    return out
  }
}

extension WindowView {
  /// Returns the rectangle of a part of the source in the text, or nil if the window does not show it.
  func box(_ part: NSRange) -> CGRect? { rendered ? sheet.letters.shows(part).flatMap(sheet.tight) : body.tight(part) }
  /// The picture that is the whole text of the window, if there is one.
  var picture: CGRect? { let all = rendered ? sheet.images : []; return all.count == 1 && all[0].file.hasSuffix("/body.svg") ? all[0].box : nil }
  private static let image = try! NSRegularExpression(pattern: "!\\[[^\\]\\n]*\\]\\((?:<([^>\\n]*)>|([^)\\s]*))[^)\\n]*\\)")
  /// The pictures of the rendered text, each with its place in the source. A picture without a file, or in code, is only in the source.
  var pictures: [(range: NSRange, box: CGRect)] {
    let shown = rendered ? sheet.images : []; if shown.isEmpty { return [] }
    let source = text as NSString, last = { (path: String) in let name = String(path.split(separator: "/", omittingEmptySubsequences: false).last ?? ""); return name.removingPercentEncoding ?? name }
    var all = Self.image.matches(in: text, range: NSRange(location: 0, length: source.length))[...]
    return shown.compactMap { one in
      guard let n = all.firstIndex(where: { its in let part = its.range(at: 1).location == NSNotFound ? its.range(at: 2) : its.range(at: 1); return last(source.substring(with: part)) == last(one.file) }) else { return nil }
      defer { all = all[(n + 1)...] }; return (all[n].range, one.box)
    }
  }
  /// Returns the words near the part of the text from `top` to `bottom`.
  func near(_ top: Double, _ bottom: Double) -> Near {
    let source = text as NSString; if let picture { var one = Near(); one.words = [(NSRange(), picture)]; return one }
    // One word above and one below are enough, but beside a table the nearest letter can be in another row.
    let ends = [NSPoint(x: 0, y: top - 30), NSPoint(x: view.bounds.maxX, y: bottom + 30)].map { view.source(view.letter(at: $0)) }, from = max(ends.min()! - 200, 0), to = min(ends.max()! + 200, source.length)
    return Near(source, NSRange(location: from, length: max(to - from, 0)), pictures: pictures, box: box)
  }
}
