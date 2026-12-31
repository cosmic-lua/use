import AppKit
import Host

/// The rendered text of a window. Each element of the text is a part of it, and only the elements that changed are made again. A position in it is not one in
/// the source: `letters` knows both.
class Sheet: Reader {
  /// An element, the place that its look depends on, and how it looks.
  private struct Part { var node: Node, place: Paper.Place, paper: Paper }
  private var parts: [Part] = [], rendered = Rendered(), text = "", works = false, sections: [Section] = []
  /// The free space for comments: below the paragraphs of an element, by their numbers.
  private var spaces: [Int: [Int: Double]] = [:]
  /// The folds that are open, by their number, and the present short forms of times.
  private(set) var open: Set<Int> = []
  private var short: [String: String] = [:]
  private var controls: [Control] = []
  private var mapped: Letters?

  /// The attributes of words that `follows` and the drawing read.
  static let face = NSAttributedString.Key("use.face")
  /// The sign of a list, such as `10.`, that is wider than the space beside the text. It is drawn in the margin, as in the page, and its letters in the text
  /// take no space.
  private static let sign = NSAttributedString.Key("use.sign")

  override init(look: Look) { super.init(look: look); isEditable = false; isSelectable = true; textContainer!.widthTracksTextView = false }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }

  var letters: Letters {
    if let mapped { return mapped }
    let new = Letters(content.copy() as! NSString, parts.map(\.paper), rendered, source: text); mapped = new; return new
  }
  override func source(_ at: Int) -> Int { letters.from(at) }

  // MARK: The program

  /// Shows `new`, which the program made from `source`, with its sections.
  func draw(_ new: Rendered, source: String, _ sections: [Section] = []) { text = source; rendered = new; self.sections = sections; short = [:]; mapped = nil; make() }
  /// Shows what the message `it` changes in the rendered text.
  func draw(_ it: Message, source: String, _ sections: [Section]) { var new = rendered; new.take(it.blocks ?? [], from: it.from ?? 1, gone: it.gone, ahead: it.ahead ?? 0); draw(new, source: source, sections) }
  /// Shows the open sections. The rendered text can be older than them, and then the next one comes.
  func outline(_ new: [Section]) { if rendered.nodes.filter(Self.isHeading).count == new.count { sections = new; make() } }
  private static func isHeading(_ node: Node) -> Bool { ["h1", "h2", "h3", "h4", "h5", "h6"].contains(node.name) }
  /// Returns the element that has the letter `at`, and the number of the paragraph below which a comment on it stands, or -1 for below the whole element.
  func paragraph(_ at: Int) -> (part: Int, line: Int)? {
    var start = 0
    for (n, part) in parts.enumerated() {
      let past = start + part.paper.text.length; if at >= past { start = past; continue }
      let lines = part.paper.lines.filter { !$0.free }; guard let k = lines.firstIndex(where: { NSLocationInRange(at - start, $0.range) }) else { return nil }
      return (n, part.node.has("block") || lines[k].boxes.contains { $0.kind != .quote } ? -1 : k)
    }
    return nil
  }
  /// The first element in sight.
  var firstPart: Int? { parts.firstIndex { $0.paper.text.length > 0 } }
  /// Makes free space below paragraphs, by their element and their number.
  func space(_ new: [Int: [Int: Double]]) { if spaces != new { spaces = new; make() } }
  /// Returns the last letter of a paragraph, and that of the free space below it.
  func ends(_ n: Int, _ k: Int) -> (last: Int, free: Int?)? {
    guard parts.indices.contains(n) else { return nil }
    let start = parts[..<n].reduce(0) { $0 + $1.paper.text.length }, all = parts[n].paper.lines, own = all.indices.filter { !all[$0].free }; guard let at = k < 0 ? own.last : own.indices.contains(k) ? own[k] : nil else { return nil }
    return (start + NSMaxRange(all[at].range) - 1, at + 1 < all.count && all[at + 1].free ? start + all[at + 1].range.location : nil)
  }
  /// Shows other short forms of times.
  func tell(_ times: [String: String]) {
    let mine = times.filter { time, said in short[time] != said && parts.contains { $0.paper.times.contains(time) } }
    if !mine.isEmpty { short.merge(mine) { $1 }; make(again: { !$0.paper.times.isDisjoint(with: mine.keys) }) }
  }
  /// Says whether the program of the window works. The last steps then show the present one.
  func working(_ now: Bool) { if works != now { works = now; make() } }
  /// Draws the parts with a picture again, because its file came.
  func pictured(_ file: String) { make(again: { $0.paper.items.contains { if case .image(file, _, _, _) = $0.what { true } else { false } } }) }
  /// Draws the next frame of a moving picture.
  func moved(_ picture: Picture) {
    textStorage!.enumerateAttribute(.attachment, in: NSRange(location: 0, length: content.length)) { one, range, _ in
      if ((one as? NSTextAttachment)?.attachmentCell as? Gap)?.picture === picture { layoutManager!.invalidateDisplay(forCharacterRange: range) }
    }
  }
  override func dressed() {
    font = look.sans; insertionPointColor = look.text; selectedTextAttributes = [.backgroundColor: look.pick]; textContainerInset = aside ? .zero : NSSize(width: look.pad, height: 14)
    if textContainer?.widthTracksTextView == false { fit(); make(again: { _ in true }) }
  }

  private func make(again: (Part) -> Bool = { _ in false }) {
    let all = rendered.nodes, last = rendered.nodes.count - 1
    // Without one element for each heading, it is not clear which section belongs to an element.
    let known = rendered.nodes.filter(Self.isHeading).count == sections.count; var section = 0, past = 0, hidden = Set<Int>(), heads: [(n: Int, its: Section)] = []
    if known {
      for (n, node) in rendered.nodes.enumerated() {
        if Self.isHeading(node) {
          let its = sections[section]; section += 1
          // A sign needs something between this heading and the next.
          if its.at >= past { past = 0; if n + 1 < rendered.nodes.count, !(Self.isHeading(rendered.nodes[n + 1]) && sections[section].at >= its.to) { heads.append((n, its)); if its.closed { past = its.to } }; continue }
        }
        if past > 0 { hidden.insert(n) }
      }
    }
    /// Returns the place of the element `n`, after `folds` folds and `above` points of space.
    func spot(_ n: Int, _ folds: Int, _ above: Double) -> Paper.Place {
      var one = Paper.Place(); one.first = n == 0; one.last = n == last; one.works = works && n == last; one.above = above; one.hidden = hidden.contains(n); one.rooms = spaces[n] ?? [:]
      one.quoted = n + 1 < all.count && all[n + 1].name == "blockquote" && Paper.isTime(all[n]); one.timed = n > 0 && all[n].name == "blockquote" && Paper.isTime(all[n - 1])
      one.fold = folds; one.open = (0..<all[n].count("details")).map { open.contains(folds + $0) }; return one
    }
    var new: [Part] = [], folds = 0, above = 0.0, same = 0, ends = 0
    for (n, node) in all.enumerated() {
      let its = spot(n, folds, above), old = n < parts.count ? parts[n] : nil, late = parts.count - (all.count - n)
      // An element from the end keeps its look if the ones before it became more or fewer.
      let reused = old.flatMap { $0.node == node && $0.place == its && !again($0) ? $0 : nil }, moved = late >= same && late < parts.count && late >= 0 && parts[late].node == node && parts[late].place == its && !again(parts[late]) ? parts[late] : nil
      if reused != nil && same == n { same += 1; ends = 0 } else if moved != nil { ends += 1 } else { ends = 0 }
      let part = (same > n ? reused : moved) ?? Part(node: node, place: its, paper: Paper(node, its, look.style, short: short))
      new.append(part); folds += its.open.count; above = part.paper.below
    }
    ends = min(ends, parts.count - same, new.count - same)
    var at = 0; let ats = new.map { one in defer { at += one.paper.text.length }; return at }
    signs = heads.compactMap { n, its in new[n].paper.lines.first.flatMap { $0.range.length > 1 ? Sign(at: its.at, after: ats[n] + NSMaxRange($0.range) - 2, closed: its.closed) : nil } }
    let length = { (all: ArraySlice<Part>) in all.reduce(0) { $0 + $1.paper.text.length } }
    let from = length(parts[..<same]), was = length(parts[same..<(parts.count - ends)]), fresh = new[same..<(new.count - ends)]
    if same == new.count && new.count == parts.count { parts = new; return }
    let words = NSMutableAttributedString(); fresh.forEach { words.append(string($0.paper)) }
    parts = new; mapped = nil
    light(nil); let range = NSRange(location: from, length: was); if let owner { owner.quietly { replace(range, with: words) } } else { replace(range, with: words) }
    place(); needsLayout = true; if !aside { owner?.drawn() }
  }

  // MARK: The look

  /// Returns the words of a part with their fonts, colors and boxes.
  private func string(_ paper: Paper) -> NSAttributedString {
    let out = NSMutableAttributedString(string: paper.text as String), size = look.size
    out.addAttribute(.foregroundColor, value: look.text, range: NSRange(location: 0, length: out.length))
    for run in paper.runs {
      let face = run.face, font = look.face(face.size * size, bold: face.bold, mono: face.mono)
      var its: [NSAttributedString.Key: Any] = [.font: font, Self.face: face]
      if let color = face.color { its[.foregroundColor] = look.named(color) }
      if face.italic { its[.obliqueness] = 0.2 }
      if face.struck { its[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
      if face.link != nil { its[.cursor] = NSCursor.pointingHand; if !face.button { its[.underlineStyle] = NSUnderlineStyle.single.rawValue; if face.color == "soft" { its[.underlineColor] = look.line } } }
      if face.fold != nil || face.time != nil { its[.cursor] = NSCursor.arrow }
      // The page has 9 points and the frame beside the words of a button. Here these are spaces.
      if face.button, (0..<run.range.length).allSatisfy({ out.mutableString.character(at: run.range.location + $0) == 0xa0 }) { its[.kern] = (10 - NSAttributedString(string: "\u{a0}\u{a0}", attributes: [.font: font]).size().width) / 2 }
      if face.time != nil, face.title != nil { its[.underlineStyle] = NSUnderlineStyle([.single, .patternDot]).rawValue }
      out.addAttributes(its, range: run.range)
    }
    // Code in a paragraph has space on both sides, where the page draws its box.
    for run in paper.runs where run.face.code && !run.face.button {
      let space = Self.room(run.face, size), first = run.range.location, last = NSMaxRange(run.range) - 1
      for at in [first - 1, last] where at >= 0 && at < out.length && out.mutableString.character(at: at) != 10 { out.addAttribute(.kern, value: space, range: NSRange(location: at, length: 1)) }
    }
    var frames: [ObjectIdentifier: NSTextBlock] = [:], widths: [ObjectIdentifier: [CGFloat]] = [:], tables: [ObjectIdentifier: (NSTextTable, gap: CGFloat)] = [:]
    for line in paper.lines {
      for case let .cell(_, column, table) in line.boxes.map(\.kind) {
        let id = ObjectIdentifier(table); if widths[id] == nil { widths[id] = [CGFloat](repeating: 0, count: table.columns) }
        widths[id]![column] = max(widths[id]![column], out.attributedSubstring(from: line.range).size().width.rounded(.up) + 1 + line.left * size)
      }
    }
    for line in paper.lines {
      let style = NSMutableParagraphStyle(), size_ = (out.attribute(Self.face, at: line.range.location, effectiveRange: nil) as? Paper.Face)?.size ?? 1, high = (line.high ?? (aside ? 1.45 : look.style.number("spacing", 1.4))) * size_ * size
      style.minimumLineHeight = high; if !line.items { style.maximumLineHeight = high }
      style.paragraphSpacingBefore = line.above * size; style.headIndent = line.left * size; style.firstLineHeadIndent = line.left * size
      // The sign of a list, such as `1.`, stands left of the text.
      let sign = line.hangs ? NSRange(location: line.range.location, length: max(out.mutableString.range(of: "\t", range: line.range).location - line.range.location, 0)) : NSRange()
      let its = line.step ? 1.6 * size : out.attributedSubstring(from: sign).size().width.rounded(.up) + 4, hang = max(1.1 * size, its), wide = line.hangs && its > line.left * size
      if line.hangs { style.firstLineHeadIndent = max(line.left * size - hang, 0); style.tabStops = [NSTextTab(textAlignment: .left, location: line.left * size)] } else if let tab = line.tab { style.tabStops = [NSTextTab(textAlignment: .left, location: (line.left + tab) * size)] }
      style.alignment = line.side == .right ? .right : line.side == .middle ? .center : .left; style.tighteningFactorForTruncation = 0; style.lineBreakMode = line.cut ? .byTruncatingTail : .byWordWrapping
      var room = textContainer!.size.width
      style.textBlocks = line.boxes.map { box in
        defer { room -= box.left * size + (box.kind == .code ? 28 : 17) }
        let id = ObjectIdentifier(box); if let known = frames[id] { return known }
        let one = frame(box, room: room, widths: &widths, tables: &tables); frames[id] = one; return one
      }
      if case .cell(_, let column, let table)? = line.boxes.last?.kind { room = widths[ObjectIdentifier(table)]![column] }
      out.addAttributes([.paragraphStyle: style, Self.lost: textContainer!.size.width - room + line.left * size], range: line.range)
      // A line that is higher than its letters has them at its foot. This moves them to the middle.
      if !line.items, !line.free, let font = out.attribute(.font, at: line.range.location, effectiveRange: nil) as? NSFont { out.addAttribute(.baselineOffset, value: max((high - font.ascender + font.descender) / 2, 0), range: line.range) }
      if wide {
        let one = NSMutableAttributedString(attributedString: out.attributedSubstring(from: sign)), its = NSMutableParagraphStyle(); one.addAttribute(.paragraphStyle, value: its, range: NSRange(location: 0, length: one.length)); one.removeAttribute(.baselineOffset, range: NSRange(location: 0, length: one.length))
        out.addAttributes([Self.sign: one, .font: look.face(1, bold: false, mono: false), .foregroundColor: NSColor.clear], range: sign)
      }
    }
    for (n, item) in paper.items.enumerated() { let one = NSTextAttachment(); one.attachmentCell = Gap(item.what, control(item.what, n), self); out.addAttribute(.attachment, value: one, range: NSRange(location: item.at, length: 1)) }
    return out
  }
  /// The space beside code in a paragraph.
  private static func room(_ face: Paper.Face, _ size: CGFloat) -> CGFloat { 0.3 * face.size * size }
  private func frame(_ box: Paper.Box, room: CGFloat, widths: inout [ObjectIdentifier: [CGFloat]], tables: inout [ObjectIdentifier: (NSTextTable, gap: CGFloat)]) -> NSTextBlock {
    let size = look.size, one: NSTextBlock
    func edge(_ side: NSRectEdge, _ width: CGFloat, _ color: NSColor) { one.setWidth(width, type: .absoluteValueType, for: .border, edge: side); one.setBorderColor(color, for: side) }
    func pad(_ side: NSRectEdge, _ width: CGFloat) { one.setWidth(width, type: .absoluteValueType, for: .padding, edge: side) }
    switch box.kind {
    case .cell(let row, let column, let table):
      let id = ObjectIdentifier(table), all: NSTextTable, gap: CGFloat
      if let known = tables[id] { (all, gap) = known } else {
        all = NSTextTable(); all.numberOfColumns = table.columns; all.layoutAlgorithm = .fixedLayoutAlgorithm; all.collapsesBorders = false
        // The space between two columns, which is smaller if the table has too little room.
        let wants = widths[id]!, its = room - box.left * size, breaks = CGFloat(table.columns - 1)
        gap = wants.reduce(0, +) + 28 * breaks > its ? 14 : 28; tables[id] = (all, gap)
        widths[id] = divided(wants: wants, room: max(its - gap * breaks, 1))
      }
      let cell = NSTextTableBlock(table: all, startingRow: row, rowSpan: 1, startingColumn: column, columnSpan: 1); one = cell
      let first = row == 0, last = row == table.rows - 1
      cell.setContentWidth(max(widths[id]![column], 1), type: .absoluteValueType); cell.verticalAlignment = .topAlignment
      // A line above the table, one below, and a thinner one under its heading, as in style.css.
      pad(.minY, row < 2 ? 7 : 5); pad(.maxY, first || last ? 7 : 5); pad(.maxX, column < table.columns - 1 ? gap : 0)
      if first { edge(.minY, 2, look.line) }; if first || last { edge(.maxY, last ? 2 : 1, look.line) }
    case .code: one = Round(look); pad(.minX, 14); pad(.maxX, 14); pad(.minY, 10); pad(.maxY, 10)
    case .words, .quote: one = NSTextBlock(); edge(.minX, 3, box.kind == .words ? look.link : look.line); pad(.minX, 14); pad(.minY, 0.3 * size); pad(.maxY, 0.3 * size)
    case .fold: one = NSTextBlock(); edge(.minX, 1, look.line); pad(.minX, 11)
    case .rule: one = NSTextBlock(); edge(.minY, 1, look.line)
    }
    // Without a width, TextKit puts the paragraphs of a box beside each other.
    if !(one is NSTextTableBlock) { one.setContentWidth(100, type: .percentageValueType) }
    if box.above > 0 { one.setWidth(box.above * size, type: .absoluteValueType, for: .margin, edge: .minY) }
    let left = box.left * size + (box.kind == .fold ? 5 : 0); if left > 0 { if case .cell(_, let column, _) = box.kind, column > 0 {} else { one.setWidth(left, type: .absoluteValueType, for: .margin, edge: .minX) } }
    return one
  }
  /// Divides `room` between columns that want these widths. Narrow columns get theirs, and the others share the rest.
  private func divided(wants: [CGFloat], room: CGFloat) -> [CGFloat] {
    guard wants.reduce(0, +) > room else { return wants }
    var left = room, out = wants, count = wants.count
    for n in wants.indices.sorted(by: { wants[$0] < wants[$1] }) { out[n] = min(wants[n], left / CGFloat(count)); left -= out[n]; count -= 1 }
    return out
  }

  /// The width of a line: that of the window, but at most the width in the style, unless the text is only a picture.
  private func fit() {
    let wide = max(frame.width - 2 * textContainerInset.width, 40), only = rendered.nodes.count == 1 && rendered.nodes[0].name == "p" && rendered.nodes[0].kids.count == 1 && rendered.nodes[0].kids[0].name == "img"
    let now = only ? wide : min(wide, look.style.number("width", 640))
    if textContainer!.size.width != now { textContainer!.size = NSSize(width: now, height: CGFloat.greatestFiniteMagnitude) }
  }
  override func setFrameSize(_ size: NSSize) {
    let was = frame.width; super.setFrameSize(size)
    guard textContainer?.widthTracksTextView == false, was != frame.width else { return }
    let before = textContainer!.size.width; fit()
    // The sizes of tables, pictures and fields depend on the width.
    if textContainer!.size.width != before { make(again: { !$0.paper.items.isEmpty || $0.paper.lines.contains { $0.boxes.contains { if case .cell = $0.kind { true } else { false } } } }); place() }
  }
  override func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>, lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>, in container: NSTextContainer, forGlyphRange: NSRange) -> Bool {
    let storage = textStorage!, all = manager.characterRange(forGlyphRange: forGlyphRange, actualGlyphRange: nil), extra = beside(all); if all.length == 0 { return false }
    rect.pointee.size.height += 2 * extra; used.pointee.size.height += 2 * extra; baselineOffset.pointee += extra
    let foot = rect.pointee.minY + baselineOffset.pointee - (storage.attribute(.baselineOffset, at: all.location, effectiveRange: nil) as? CGFloat ?? 0)
    baselineOffset.pointee += pixel(foot) - foot; return true
  }
  /// The space above and below the letters of a line with a button, which has a frame and space around it.
  private func beside(_ line: NSRange) -> CGFloat {
    var found = false; textStorage!.enumerateAttribute(Self.face, in: line) { face, _, stop in if (face as? Paper.Face)?.button == true { found = true; stop.pointee = true } }; return found ? 3 : 0
  }
  /// The same for the line of the letter `at`.
  private func beside(_ at: Int) -> CGFloat { beside(line(at)) }
  override var textHeight: CGFloat { layoutManager!.ensureLayout(for: textContainer!); return laid }
  override var laid: CGFloat {
    // The line behind the last line break is not a part of the text.
    let manager = layoutManager!, extra = manager.extraLineFragmentRect
    return extra.height > 0 ? extra.minY : manager.usedRect(for: textContainer!).maxY
  }
  override func drawBackground(in rect: NSRect) {
    super.drawBackground(in: rect)
    let seen = shown(rect); if seen.length == 0 { return }
    textStorage!.enumerateAttribute(Self.sign, in: seen) { sign, range, _ in
      guard let sign = sign as? NSAttributedString, let style = textStorage!.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle else { return }
      let at = textContainerOrigin, size = sign.size()
      let next = layoutManager!.glyphIndexForCharacter(at: min(NSMaxRange(range), content.length - 1)), line = layoutManager!.lineFragmentRect(forGlyphAt: next, effectiveRange: nil)
      // The tab behind the sign has the baseline of the words.
      sign.draw(with: NSRect(x: at.x + line.minX + style.headIndent - 4 - size.width, y: at.y + line.minY + layoutManager!.location(forGlyphAt: next).y, width: 0, height: 0), options: [])
    }
    frames(seen)
  }
  /// Draws the boxes of code in a paragraph, and of buttons.
  private func frames(_ seen: NSRange) {
    textStorage!.enumerateAttribute(Self.face, in: seen) { face, range, _ in
      guard let face = face as? Paper.Face else { return }
      // Code in a paragraph.
      if face.code, !face.button {
        look.text.withAlphaComponent(0.13).setFill(); let high = (face.size * look.size * 1.3).rounded(), space = Self.room(face, look.size), foot = beside(range.location)
        for box in pieces(range, space) { NSBezierPath(roundedRect: NSRect(x: box.minX, y: box.maxY - high - foot, width: box.width, height: high), xRadius: look.round, yRadius: look.round).fill() }
      }
      guard face.button, let box = button(range, face) else { return }
      look.tag.setFill(); (lit.map { NSLocationInRange(range.location, $0) } == true ? look.link : look.line).setStroke(); let edge = NSBezierPath(rect: box.insetBy(dx: 0.5, dy: 0.5)); edge.fill(); edge.stroke()
    }
  }
  /// Draws the selection in the part `seen`. The boxes of code and of buttons stay in sight on it.
  func pick(_ seen: NSRange) {
    let all = selected(seen); guard !all.isEmpty, let context = NSGraphicsContext.current else { return }
    look.pick.setFill(); all.forEach { $0.fill(using: .sourceOver) }
    context.saveGraphicsState(); let clip = NSBezierPath(); all.forEach { clip.appendRect($0) }; clip.addClip(); frames(NSIntersectionRange(selectedRange(), seen)); context.restoreGraphicsState()
  }
  /// Returns the area of the selection in the part `seen`: each line as wide as its selected letters, and the selected cells of a table row as one area.
  func selected(_ seen: NSRange) -> [NSRect] {
    let all = selectedRange(), storage = textStorage!, manager = layoutManager!, origin = textContainerOrigin, end = min(NSMaxRange(all), NSMaxRange(seen)); if all.length == 0 { return [] }
    var out: [NSRect] = [], row: (table: NSTextTable, n: Int)?, at = max(all.location, seen.location)
    while at < end {
      let part = content.paragraphRange(for: NSRange(location: at, length: 0)), style = storage.attribute(.paragraphStyle, at: part.location, effectiveRange: nil) as? NSParagraphStyle
      if let cell = style?.textBlocks.last as? NSTextTableBlock {
        let whole = storage.range(of: cell, at: part.location), words = NSRange(location: whole.location, length: max(whole.length - 1, 0))
        if NSUnionRange(all, words) == all, NSUnionRange(whole, all) != whole {
          var box = manager.boundsRect(for: cell, glyphRange: manager.glyphRange(forCharacterRange: whole, actualCharacterRange: nil))
          let wide = { (edge: NSRectEdge) in cell.width(for: .margin, edge: edge) + cell.width(for: .border, edge: edge) }
          box = NSRect(x: box.minX + wide(.minX) + origin.x, y: box.minY + wide(.minY) + origin.y, width: box.width - wide(.minX) - wide(.maxX), height: box.height - wide(.minY) - wide(.maxY))
          if let row, row.table === cell.table, row.n == cell.startingRow { out[out.count - 1] = out.last!.union(box) } else { out.append(box) }
          row = (cell.table, cell.startingRow); at = NSMaxRange(whole); continue
        }
      }
      row = nil; at = NSMaxRange(part)
      var words = NSIntersectionRange(all, part); if words.length > 0, content.character(at: NSMaxRange(words) - 1) == 10 { words.length -= 1 }
      // The sign of a list is not a part of the text.
      if let style, style.firstLineHeadIndent < style.headIndent, case let tab = content.range(of: "\t", range: part), tab.location != NSNotFound, NSMaxRange(tab) > words.location { let past = NSMaxRange(tab); words = past < NSMaxRange(words) ? NSRange(location: past, length: NSMaxRange(words) - past) : NSRange() }
      if words.length == 0 { continue }
      let glyphs = manager.glyphRange(forCharacterRange: words, actualCharacterRange: nil), first = manager.glyphIndexForCharacter(at: part.location)

      manager.enumerateLineFragments(forGlyphRange: glyphs) { _, _, container, line, _ in
        let box = manager.boundingRect(forGlyphRange: NSIntersectionRange(line, glyphs), in: container); if box.width <= 0 { return }
        // The space above the first line belongs to the line.
        let high = style.map { $0.maximumLineHeight > 0 ? min($0.minimumLineHeight, box.height) : box.height - (line.location == first ? $0.paragraphSpacingBefore : 0) } ?? box.height
        let foot = box.maxY - self.beside(manager.characterRange(forGlyphRange: line, actualGlyphRange: nil)) + origin.y, top = self.pixel(foot - high); out.append(NSRect(x: box.minX + origin.x, y: top, width: box.width, height: self.pixel(foot) - top))
      }
    }
    return out
  }
  override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
    let was = selectedRange(); super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting); if was != selectedRange() { needsDisplay = true }
  }
  /// Returns the words of a part of the text for a copy. The cells of a table row stand in one line, with tabs between them, as from a browser.
  func copied(_ range: NSRange) -> String {
    var out = "", at = range.location
    while at < NSMaxRange(range) {
      let whole = content.paragraphRange(for: NSRange(location: at, length: 0)), part = NSIntersectionRange(whole, range), cell = (textStorage!.attribute(.paragraphStyle, at: whole.location, effectiveRange: nil) as? NSParagraphStyle)?.textBlocks.last as? NSTextTableBlock
      at = NSMaxRange(whole)
      if let cell, cell.startingColumn < cell.table.numberOfColumns - 1, NSMaxRange(part) == at, NSMaxRange(textStorage!.range(of: cell, at: whole.location)) == at { out += letters.words(NSRange(location: part.location, length: part.length - 1)) + "\t" } else { out += letters.words(part) }
    }
    return out
  }
  /// Returns the box of the code `range` in each line, which is as wide as its letters there and `space` on both sides.
  func pieces(_ range: NSRange, _ space: CGFloat) -> [NSRect] {
    let manager = layoutManager!, all = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil), at = textContainerOrigin; var out: [NSRect] = []
    manager.enumerateLineFragments(forGlyphRange: all) { _, used, container, line, _ in
      var its = manager.characterRange(forGlyphRange: NSIntersectionRange(line, all), actualGlyphRange: nil)
      while its.length > 0, self.content.character(at: NSMaxRange(its) - 1) == 32 { its.length -= 1 }
      if its.length == 0 { return }
      let box = manager.boundingRect(forGlyphRange: manager.glyphRange(forCharacterRange: its, actualCharacterRange: nil), in: container)
      // The last letter has the space at its right already.
      let end = self.textStorage!.attribute(.kern, at: NSMaxRange(its) - 1, effectiveRange: nil) == nil ? box.maxX + space : box.maxX
      out.append(NSRect(x: box.minX - space, y: box.minY, width: end - box.minX + space, height: box.height).offsetBy(dx: at.x, dy: at.y))
    }
    return out
  }
  /// The width of the text that a line does not have, because of its boxes and its place in a list.
  private static let lost = NSAttributedString.Key("lost")
  /// Code in a paragraph goes to the next line as a whole. If it is longer than a line, it breaks at a space or after a slash.
  @objc(layoutManager:shouldBreakLineByWordBeforeCharacterAtIndex:) func breaks(_ manager: NSLayoutManager, before at: Int) -> Bool {
    let storage = textStorage!; guard at > 0, at < storage.length, let face = storage.attribute(Self.face, at: at, effectiveRange: nil) as? Paper.Face, face.code, !face.button else { return true }
    let all = whole(at) { $0.code && !$0.button }; if all.location == at { return true }
    let lost = storage.attribute(Self.lost, at: at, effectiveRange: nil) as? CGFloat ?? 0
    // The width of the letters alone, without the indents and the boxes of the paragraph.
    let words = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: all)); words.removeAttribute(.paragraphStyle, range: NSRange(location: 0, length: words.length))
    if words.size().width <= textContainer!.size.width - lost { return false }
    return [32, 47].contains(content.character(at: at - 1))
  }
  /// Returns the box of the button that has `range`. Its look can change in the middle.
  private func button(_ range: NSRange, _ face: Paper.Face) -> NSRect? {
    let all = whole(range.location) { $0.button && $0.link == face.link }, boxes = self.boxes(all)
    guard let first = boxes.first else { return nil }
    // The space behind the last letter is not in its box.
    let last = textStorage!.attribute(.kern, at: NSMaxRange(all) - 1, effectiveRange: nil) as? CGFloat ?? 0
    let high = look.size * look.style.number("spacing", 1.4) + 4, box = boxes.dropFirst().filter { abs($0.midY - first.midY) < 2 }.reduce(first) { $0.union($1) }
    return NSRect(x: box.minX, y: pixel(box.maxY - high - 1), width: box.width + last, height: pixel(high))
  }
  /// Returns the range around `at` in which all words satisfy `right`.
  private func whole(_ at: Int, _ right: (Paper.Face) -> Bool) -> NSRange {
    var from = at, to = at, range = NSRange(); let storage = textStorage!
    while to < storage.length, let face = storage.attribute(Self.face, at: to, effectiveRange: &range) as? Paper.Face, right(face) { to = NSMaxRange(range) }
    while from > 0, let face = storage.attribute(Self.face, at: from - 1, effectiveRange: &range) as? Paper.Face, right(face) { from = range.location }
    return NSRange(location: from, length: to - from)
  }

  // MARK: The person

  /// Returns the time at a point, with its full form.
  private func time(at point: NSPoint) -> (range: NSRange, title: String)? {
    let at = letter(at: point); guard at < content.length, let face = textStorage!.attribute(Self.face, at: at, effectiveRange: nil) as? Paper.Face, let time = face.time, let title = face.title else { return nil }
    let range = whole(at) { $0.time == time }; return boxes(range).contains { $0.contains(point) } ? (range, title) : nil
  }
  /// The button, the link or the fold under the mouse, which stands out: a button by its edge, and words by their color.
  private(set) var lit: NSRange?
  private func light(_ point: NSPoint?) {
    var new: NSRange?, color = look.link
    if let point, owner?.ink.tool == nil, case let at = letter(at: point), at < content.length, let face = textStorage!.attribute(Self.face, at: at, effectiveRange: nil) as? Paper.Face {
      let range = face.link != nil ? whole(at) { $0.link == face.link } : face.fold != nil && face.time == nil ? whole(at) { $0.fold == face.fold && $0.link == nil && $0.time == nil } : NSRange()
      if range.length > 0, boxes(range).contains(where: { $0.contains(point) }) { new = range; if face.link == nil { color = look.text } }
    }
    if new == lit { return }
    if let lit, NSMaxRange(lit) <= content.length { layoutManager!.removeTemporaryAttribute(.foregroundColor, forCharacterRange: lit) }
    lit = new; needsDisplay = true
    if let new, (textStorage!.attribute(Self.face, at: new.location, effectiveRange: nil) as? Paper.Face)?.button != true { layoutManager!.addTemporaryAttribute(.foregroundColor, value: color, forCharacterRange: new) }
  }
  override func mouseMoved(with event: NSEvent) {
    light(convert(event.locationInWindow, from: nil)); super.mouseMoved(with: event); guard let full = owner?.page?.full else { return }
    if owner?.ink.tool == nil, let one = time(at: convert(event.locationInWindow, from: nil)) { full.show(one.range, of: self, one.title) } else { full.leave() }
  }
  override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); light(nil); owner?.page?.full.leave() }
  override func follows(_ at: Int, _ event: NSEvent) -> Bool {
    guard let owner, at < content.length, let face = textStorage!.attribute(Self.face, at: at, effectiveRange: nil) as? Paper.Face else { return false }
    // The position is that of the nearest letter, which a click beside a line does not mean.
    let point = convert(event.locationInWindow, from: nil)
    func hit(_ right: (Paper.Face) -> Bool) -> Bool { boxes(whole(at, right)).contains { $0.contains(point) } }
    if let link = face.link { if hit({ $0.link == link }) { owner.follow(press: face.press, open: face.open); return true } }
    if event.modifierFlags.contains(.command) { return false }
    if let one = time(at: point) { owner.page?.full.click(one.range, of: self, one.title); return true }
    if let fold = face.fold { open.formSymmetricDifference([fold]); make(); owner.page?.room(); return true }
    return false
  }
  override func keyDown(with event: NSEvent) {
    guard let owner, let letters = event.characters, letters.count == 1, letters != " ", event.modifierFlags.intersection([.command, .control, .option]).isEmpty, letters.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 && !(0xF700...0xF8FF).contains($0.value) }) else { return super.keyDown(with: event) }
    // A rendered text is not editable, so typed text goes to the tag: select a text, then type a comment on it.
    owner.begins(letters)
  }
  override func copy(_ sender: Any?) {
    let range = selectedRange(); if range.length == 0 { return }
    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(copied(range), forType: .string)
  }
  // Pasted text goes where typed text goes.
  override func paste(_ sender: Any?) {
    guard let owner, owner.page?.pasted(owner) != true, let text = pasted, !text.isEmpty else { return }
    owner.begins(text)
  }
  override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [] }

  /// Opens the folds that hide a part of the source, and returns where the text shows that part.
  func reveal(_ part: NSRange) -> NSRange? {
    if let found = letters.find(part) { return found }
    // This looks at the text with all folds open, without drawing it.
    var papers: [Paper] = [], count = 0, folds: [(fold: Int, range: NSRange)] = [], at = 0; let shown = NSMutableString()
    for node in rendered.nodes {
      var its = Paper.Place(); its.fold = count; its.open = Array(repeating: true, count: node.count("details")); count += its.open.count
      let paper = Paper(node, its, look.style); papers.append(paper); shown.append(paper.text as String)
      folds += paper.folds.map { ($0.fold, NSRange(location: $0.range.location + at, length: $0.range.length)) }; at += paper.text.length
    }
    guard !Set(0..<count).isSubset(of: open), let found = Letters(shown, papers, rendered, source: text).find(part) else { return nil }
    open.formUnion(folds.filter { NSIntersectionRange($0.range, found).length > 0 }.map(\.fold)); make()
    return letters.find(part)
  }

  // MARK: Pictures and fields

  /// Returns the control for a part of a form. One that the text had before stays, and keeps its cursor.
  private func control(_ what: Paper.Thing, _ n: Int) -> Control? {
    guard case .input(let input) = what else { return nil }
    if let one = controls.first(where: { $0.n == n && $0.input.block == input.block && $0.input.kind == input.kind && $0.input.name == input.name }) { one.take(input); return one }
    let one = Control(input, n, self); controls.append(one); return one
  }
  /// Puts the fields at their places in the text.
  private func place() {
    guard !controls.isEmpty else { return }
    let manager = layoutManager!, origin = textContainerOrigin; manager.ensureLayout(for: textContainer!)
    var used: [Control] = []
    textStorage!.enumerateAttribute(.attachment, in: NSRange(location: 0, length: content.length)) { one, range, _ in
      guard let gap = (one as? NSTextAttachment)?.attachmentCell as? Gap, let control = gap.control else { return }
      let box = manager.boundingRect(forGlyphRange: manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil), in: textContainer!).offsetBy(dx: origin.x, dy: origin.y)
      if control.view.superview !== self { addSubview(control.view) }
      control.view.frame = NSRect(x: box.minX, y: (box.maxY - gap.size.height).rounded(), width: gap.size.width, height: gap.size.height); used.append(control)
      if let mark = control.view as? Tick {
        // The tab behind the sign has the baseline of the words.
        let next = manager.glyphIndexForCharacter(at: range.location + 1), line = manager.lineFragmentRect(forGlyphAt: next, effectiveRange: nil).offsetBy(dx: 0, dy: origin.y)
        let style = textStorage!.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle, high = min(style?.minimumLineHeight ?? line.height, line.height)
        // The space above the first line belongs to the line.
        mark.look = look; mark.frame = NSRect(x: box.minX, y: line.maxY - high, width: gap.size.width, height: high); mark.base = manager.location(forGlyphAt: next).y - line.height + high
      }
    }
    controls.filter { one in !used.contains { $0 === one } }.forEach { $0.view.removeFromSuperview() }; controls = used
  }
  override func layout() { super.layout(); place() }
  /// Reports that the person changed a part of a form. The program changes the text.
  func changed(_ control: Control, to now: String) {
    let input = control.input; guard let owner, let from = input.from, now != input.was else { return }
    owner.page?.write("\(owner.id)/ctl", "change \(json(["block": input.block, "from": from, "was": input.was, "now": now, "name": input.name]))")
    control.telling = owner.page?.calls ?? 0
    // The next change replaces this content.
    for one in controls where one === control || (input.kind == .radio && one.input.kind == .radio && one.input.block == input.block && one.input.from == from) { one.input.was = now; one.input.on = one === control ? control.input.on : false; one.show() }
  }
  /// The pictures of files in the text, each with its part of the source and its place.
  var images: [(file: String, part: NSRange?, box: CGRect)] {
    let manager = layoutManager!, origin = textContainerOrigin, letters = letters; var out: [(String, NSRange?, CGRect)] = [], n = 0, past = parts.first?.paper.text.length ?? 0
    textStorage!.enumerateAttribute(.attachment, in: NSRange(location: 0, length: content.length)) { one, range, _ in
      guard let gap = (one as? NSTextAttachment)?.attachmentCell as? Gap, case .image(let file, _, _, let number) = gap.what else { return }
      while range.location >= past, n + 1 < parts.count { n += 1; past += parts[n].paper.text.length }
      let box = manager.boundingRect(forGlyphRange: manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil), in: textContainer!).offsetBy(dx: origin.x, dy: origin.y)
      out.append((file, letters.picture(n, number), CGRect(x: box.minX, y: box.maxY - gap.size.height, width: gap.size.width, height: gap.size.height)))
    }
    return out
  }
  /// The controls, for the tests.
  var fields: [Control] { controls }
}

