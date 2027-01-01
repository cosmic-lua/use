import Host
import UIKit

/// The rendered text of a window. Each element of the text is a part of it, and only the elements that changed are made again. A position in it is not one in
/// the source: `letters` knows both.
class Sheet: Reader, UIGestureRecognizerDelegate {
  /// An element, the place that its look depends on, how it looks, and its words.
  private struct Part: Laid { var node: Node, place: Paper.Place, paper: Paper, words: NSAttributedString }
  private var parts: [Part] = [], rendered = Rendered(), works = false, sections: [Section] = []
  /// The folds that are open, by their number, and the present short forms of times.
  private var open: Set<Int> = [], short: [String: String] = [:]
  /// The free space below the paragraphs, for the comments.
  private var spaces: [Int: [Int: Double]] = [:]
  private let tap = UITapGestureRecognizer()
  private var fields: [Field] = [], mapped: Letters?, wide = 0.0

  static let face = NSAttributedString.Key("cosmic.face"), frames = NSAttributedString.Key("cosmic.frames"), thing = NSAttributedString.Key("cosmic.thing")

  override init(look: Look) {
    super.init(look: look); isEditable = false
    let tap = tap; tap.addTarget(self, action: #selector(tapped)); tap.delegate = self; addGestureRecognizer(tap)
  }
  required init?(coder: NSCoder) { fatalError("use init(look:)") }

  var letters: Letters {
    if let mapped { return mapped }
    let new = Letters(content.copy() as! NSString, parts.map(\.paper), rendered); mapped = new; return new
  }

  // MARK: The program

  /// Shows `new`, with its sections.
  func draw(_ new: Rendered, _ sections: [Section] = []) { rendered = new; self.sections = sections; short = [:]; mapped = nil; make() }
  /// Shows what the message `it` changes in the rendered text.
  func draw(_ it: Message, _ sections: [Section]) { var new = rendered; new.take(it.blocks ?? [], from: it.from ?? 1, gone: it.gone, ahead: it.ahead ?? 0); draw(new, sections) }
  /// Shows the open sections. The rendered text can be older than them, and then the next one comes.
  func outline(_ new: [Section]) { if rendered.nodes.filter(Self.isHeading).count == new.count { sections = new; make() } }
  private static func isHeading(_ node: Node) -> Bool { ["h1", "h2", "h3", "h4", "h5", "h6"].contains(node.name) }
  /// Returns the place of a comment on the letter `at`, and that of one on the whole text.
  func paragraph(_ at: Int) -> Seat? { parts.paragraph(at) }
  var head: Seat? { parts.head }
  /// Makes free space below paragraphs, by their element and their number.
  func space(_ new: [Int: [Int: Double]]) { if spaces != new { spaces = new; make() } }
  /// Returns the last letter of a paragraph, and that of the free space below it.
  func ends(_ n: Int, _ k: Int) -> (last: Int, free: Int?)? { parts.ends(n, k) }
  /// Shows other short forms of times.
  func tell(_ times: [String: String]) {
    let mine = times.filter { time, _ in parts.contains { $0.paper.times.contains(time) } }
    if !mine.isEmpty { short.merge(mine) { $1 }; make(again: { !$0.paper.times.isDisjoint(with: mine.keys) }) }
  }
  /// Opens or closes a fold, by its number.
  func turn(_ fold: Int) { open.formSymmetricDifference([fold]); make() }
  /// Says whether the program of the window works. The last steps then show the present one.
  func working(_ now: Bool) { if works != now { works = now; make() } }
  /// Draws the parts with pictures again, because one came.
  func pictured() { make(again: { $0.paper.items.contains { switch $0.what { case .image, .drawing: true; default: false } } }) }
  override func dressed() { super.dressed(); inset(); make(again: { _ in true }) }
  /// Ends the lines at the width of the style.
  private func inset() { if !aside { textContainerInset.right = max(bounds.width - look.pad - room, look.pad) } }
  override var lineHeight: CGFloat { (look.size * 1.4).rounded() }
  override var attributes: [NSAttributedString.Key: Any] { [.font: look.sans, .foregroundColor: look.text] }
  override func widened() { inset(); if room != wide { wide = room; make(again: { !$0.paper.items.isEmpty || $0.paper.lines.contains { $0.boxes.contains { if case .cell = $0.kind { true } else { false } } } }) }; place() }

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
    var new: [Part] = [], folds = 0, above = 0.0, same = 0
    for (n, node) in all.enumerated() {
      let its = spot(n, folds, above)
      if n == same, n < parts.count, parts[n].node == node, parts[n].place == its, !again(parts[n]) { new.append(parts[n]); same += 1 }
      else if case let late = parts.count - (all.count - n), late >= same, parts.indices.contains(late), parts[late].node == node, parts[late].place == its, !again(parts[late]) { new.append(parts[late]) }
      else { let paper = Paper(node, its, look.style, short: short); new.append(Part(node: node, place: its, paper: paper, words: string(paper, n))) }
      folds += its.open.count; above = new[n].paper.below
    }
    var ats: [Int] = [], at = 0; for one in new { ats.append(at); at += one.words.length }
    signs = heads.compactMap { n, its in new[n].paper.lines.first.flatMap { $0.range.length > 1 ? Sign(at: its.at, after: ats[n] + NSMaxRange($0.range) - 2, closed: its.closed) : nil } }
    // The elements from the end that did not change stay too, so that a long transcript does not jump.
    var ends = 0
    while ends < min(parts.count, new.count) - same, case let a = parts[parts.count - 1 - ends], case let b = new[new.count - 1 - ends], a.node == b.node && a.place == b.place && !again(a) { ends += 1 }
    if same == new.count && new.count == parts.count { return }
    let length = { (all: ArraySlice<Part>) in all.reduce(0) { $0 + $1.words.length } }
    let range = NSRange(location: length(parts[..<same]), length: length(parts[same..<(parts.count - ends)])), words = NSMutableAttributedString()
    new[same..<(new.count - ends)].forEach { words.append($0.words) }
    parts = new; mapped = nil
    if !aside, let full = owner?.page?.full, full.superview === owner, NSMaxRange(range) <= full.time { full.time += words.length - range.length }
    let top = contentOffset
    if let owner { owner.quietly { replace(range, with: words) } } else { replace(range, with: words) }
    contentOffset = top; place(); setNeedsLayout()
    // The box of a time stays if the time stands where it was.
    if !aside, let owner, let full = owner.page?.full, full.superview === owner, !(full.time < content.length && (textStorage.attribute(Self.face, at: full.time, effectiveRange: nil) as? Paper.Face)?.title == full.text && boxes(whole_(full.time) { $0.title == full.text }).first.map { convert($0, to: owner).origin == full.place.origin } == true) { full.removeFromSuperview() }
    if !aside { owner?.drawn() }
  }