/// A part of a form that the person can change.
final class Control: NSObject, NSTextFieldDelegate {
  var input: Paper.Input
  let n: Int, view: NSView
  /// The number of the call that reported the last change.
  var telling = 0
  private weak var sheet: Sheet?
  private let field: NSTextField?, button: NSButton?

  init(_ input: Paper.Input, _ n: Int, _ sheet: Sheet) {
    self.input = input; self.n = n; self.sheet = sheet
    if input.kind == .step {
      let one = Tick(sheet.look); (field, button, view) = (nil, nil, one)
      super.init(); one.press = { [weak self] in self?.click() }; show(); return
    }
    if input.kind == .text {
      let one = Field(string: input.value), box = Frame(sheet.look, one); one.font = sheet.look.mono; one.textColor = sheet.look.text; one.isBordered = false; one.drawsBackground = false; one.focusRingType = .none; one.usesSingleLineMode = true
      (field, button, view) = (one, nil, box)
    } else {
      let one = input.kind == .check ? NSButton(checkboxWithTitle: "", target: nil, action: nil) : NSButton(radioButtonWithTitle: "", target: nil, action: nil), box = Plain()
      // AppKit joins all radio buttons in one view to one choice, so each has a view of its own.
      box.addSubview(one); one.frame = NSRect(x: 0, y: 0, width: 18, height: 18); (field, button, view) = (nil, one, box)
    }
    super.init()
    field?.delegate = self; field?.isEnabled = input.from != nil; button?.isEnabled = input.from != nil; button?.target = self; button?.action = #selector(pressed); show()
  }
  func show() { button?.state = input.on ? .on : .off; if let mark = view as? Tick { mark.state = input.value; mark.toolTip = input.value } }
  /// Takes the state that the program knows. A field in which the person types keeps its words until the program has them.
  func take(_ new: Paper.Input) {
    if let field, field.currentEditor() != nil, telling > (sheet?.owner?.page?.seen ?? 0) { return }
    input = new; show(); if let field, field.stringValue != new.value { field.stringValue = new.value }
  }
  func controlTextDidChange(_ note: Notification) { if let field { sheet?.changed(self, to: field.stringValue) } }
  @objc private func pressed() {
    input.on = input.kind == .radio || button?.state == .on; show()
    sheet?.changed(self, to: input.kind == .radio ? input.now : input.on ? input.yes : input.off)
  }
  /// Does what the person does, for the tests.
  func type(_ words: String) { field?.stringValue = words; sheet?.changed(self, to: words) }
  func click() {
    if input.kind == .step { sheet?.changed(self, to: input.on ? input.off : input.yes) } else { button?.performClick(nil) }
  }
}