  // MARK: The look

  /// A box around paragraphs: a code block, a quote, a fold, a line across the text or a row of a table. `top` and `foot` are the space between it and its words.
  /// It is an `NSObject`, because VoiceOver sends messages to each value of a text.
  final class Frame: NSObject { let kind: Paper.Kind, left: CGFloat, top: CGFloat, foot: CGFloat; var stacked = false; init(_ kind: Paper.Kind, left: CGFloat, top: CGFloat, foot: CGFloat) { self.kind = kind; self.left = left; self.top = top; self.foot = foot; super.init() } }
  /// The width of the words.
  private var room: CGFloat { aside ? max(bounds.width, 40) : max(min(bounds.width - 2 * look.pad, look.style.number("width", 640)), 40) }

  /// The space beside code in a paragraph.
  private static func space(_ face: Paper.Face, _ size: CGFloat) -> CGFloat { 0.3 * face.size * size }
  /// Returns the words of the part `number` with their fonts, colors and boxes.
  private func string(_ paper: Paper, _ number: Int) -> NSAttributedString {
    let out = NSMutableAttributedString(string: paper.text as String, attributes: attributes), size = look.size
    for run in paper.runs {
      let face = run.face; var its: [NSAttributedString.Key: Any] = [.font: look.face(face.size * size, bold: face.bold, mono: face.mono), Self.face: face]
      if let color = face.color { its[.foregroundColor] = look.named(color) }
      if face.italic { its[.obliqueness] = 0.2 }
      if face.struck { its[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
      if face.link != nil, !face.button { its[.underlineStyle] = NSUnderlineStyle.single.rawValue; if face.color == "soft" { its[.underlineColor] = look.line } }
      // The dots say that a tap shows more.
      if face.title != nil { its[.underlineStyle] = NSUnderlineStyle.single.union(.patternDot).rawValue }
      out.addAttributes(its, range: run.range)
    }
    // Code in a paragraph has space on both sides, where the page draws its box.
    for run in paper.runs where run.face.code && !run.face.button {
      let first = run.range.location, last = NSMaxRange(run.range) - 1
      for at in [first - 1, last] where at >= 0 && at < out.length && out.mutableString.character(at: at) != 10 { out.addAttribute(.kern, value: Self.space(run.face, size), range: out.mutableString.rangeOfComposedCharacterSequence(at: at)) }
    }
    for (k, item) in paper.items.enumerated() {
      let its = NSTextAttachment(), (picture, box) = drawn(item.what, "\(number) \(k)"); its.image = picture; its.bounds = box
      out.addAttributes([.attachment: its, Self.thing: Thing(item.what)], range: NSRange(location: item.at, length: 1))
    }
    var known: [ObjectIdentifier: Frame] = [:], n = 0; let lines = paper.lines
    /// Returns the look of a box.
    func frame(_ box: Paper.Box, _ left: CGFloat) -> Frame {
      if let one = known[ObjectIdentifier(box)] { return one }
      let at = left + box.left * size + (box.kind == .fold ? 5 : 0), one: Frame
      switch box.kind {
      case .code: one = Frame(box.kind, left: at, top: 10, foot: 10)
      case .words, .quote: one = Frame(box.kind, left: at, top: 0.3 * size, foot: 0.3 * size)
      case .cell(let row, _, let table): one = Frame(box.kind, left: at, top: row < 2 ? 7 : 5, foot: row == 0 || row == table.rows - 1 ? 8 : 5)
      default: one = Frame(box.kind, left: at, top: 0, foot: 0)
      }
      known[ObjectIdentifier(box)] = one; return one
    }
    /// The space between the left side of a box and its words.
    func pad(_ kind: Paper.Kind) -> CGFloat { switch kind { case .code: 14; case .words, .quote: 17; case .fold: 12; default: 0 } }
    while n < lines.count {
      // A row of a table is one line if all its cells fit beside each other. If not, they stand below each other.
      var count = 1, tabs: [NSTextTab] = [], first: CGFloat = 0
      if case let .cell(row, 0, table)? = lines[n].boxes.last?.kind {
        while n + count < lines.count, case let .cell(other, _, its)? = lines[n + count].boxes.last?.kind, its == table, other == row { count += 1 }
        let left = lines[n].boxes.dropLast().reduce(0) { $0 + $1.left * size + pad($1.kind) } + lines[n].boxes.last!.left * size
        if count == table.columns { (first, tabs) = columns(of: table, lines, n, out, left, room - left) }
      }
      let group = lines[n..<(n + count)], range = NSRange(location: group.first!.range.location, length: NSMaxRange(group.last!.range) - group.first!.range.location)
      if count > 1 && !tabs.isEmpty { for line in group.dropLast() { out.replaceCharacters(in: NSRange(location: NSMaxRange(line.range) - 1, length: 1), with: "\t") } }
      for (k, line) in group.enumerated() where tabs.isEmpty || k == 0 {
        let style = NSMutableParagraphStyle(), its = tabs.isEmpty ? line.range : range, face = out.attribute(Self.face, at: line.range.location, effectiveRange: nil) as? Paper.Face, high = ((line.high ?? (aside ? 1.45 : look.style.number("spacing", 1.4))) * (face?.size ?? 1) * size).rounded()
        // The cells of a row that stand below each other have the frame of the row's last cell only, for its line.
        var boxes = line.boxes; if !tabs.isEmpty { boxes = group.last!.boxes }
        var left = 0.0, frames: [Frame] = [], above = line.above * size, foot = 0.0
        let before = n + k > 0 ? lines[n + k - 1].boxes : [], next = tabs.isEmpty ? n + k + 1 : n + count, after = next < lines.count ? lines[next].boxes : []
        for box in boxes {
          let one = frame(box, left); left = one.left + pad(box.kind)
          let cell = { if case .cell = box.kind { true } else { false } }()
          if cell && tabs.isEmpty && k < count - 1 { continue }
          one.stacked = tabs.isEmpty; frames.append(one)
          if !before.contains(where: { $0 === box }) || cell { above += box.above * size + one.top }
          if !after.contains(where: { $0 === box }) { foot += one.foot }
        }
        style.minimumLineHeight = high; if !line.items { style.maximumLineHeight = high }
        // A sign with more letters, such as `10.`, needs more space before the words.
        let sign = line.hangs ? out.mutableString.range(of: "\t", range: line.range).location : NSNotFound, hang = sign == NSNotFound ? 1.1 * size : max(1.1 * size, out.attributedSubstring(from: NSRange(location: line.range.location, length: sign - line.range.location)).size().width + 0.35 * size)
        let own = max(left + line.left * size, line.hangs && line.left > 0 ? left + hang : 0)
        style.paragraphSpacingBefore = above; style.paragraphSpacing = foot; style.headIndent = own; style.firstLineHeadIndent = !tabs.isEmpty ? own + first : line.hangs ? max(own - hang, left) : own
        if boxes.contains(where: { $0.kind == .code }) { style.tailIndent = -14 }
        if !tabs.isEmpty { style.tabStops = tabs } else if line.hangs { style.tabStops = [NSTextTab(textAlignment: .left, location: own)] } else if let tab = line.tab { style.tabStops = [NSTextTab(textAlignment: .left, location: own + tab * size)] }
        style.alignment = count > 1 ? .left : line.side == .right ? .right : line.side == .middle ? .center : .left; style.lineBreakMode = line.cut ? .byTruncatingTail : .byWordWrapping
        out.addAttributes([.paragraphStyle: style, Self.frames: frames], range: its)
        // A line that is higher than its letters has them at its foot. This moves them to the middle.
        if !line.items, !line.free, let font = out.attribute(.font, at: line.range.location, effectiveRange: nil) as? UIFont { out.addAttribute(.baselineOffset, value: max((high - font.ascender + font.descender) / 2, 0), range: its) }
      }
      n += count
    }
    return out
  }
  /// Returns how the row of a table at the line `n` stands `left` points from the side: the space before its first cell, and a tab for each other cell. If a
  /// row does not fit in `room`, there are no tabs.
  private func columns(of table: Paper.Table, _ lines: [Paper.Line], _ n: Int, _ words: NSAttributedString, _ left: CGFloat, _ room: CGFloat) -> (CGFloat, [NSTextTab]) {
    func size(_ line: Paper.Line) -> CGFloat { words.attributedSubstring(from: NSRange(location: line.range.location, length: line.range.length - 1)).size().width.rounded(.up) }
    var wide = [CGFloat](repeating: 0, count: table.columns)
    for line in lines { if case let .cell(_, column, its)? = line.boxes.last?.kind, its == table { wide[column] = max(wide[column], size(line)) } }
    let breaks = CGFloat(table.columns - 1), all = wide.reduce(0, +); if table.columns < 2 || all + 14 * breaks > room { return (0, []) }
    let gap = all + 28 * breaks > room ? 14.0 : 28.0; var at = left, first: CGFloat = 0, tabs: [NSTextTab] = []
    for (k, its) in wide.enumerated() {
      let part = lines[n + k].side == .right ? 1.0 : lines[n + k].side == .middle ? 0.5 : 0
      if k == 0 { first = (its - size(lines[n])) * part } else { tabs.append(NSTextTab(textAlignment: part == 1 ? .right : part == 0 ? .left : .center, location: at + its * part)) }
      at += its + gap
    }
    return (first, tabs)
  }
  /// Returns how a picture, a field or an amount looks, and its place on the line.
  private func drawn(_ what: Paper.Thing, _ place: String) -> (UIImage?, CGRect) {
    let wide = room, em = look.size, long = min(max(wide - 8 * em, 6 * em), 24 * em)
    func fit(_ picture: UIImage?, _ size: CGSize?) -> (UIImage?, CGRect) {
      guard let size = size ?? picture?.size, size.width > 0 else { return (UIImage(), CGRect(x: 0, y: 0, width: 1, height: 1)) }
      let part = min(1, wide / size.width); return (picture ?? UIImage(), CGRect(x: 0, y: 0, width: size.width * part, height: size.height * part))
    }
    switch what {
    case .image(let file, let stamp, _, _): return fit(owner?.page?.picture(file, stamp), nil)
    case .drawing(let node):
      let xml = node.xml(look.drawn); return fit(owner?.page?.drawings.picture(xml, for: "\(owner?.id ?? "") \(place)"), Drawings.size(xml))
    case .input(let input) where input.kind == .text: return (UIImage(), CGRect(x: 0, y: -10, width: long, height: 34))
    case .input(let input):
      let sign = input.kind == .check ? (input.on ? "checkmark.square.fill" : "square") : (input.on ? "largecircle.fill.circle" : "circle")
      return (UIImage(systemName: sign)?.withTintColor(input.from == nil ? look.soft : look.link, renderingMode: .alwaysOriginal), CGRect(x: 0, y: -4, width: 20, height: 20))
    case .amount(let part):
      let size = CGSize(width: long - 3 * em, height: 10)
      return (UIGraphicsImageRenderer(size: size).image { _ in
        look.field.setFill(); UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: look.round).fill()
        look.link.setFill(); UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: size.width * max(0, min(part, 1)), height: 10), cornerRadius: look.round).fill()
      }, CGRect(origin: .zero, size: size))
    }
  }
  // The styles of the paragraphs set the heights of the lines.
  override func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<CGRect>, lineFragmentUsedRect used: UnsafeMutablePointer<CGRect>, baselineOffset: UnsafeMutablePointer<CGFloat>, in container: NSTextContainer, forGlyphRange: NSRange) -> Bool { false }
  override var textHeight: CGFloat {
    layoutManager.ensureLayout(for: textContainer)
    // The line behind the last line break is not a part of the text.
    let extra = layoutManager.extraLineFragmentRect; return extra.height > 0 ? extra.minY : layoutManager.usedRect(for: textContainer).maxY
  }

  override func line(of at: Int) -> CGRect {
    var glyphs = NSRange(), box = layoutManager.lineFragmentRect(forGlyphAt: layoutManager.glyphIndexForCharacter(at: at), effectiveRange: &glyphs).offsetBy(dx: textContainerInset.left, dy: textContainerInset.top)
    guard let style = textStorage.attribute(.paragraphStyle, at: at, effectiveRange: nil) as? NSParagraphStyle else { return box }
    let its = layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil), words = content.paragraphRange(for: NSRange(location: at, length: 0))
    if NSMaxRange(its) >= NSMaxRange(words) { box.size.height -= style.paragraphSpacing }
    if its.location <= words.location, box.height > style.minimumLineHeight { let above = min(style.paragraphSpacingBefore, box.height - style.minimumLineHeight); box.origin.y += above; box.size.height -= above }
    return box
  }
  /// The pictures of files in the text, each with its part of the source and its place.
  var images: [(file: String, part: NSRange?, box: CGRect)] {
    let manager = layoutManager, inset = textContainerInset, letters = letters; var out: [(String, NSRange?, CGRect)] = [], n = 0, past = parts.first?.words.length ?? 0
    textStorage.enumerateAttribute(Self.thing, in: NSRange(location: 0, length: content.length)) { one, range, _ in
      guard case .image(let file, _, _, let number)? = (one as? Thing)?.what, let size = (textStorage.attribute(.attachment, at: range.location, effectiveRange: nil) as? NSTextAttachment)?.bounds.size else { return }
      while range.location >= past, n + 1 < parts.count { n += 1; past += parts[n].words.length }
      let glyph = manager.glyphIndexForCharacter(at: range.location), line = manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil), at = manager.location(forGlyphAt: glyph)
      out.append((file, letters.picture(n, number), CGRect(x: inset.left + line.minX + at.x, y: inset.top + line.minY + at.y - size.height, width: size.width, height: size.height)))
    }
    return out
  }

  /// Returns the top and the foot of the words of a paragraph, without the space around it.
  private func tall(_ range: NSRange, _ origin: CGPoint) -> (top: CGFloat, foot: CGFloat) {
    let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil); var top = CGFloat.infinity, foot = 0.0
    let style = textStorage.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle, first = range.location == 0 || content.character(at: range.location - 1) == 10
    layoutManager.enumerateLineFragments(forGlyphRange: glyphs) { box, _, _, its, _ in
      let isFirst = first && its.location <= glyphs.location, isLast = NSMaxRange(its) >= NSMaxRange(glyphs)
      top = min(top, box.minY + (isFirst && box.minY > 0 ? style?.paragraphSpacingBefore ?? 0 : 0)); foot = max(foot, box.maxY - (isLast ? style?.paragraphSpacing ?? 0 : 0))
    }
    return (top + origin.y, foot + origin.y)
  }
  override func behind(_ seen: NSRange, _ origin: CGPoint) {
    // A box can begin above what is in sight, so its first and last paragraphs decide its place.
    var done: Set<ObjectIdentifier> = []; let whole = NSRange(location: 0, length: content.length), right = origin.x + room
    textStorage.enumerateAttribute(Self.frames, in: seen) { value, range, _ in
      for frame in value as? [Frame] ?? [] where done.insert(ObjectIdentifier(frame)).inserted {
        var from = range.location, to = NSMaxRange(range), part = NSRange()
        let has = { (at: Int) in (self.textStorage.attribute(Self.frames, at: at, longestEffectiveRange: &part, in: whole) as? [Frame])?.contains { $0 === frame } == true }
        while from > 0, has(from - 1) { from = part.location }
        while to < whole.length, has(to) { to = NSMaxRange(part) }
        let head = content.paragraphRange(for: NSRange(location: from, length: 0)), tail = content.paragraphRange(for: NSRange(location: to - 1, length: 0))
        let top = tall(head, origin).top - frame.top, foot = tall(tail, origin).foot + frame.foot, left = origin.x + frame.left
        switch frame.kind {
        case .code: look.field.setFill(); UIBezierPath(roundedRect: CGRect(x: left, y: top, width: right - left, height: foot - top), cornerRadius: look.round).fill()
        case .words: look.link.setFill(); UIRectFill(CGRect(x: left, y: top, width: 3, height: foot - top))
        case .quote: look.line.setFill(); UIRectFill(CGRect(x: left, y: top, width: 3, height: foot - top))
        case .fold: look.line.setFill(); UIRectFill(CGRect(x: left, y: top, width: 1, height: foot - top))
        case .rule: look.line.setFill(); UIRectFill(CGRect(x: left, y: top, width: right - left, height: 1))
        // A line above the table, one below, and a thinner one under its heading, as in static/style.css. If the cells of a row stand below each other, each
        // row has a line.
        case .cell(let row, _, let table):
          look.line.setFill(); let last = row == table.rows - 1
          if row == 0 { UIRectFill(CGRect(x: left, y: top, width: right - left, height: 2)) }
          if row == 0 || last || frame.stacked { UIRectFill(CGRect(x: left, y: foot - (last ? 2 : 1), width: right - left, height: last ? 2 : 1)) }
        }
      }
    }
    // Code in a paragraph, and buttons.
    textStorage.enumerateAttribute(Self.face, in: seen) { value, range, _ in
      guard let face = value as? Paper.Face, face.code || face.button else { return }
      let high = (face.size * look.size * 1.3).rounded() + (face.button ? 6 : 0), space = face.button ? 0 : Self.space(face, look.size)
      for box in face.button ? boxes(whole_(range.location) { $0.button && $0.link == face.link }) : pieces(range, space) {
        let place = CGRect(x: box.minX, y: box.maxY - high + (face.button ? 3 : 0), width: box.width, height: high)
        if !face.button { look.text.withAlphaComponent(0.13).setFill(); UIBezierPath(roundedRect: place, cornerRadius: look.round).fill(); continue }
        look.tag.setFill(); look.line.setStroke(); let edge = UIBezierPath(rect: place.insetBy(dx: 0.5, dy: 0.5)); edge.fill(); edge.stroke()
      }
    }
    super.behind(seen, origin)
  }
  /// Returns the box of the code `range` in each line, which is as wide as its letters there and `space` on both sides.
  private func pieces(_ range: NSRange, _ space: CGFloat) -> [CGRect] {
    let manager = layoutManager, all = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil), at = textContainerInset; var out: [CGRect] = []
    manager.enumerateLineFragments(forGlyphRange: all) { _, _, container, line, _ in
      var its = manager.characterRange(forGlyphRange: NSIntersectionRange(line, all), actualGlyphRange: nil)
      while its.length > 0, self.content.character(at: NSMaxRange(its) - 1) == 32 { its.length -= 1 }
      if its.length == 0 { return }
      let box = manager.boundingRect(forGlyphRange: manager.glyphRange(forCharacterRange: its, actualCharacterRange: nil), in: container)
      // The last letter has the space at its right already.
      let end = self.textStorage.attribute(.kern, at: NSMaxRange(its) - 1, effectiveRange: nil) == nil ? box.maxX + space : box.maxX
      out.append(CGRect(x: box.minX - space, y: box.minY, width: end - box.minX + space, height: box.height).offsetBy(dx: at.left, dy: at.top))
    }
    return out
  }
  /// Code in a paragraph goes to the next line as a whole. If it is longer than a line, it breaks at a space or after a slash.
  @objc(layoutManager:shouldBreakLineByWordBeforeCharacterAtIndex:) func breaks(_ manager: NSLayoutManager, before at: Int) -> Bool {
    guard at > 0, at < content.length, let face = textStorage.attribute(Self.face, at: at, effectiveRange: nil) as? Paper.Face, face.code, !face.button else { return true }
    let all = whole_(at) { $0.code && !$0.button }; if all.location == at { return true }
    // The row of a table has a tab for each cell, and does not break.
    guard let style = textStorage.attribute(.paragraphStyle, at: at, effectiveRange: nil) as? NSParagraphStyle, !(textStorage.attribute(Self.frames, at: at, effectiveRange: nil) as? [Frame] ?? []).contains(where: { if case .cell = $0.kind { !$0.stacked } else { false } }) else { return true }
    let words = NSMutableAttributedString(attributedString: textStorage.attributedSubstring(from: all)); words.removeAttribute(.paragraphStyle, range: NSRange(location: 0, length: words.length))
    if words.size().width <= textContainer.size.width - style.headIndent + min(style.tailIndent, 0) { return false }
    return [32, 47].contains(content.character(at: at - 1))
  }
  /// Returns the range around `at` in which all words satisfy `right`.
  private func whole_(_ at: Int, _ right: (Paper.Face) -> Bool) -> NSRange {
    var from = at, to = at, range = NSRange()
    while to < content.length, let face = textStorage.attribute(Self.face, at: to, effectiveRange: &range) as? Paper.Face, right(face) { to = NSMaxRange(range) }
    while from > 0, let face = textStorage.attribute(Self.face, at: from - 1, effectiveRange: &range) as? Paper.Face, right(face) { from = range.location }
    return NSRange(location: from, length: to - from)
  }

  // MARK: The person

  /// Returns what a tap at `point` does, or nil if it is only a tap on a text.
  private func does(_ point: CGPoint) -> (() -> Void)? {
    guard let at = letter(at: point) ?? letter(at: CGPoint(x: point.x, y: point.y - 6)) ?? letter(at: CGPoint(x: point.x, y: point.y + 6)), let owner else { return nil }
    if let thing = textStorage.attribute(Self.thing, at: at, effectiveRange: nil) as? Thing, case .input(var input) = thing.what, input.kind != .text, input.from != nil {
      return { [weak self] in
        let now = input.kind == .radio ? input.now : input.on ? input.off : input.yes
        self?.changed(input, to: now)
        // The next tap can come before the answer of the program.
        if input.kind == .check { input.on.toggle(); input.was = now; thing.what = .input(input) }
      }
    }
    guard let face = textStorage.attribute(Self.face, at: at, effectiveRange: nil) as? Paper.Face else { return nil }
    if face.link != nil { return { owner.follow(press: face.press, open: face.open) } }
    if let full = face.title, let page = owner.page {
      let from = whole_(at) { $0.time == face.time && $0.title == full }, was = page.full?.superview === owner ? page.full?.time : nil
      return { [weak self] in
        guard let self, was != from.location, let box = self.boxes(from).first else { return }
        page.full = Full(full, time: from.location, at: self.convert(box, to: owner), in: owner, self.look)
      }
    }
    if let fold = face.fold { return { [weak self] in self?.turn(fold); owner.page?.room() } }
    return nil
  }
  /// A tap in another part of the text removes the selection, unless this touch made it.
  // What the tap does depends on the box that is open now, and the choice of the window closes that.
  @objc private func tapped(_ tap: UITapGestureRecognizer) { let does = does(tap.location(in: self)); if aside { does?(); return }; if let owner { owner.choose(); owner.drop(before) }; does?() }
  override func acts(_ point: CGPoint, selected: Bool) -> Bool {
    if selected, let at = letter(at: point), (textStorage.attribute(Self.thing, at: at, effectiveRange: nil) as? Thing) == nil { return false }
    return does(point) != nil
  }
  // Only the tap runs beside the taps of the text. This view also answers for its own scroll, which must not move the page too.
  func gestureRecognizer(_ one: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer) -> Bool { one === tap }
  override func copy(_ sender: Any?) { if selectedRange.length > 0 { copies { UIPasteboard.general.string = letters.words(selectedRange) } } }

  /// Opens the folds that hide a part of the source, and returns where the text shows that part.
  func reveal(_ part: NSRange) -> NSRange? {
    if let found = letters.shows(part) { return found }
    // This looks at the text with all folds open, without drawing it.
    var papers: [Paper] = [], count = 0, folds: [(fold: Int, range: NSRange)] = [], at = 0; let shown = NSMutableString()
    for node in rendered.nodes {
      var its = Paper.Place(); its.fold = count; its.open = Array(repeating: true, count: node.count("details")); count += its.open.count
      let paper = Paper(node, its, look.style); papers.append(paper); shown.append(paper.text as String)
      folds += paper.folds.map { ($0.fold, NSRange(location: $0.range.location + at, length: $0.range.length)) }; at += paper.text.length
    }
    guard !Set(0..<count).isSubset(of: open), let found = Letters(shown, papers, rendered).shows(part) else { return nil }
    open.formUnion(folds.filter { NSIntersectionRange($0.range, found).length > 0 }.map(\.fold)); make()
    return letters.shows(part)
  }

  // MARK: Fields

  /// Puts the fields for words at their places in the text.
  private func place() {
    var used: [Field] = []
    textStorage.enumerateAttribute(Self.thing, in: NSRange(location: 0, length: content.length)) { value, range, _ in
      guard case .input(let input)? = (value as? Thing)?.what, input.kind == .text else { return }
      // Before the whole text has its layout, iOS only estimates where a line is.
      if used.isEmpty { layoutManager.ensureLayout(for: textContainer) }
      guard let box = boxes(range).first else { return }
      let one = fields.first { one in !used.contains { $0 === one } && one.input.block == input.block && one.input.name == input.name } ?? Field(input, self)
      one.take(input, look); if one.superview !== self { addSubview(one) }
      one.frame = CGRect(x: box.minX, y: box.maxY - 34, width: box.width, height: 34); used.append(one)
    }
    fields.filter { one in !used.contains { $0 === one } }.forEach { $0.removeFromSuperview() }; fields = used
  }
  /// Reports that the person changed a part of a form. The program changes the text.
  fileprivate func changed(_ input: Paper.Input, to now: String) {
    guard let owner, let from = input.from, now != input.was else { return }
    owner.page?.write("\(owner.id)/ctl", "change \(json(["block": input.block, "from": from, "was": input.was, "now": now, "name": input.name]))")
  }
}