/// The sign of a step, as in style.css. A click sets the step to done, or back to waiting.
final class Tick: Plain {
  var look: Look { didSet { needsDisplay = true } }
  var state = "" { didSet { if state != oldValue { needsDisplay = true } } }
  /// The place of the baseline of the words beside it.
  var base: CGFloat = 0 { didSet { if base != oldValue { needsDisplay = true } } }
  var press: () -> Void = {}
  init(_ look: Look) { self.look = look; super.init(frame: .zero) }
  required init?(coder: NSCoder) { fatalError() }
  var sign: String { ["done": "\u{2713}", "working": "\u{25b8}", "blocked": "?"][state] ?? "\u{25cb}" }
  override func draw(_ dirty: NSRect) {
    let words = NSAttributedString(string: sign, attributes: [.font: look.face(look.size, bold: false, mono: false), .foregroundColor: state == "working" || state == "blocked" ? look.link : look.soft])
    words.draw(with: NSRect(x: (bounds.width - words.size().width) / 2, y: base, width: 0, height: 0), options: [])
  }
  override func mouseDown(with event: NSEvent) {}
  override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { press() } }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}
/// A field for words. Its frame shows whether it has the cursor.
private final class Field: NSTextField {
  override func becomeFirstResponder() -> Bool { superview?.needsDisplay = true; return super.becomeFirstResponder() }
  override func textDidEndEditing(_ note: Notification) { super.textDidEndEditing(note); superview?.needsDisplay = true }
}
private final class Frame: NSView {
  private let look: Look, field: NSTextField
  init(_ look: Look, _ field: NSTextField) { self.look = look; self.field = field; super.init(frame: .zero); addSubview(field) }
  required init?(coder: NSCoder) { fatalError() }
  override func setFrameSize(_ size: NSSize) { super.setFrameSize(size); let high = field.intrinsicContentSize.height; field.frame = NSRect(x: 7, y: ((size.height - high) / 2).rounded(.down) - 1, width: max(size.width - 14, 0), height: high) }
  override func draw(_ rect: NSRect) {
    let round = look.round, edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: round, yRadius: round)
    look.field.setFill(); edge.fill(); (field.currentEditor() == nil ? look.line : look.link).setStroke(); edge.stroke()
  }
}