/// What stands in a text beside words, as the value of an attribute.
private final class Thing: NSObject { var what: Paper.Thing; init(_ what: Paper.Thing) { self.what = what } }

/// A field for words in a form. The program gets each letter.
private final class Field: UITextField {
  private(set) var input: Paper.Input
  init(_ input: Paper.Input, _ sheet: Sheet) {
    self.input = input; super.init(frame: .zero); borderStyle = .roundedRect; autocorrectionType = .no; autocapitalizationType = .none; returnKeyType = .done; text = input.value
    addAction(UIAction { [weak self, weak sheet] _ in if let self { let now = self.text ?? ""; sheet?.changed(self.input, to: now); self.input.was = now } }, for: .editingChanged)
    addAction(UIAction { [weak sheet] _ in sheet?.owner?.page?.rests() }, for: .editingDidEnd)
    addAction(UIAction { _ in }, for: .editingDidEndOnExit)
  }
  required init?(coder: NSCoder) { fatalError() }
  func take(_ new: Paper.Input, _ look: Look) {
    // An answer to an earlier letter does not have the newest words.
    let was = input.was; input = new; if isFirstResponder { input.was = was }
    font = look.mono; textColor = look.text; backgroundColor = look.field; isEnabled = new.from != nil; if !isFirstResponder { text = new.value }
  }
}