/// The place of a picture, a field or an amount in a text.
final class Gap: NSTextAttachmentCell {
  let what: Paper.Thing, control: Control?, size: NSSize
  /// The picture of a file, or a drawing of the text itself.
  let picture: Picture?
  private let drawing: NSImage?, look: Look
  init(_ what: Paper.Thing, _ control: Control?, _ sheet: Sheet) {
    self.what = what; self.control = control; look = sheet.look
    let wide = sheet.textContainer!.size.width, em = look.size, room = min(max(wide - 8 * em, 6 * em), 24 * em)
    if case .image(let file, let stamp, _, _) = what { picture = sheet.owner?.page?.picture(file, stamp) } else { picture = nil }
    if case .drawing(let node) = what { drawing = NSImage(data: Data(node.xml(look.drawn).utf8)) } else { drawing = nil }
    switch what {
    case .input(let input) where input.kind == .step: size = NSSize(width: 1.1 * em, height: 1)
    case .input(let input): size = input.kind == .text ? NSSize(width: room, height: look.tall + 8) : NSSize(width: 18, height: 18)
    case .amount: size = NSSize(width: room - 3 * em, height: 10)
    default:
      let own = picture?.size ?? drawing?.size ?? NSSize(width: 1, height: 1), part = min(1, wide / max(own.width, 1)); size = NSSize(width: own.width * part, height: own.height * part)
    }
    super.init()
  }
  required init(coder: NSCoder) { fatalError() }
  override func cellSize() -> NSSize { size }
  override func cellBaselineOffset() -> NSPoint {
    if case .input(let input) = what, input.kind != .step { return NSPoint(x: 0, y: input.kind == .text ? -8 : -4) }
    return .zero
  }
  override func draw(withFrame frame: NSRect, in view: NSView?) {
    if case .amount(let part) = what {
      look.field.setFill(); NSBezierPath(roundedRect: frame, xRadius: look.round, yRadius: look.round).fill()
      look.link.setFill(); NSBezierPath(roundedRect: NSRect(x: frame.minX, y: frame.minY, width: frame.width * max(0, min(part, 1)), height: frame.height), xRadius: look.round, yRadius: look.round).fill()
    }
    picture?.draw(in: frame); drawing?.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
  }
  override func wantsToTrackMouse() -> Bool { false }
}

/// The box of a code block, with round corners.
private final class Round: NSTextBlock {
  private let color: NSColor, radius: CGFloat
  init(_ look: Look) { color = look.field; radius = look.round; super.init() }
  required init?(coder: NSCoder) { fatalError() }
  override func drawBackground(withFrame frame: NSRect, in view: NSView?, characterRange: NSRange, layoutManager: NSLayoutManager) {
    // The frame has the space above the box and at its left.
    let left = width(for: .margin, edge: .minX), above = width(for: .margin, edge: .minY), box = NSRect(x: frame.minX + left, y: frame.minY + above, width: frame.width - left, height: frame.height - above)
    color.setFill(); NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius).fill()
  }
}
