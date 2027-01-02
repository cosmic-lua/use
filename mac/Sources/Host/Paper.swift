import Foundation

/// A rendered text as an app draws it: words, how each part of them looks, and paragraphs in boxes. It has no user interface, so that each app gives it its
/// own. All sizes are in units of the size of the text. `Style.rendered` has those that static/style.css uses too.
public struct Paper {
  /// How words look. `color` is a name in the style, and nil is the color of a text.
  public struct Face: Hashable {
    public var size = 1.0, bold = false, italic = false, struck = false, mono = false, code = false, color: String?
    /// The address of a link, the address that the program found in the words, and whether the link is a button.
    public var link: String?, open: String?, press: String?, button = false
    /// The full time behind a short one, and the number of the fold that a click opens.
    public var time: String?, title: String?, fold: Int?
  }
  public struct Run { public var range: NSRange, face: Face }
  public enum Side { case left, middle, right }
  /// A paragraph. It ends with its line break. Without `high` it has the normal height of a line.
  public struct Line {
    public var range = NSRange(), high: Double?, above = 0.0, left = 0.0, boxes: [Box] = [], side = Side.left
    /// Whether a sign stands before the paragraph, whether the paragraph is one line that ends with `…`, the place of the words after a label, and
    /// whether it has a picture or a field.
    public var hangs = false, cut = false, tab: Double?, items = false
    /// Whether it is a step of a list, whose sign the person can press.
    public var step = false
    /// Whether it is only free space.
    public var free = false
  }
  public enum Kind: Equatable { case code, words, quote, fold, rule, cell(row: Int, column: Int, table: Table) }
  /// A box around paragraphs.
  public final class Box { public let kind: Kind, above: Double, left: Double; init(_ kind: Kind, above: Double, left: Double) { self.kind = kind; self.above = above; self.left = left } }
  public final class Table: Equatable { public var columns = 0, rows = 0; public static func == (a: Table, b: Table) -> Bool { a === b } }
  /// A part of a form that the person can change. `from` is its place in the text of the block, and a part without it cannot be changed.
  public struct Input: Equatable {
    public enum Kind { case text, check, radio, step }
    public var kind = Kind.text, block = 0, name = "", from: Int?, was = "", value = "", on = false, off = "", yes = "", now = ""
  }
  public enum Thing: Equatable { case image(file: String, stamp: String, alt: String, n: Int), drawing(Node), input(Input), amount(Double) }
  public struct Item { public var at: Int, what: Thing }
  /// Words of the element: their range here, their place in the text of the element (`Node.at`), and their length there, which is another one for a time.
  public struct Known { public var range: NSRange, at: Int, long: Int }
  /// Words that the text itself does not have, such as the sign of a list, and what a copy has in their place.
  public struct Made { public var range: NSRange, copy: String; public init(range: NSRange, copy: String) { self.range = range; self.copy = copy } }

  /// What the look of an element depends on beside itself.
  public struct Place: Equatable {
    public var first = true, above = 0.0
    /// The number of the first fold in it, and whether each of its folds is open.
    public var fold = 0, open: [Bool] = []
    /// Whether a closed section hides it. Then it has no words.
    public var hidden = false
    /// The free space below its paragraphs, by their number, and with the number -1 below all of it.
    public var rooms: [Int: Double] = [:]
    public init() {}
  }

  public private(set) var text = NSMutableString(), runs: [Run] = [], lines: [Line] = [], items: [Item] = [], known: [Known] = [], made: [Made] = [], times: Set<String> = []
  /// The parts that open folds show, with the number of each fold.
  public private(set) var folds: [(fold: Int, range: NSRange)] = []
  /// The space that the element wants below it.
  public private(set) var below = 0.0
  private var place: Place, style: Style, short: [String: String], left = 0.0, boxes: [Box] = [], sign: (text: String, face: Face)?, fold: Int, block = 0
  /// Whether a link that runs a command looks like words, as in an outline, and not like a button.
  private var plain = false
  /// Whether the words are in a line that stands back, where a link has the color of links.
  private var quiet = false

  /// `short` has the present short form of times.
  public init(_ node: Node, _ place: Place, _ style: Style, short: [String: String] = [:]) {
    self.place = place; self.style = style; self.short = short; fold = place.fold; below = place.above
    if place.hidden { return }
    block(node, Face(), top: true)
    if let room = place.rooms[-1] { free(room, []) }
  }

  // MARK: Words

  private var end: Int { text.length }
  private mutating func put(_ words: String, _ face: Face) {
    let range = NSRange(location: end, length: words.utf16.count); if range.length == 0 { return }
    text.append(words)
    if let last = runs.last, last.face == face { runs[runs.count - 1].range.length += range.length } else { runs.append(Run(range: range, face: face)) }
  }
  private mutating func make(_ words: String, _ face: Face, copy: String = "") { let from = end; put(words, face); made.append(Made(range: NSRange(location: from, length: end - from), copy: copy)) }
  /// Adds the words of `node`. As in a browser, space of any length is one space, and a paragraph does not begin with it.
  private mutating func words(_ node: Node, _ face: Face, from start: Int) {
    var out = "", at = node.at, from = at, space = end == start || [32, 0x2028].contains(text.character(at: end - 1))
    for one in node.text.unicodeScalars {
      let gap = one == " " || (9...13).contains(one.value), long = one.value > 0xffff ? 2 : 1
      if gap && space { raw(out, face, at: from); out = ""; from = at + long } else { out.unicodeScalars.append(gap ? " " : one) }
      space = gap; at += long
    }
    raw(out, face, at: from)
  }
  /// Adds words as they are, which are at `at` in the text of the element.
  private mutating func raw(_ all: String, _ face: Face, at: Int) { if all.isEmpty { return }; let range = NSRange(location: end, length: all.utf16.count); put(all, face); known.append(Known(range: range, at: at, long: range.length)) }
  private mutating func item(_ what: Thing, _ face: Face) { items.append(Item(at: end, what: what)); make("\u{fffc}", face) }

  /// Whether an element stands in a line of words.
  private func inline(_ node: Node) -> Bool { ["", "a", "abbr", "b", "br", "code", "del", "em", "i", "img", "input", "ins", "kbd", "label", "mark", "progress", "s", "small", "span", "strong", "sub", "sup", "time", "u"].contains(node.name) || node.has("choice") }
  /// `start` is the place where the paragraph begins, and `tab` is true if labels end at the same place.
  private mutating func inline(_ node: Node, _ face: Face, from start: Int, tab: Bool = false) {
    var face = face
    func gap(_ n: Int) -> String { n > 0 ? tab && n == 1 ? "\t" : "  " : "" }
    switch node.name {
    case "": return words(node, face, from: start)
    case "a":
      face.link = node["href"]; face.open = node["data-open"]; face.press = node["data-press"]; face.button = face.press != nil && !plain
      if quiet { face.color = "link" }
      if plain && face.press != nil { for kid in node.kids { inline(kid, face, from: start) }; return }
      if face.button { make("\u{a0}\u{a0}", face); face.color = "ink" } else if face.color != "soft" { face.color = "link" }
      for kid in node.kids { inline(kid, face, from: start) }
      if face.button { make("\u{a0}\u{a0}", face) }
      return
    case "b", "strong": face.bold = true; if face.color != "soft" { face.color = "ink" }
    case "em", "i": face.italic = true
    case "del", "s": face.struck = true
    case "code", "kbd": face.mono = true; face.code = node.name == "code"
    case "br": return put("\u{2028}", face)
    case "time":
      let full = node.words, now = node["datetime"].flatMap { short[$0] } ?? node["data-short"] ?? full, from = end
      face.time = node["datetime"]; face.title = node["data-long"]; face.size = style.rendered("time"); face.color = "soft"
      if let time = face.time { times.insert(time) }
      make(now, face, copy: full); known.append(Known(range: NSRange(location: from, length: end - from), at: node.kids.first?.at ?? 0, long: full.utf16.count)); return
    case "img":
      known.append(Known(range: NSRange(location: end, length: 1), at: node.at, long: 1)); return item(.image(file: node["data-file"] ?? "", stamp: node["data-stamp"] ?? "", alt: node["alt"] ?? "", n: node.at), face)
    case "progress": return item(.amount(Double(node["value"] ?? "") ?? 0), face)
    case "input":
      return item(.input(input(node)), face)
    case "label" where node.has("pick"):
      for (n, kid) in node.elements.enumerated() { if n > 0 { make("\u{a0}", face) }; inline(kid, face, from: start) }
      return
    case "label", "div":
      for (n, kid) in node.elements.enumerated() { make(gap(n), face); var its = face; if n == 0 && tab { its.color = "soft" }; inline(kid, its, from: start) }
      return
    case "span":
      if node.has("took") { make("  ", face) }
      if node.has("space") { return }
      if node.has("amount") { face.mono = true; face.size *= 0.875; face.color = "soft" }
      if let kind = node["class"], kind.hasPrefix("c-") { face.color = kind }
    default: break
    }
    for kid in node.kids { inline(kid, face, from: start) }
  }

  private func input(_ node: Node) -> Input {
    let kind: Input.Kind = node["type"] == "checkbox" ? .check : node["type"] == "radio" ? .radio : .text
    return Input(kind: kind, block: block, name: node["data-name"] ?? "", from: node["data-from"].flatMap { Int($0) }, was: node["data-was"] ?? "", value: node["value"] ?? "", on: node["checked"] != nil, off: node["data-off"] ?? "", yes: node["data-on"] ?? "", now: node["data-now"] ?? "")
  }

  // MARK: Paragraphs

  /// Ends the paragraph that began at `from`. An empty one goes away, unless a cell needs it.
  private mutating func ends(_ from: Int, _ line: Line, _ face: Face, empty: Bool = false) {
    var line = line
    // As in a browser, a paragraph does not end with a space.
    if end > from, text.character(at: end - 1) == 32, let last = known.last, NSMaxRange(last.range) == end {
      text.deleteCharacters(in: NSRange(location: end - 1, length: 1)); known[known.count - 1].range.length -= 1; known[known.count - 1].long -= 1; runs[runs.count - 1].range.length -= 1
      if runs[runs.count - 1].range.length == 0 { runs.removeLast() }
    }
    if end == from && !empty && !line.hangs { return }
    put("\n", face)
    line.range = NSRange(location: from, length: end - from); line.above = below; line.left = left; line.boxes = boxes; line.items = !line.step && items.last.map { $0.at >= from } == true
    lines.append(line); below = 0
    if !place.rooms.isEmpty, let room = place.rooms[lines.count { !$0.free } - 1] { free(room, boxes) }
  }
  /// Adds a paragraph that is only free space.
  private mutating func free(_ room: Double, _ boxes: [Box]) {
    if end == 0 { return }
    var line = Line(high: room, boxes: boxes); line.range = NSRange(location: end, length: 1); line.free = true; make("\n", Face()); lines.append(line)
  }
  /// Writes the sign that waits for its paragraph.
  private mutating func signs(_ line: inout Line) { if let one = sign { sign = nil; make(one.text + "\t", one.face); line.hangs = true } }
  private mutating func paragraph(_ kids: [Node], _ face: Face, _ line: Line = Line(), between: String = "") {
    var line = line
    if kids.allSatisfy({ $0.name.isEmpty && $0.text.allSatisfy(\.isWhitespace) }) { return }
    let from = end; signs(&line); let start = end
    for (n, kid) in kids.enumerated() { if n > 0 && !between.isEmpty { make(between, face) }; inline(kid, face, from: start, tab: line.tab != nil) }
    ends(from, line, face)
  }
  /// Writes kids of any kind. Those that stand in a line make a paragraph together.
  private mutating func flow(_ kids: [Node], _ face: Face, _ line: Line = Line(), between: String = "") {
    var row: [Node] = []
    for kid in between.isEmpty ? kids : kids.filter({ !$0.name.isEmpty }) {
      if inline(kid) { row.append(kid); continue }
      paragraph(row, face, line, between: between); row = []; block(kid, face)
    }
    paragraph(row, face, line, between: between)
  }
  private mutating func space(_ size: Double) { below = max(below, size) }
  /// Writes `inside` in a box. `room` is the space above and below the paragraphs in the box.
  private mutating func box(_ kind: Kind, _ inside: (inout Paper) -> Void) {
    if sign != nil { var line = Line(); let from = end; signs(&line); ends(from, line, Face()) }
    let was = left; boxes.append(Box(kind, above: below, left: left)); left = 0; below = 0
    inside(&self); boxes.removeLast(); left = was; below = 0
  }

  private mutating func block(_ node: Node, _ face: Face, top: Bool = false) {
    var face = face
    switch node.name {
    case "": if top { flow([node], face) }
    case "h1", "h2", "h3", "h4", "h5", "h6":
      let size = node.name < "h4" ? style.rendered(node.name) : 1; face.size *= size; face.bold = true; face.color = "ink"
      if !(top && place.first) { space(style.rendered("heading_above") * size) }
      paragraph(node.kids, face, Line(high: style.rendered(node.name == "h1" ? "h1_line" : "heading_line"))); space(style.rendered("heading_below") * size)
    case "p":
      flow(node.kids, face); space(style.rendered("paragraph"))
    case "ul", "ol":
      left += style.rendered("list"); var n = Int(node["start"] ?? "") ?? 1
      for one in node.elements { sign = (node.name == "ol" ? "\(n)." : "•", face); n += 1; flow(one.kids, face); if sign != nil { paragraph([Node("span")], face) } }
      left -= style.rendered("list"); space(style.rendered("paragraph"))
    case "pre":
      face.mono = true; face.size *= style.rendered("code")
      box(.code) { its in
        let from = its.end
        func walk(_ node: Node, _ face: Face) {
          if node.name.isEmpty { return its.raw(node.text, face, at: node.at) }
          var face = face; if let kind = node["class"], kind.hasPrefix("c-") { face.color = kind }
          node.kids.forEach { walk($0, face) }
        }
        walk(node, face)
        if its.end == from || its.text.character(at: its.end - 1) != 10 { its.put("\n", face) }
        var at = from
        while at < its.end { let next = its.text.range(of: "\n", range: NSRange(location: at, length: its.end - at)); its.lines.append(Line(range: NSRange(location: at, length: NSMaxRange(next) - at), boxes: its.boxes)); at = NSMaxRange(next) }
      }
      space(style.rendered("paragraph"))
    case "blockquote":
      let words = top; space(style.rendered(top && !place.first ? "section" : "paragraph")); if top && place.first { below = 0 }
      face.color = words ? "ink" : "soft"
      box(words ? .words : .quote) { $0.flow(node.kids, face) }
      space(style.rendered("paragraph"))
    case "hr": space(style.rendered("section")); if top && place.first { below = 0 }; box(.rule) { let from = $0.end; $0.ends(from, Line(high: 0.1), Face(size: 0.1), empty: true) }; space(style.rendered("paragraph"))
    case "table":
      let table = Table(), above = below; var row = 0
      func rows(_ node: Node) -> [Node] { node.name == "tr" ? [node] : node.kids.flatMap(rows) }
      let all = rows(node); table.columns = all.map(\.elements.count).max() ?? 0; table.rows = all.count
      for one in all {
        for column in 0..<table.columns {
          let cell = column < one.elements.count ? one.elements[column] : Node("td"); var its = face; if cell.name == "th" { its.bold = true; its.color = "ink" }
          var line = Line(); line.side = cell["align"] == "left" ? .left : cell["align"] == "center" ? .middle : .right
          below = row == 0 ? above : 0
          box(.cell(row: row, column: column, table: table)) { let from = $0.end; $0.flow(cell.kids, its, line); if $0.end == from { $0.ends(from, line, its, empty: true) } }
        }
        row += 1
      }
      space(style.rendered("paragraph"))
    case "form": block = Int(node["data-block"] ?? "") ?? 0; flow(node.kids, face); block = 0; space(style.rendered("block"))
    case "svg": let from = end; item(.drawing(node), face); ends(from, Line(), face)
    case "details": details(node, face)
    case "div" where node.has("fold"): outline(&face); var line = Line(high: style.rendered("fold_line")); line.cut = true; paragraph(node.kids, face, line); plain = false
    case "div" where node.has("act"): act(node, face)
    case "div" where node.has("quiet"): if !node.has("plain") { face.color = "soft"; face.size = style.rendered("time") }; plain = true; quiet = true; paragraph(node.kids, face); plain = false; quiet = false
    case "div" where node.has("in"): left += 1.6; stack(node, face, gap: 0.125, high: nil); left -= 1.6
    case "div" where node.has("stack"):
      let steps = node.elements.contains { $0.has("step") }, acts = node.elements.contains { $0.has("act") || $0.has("fold") }
      stack(node, face, gap: steps ? 0.13 : acts ? 0.125 : 0.5, high: steps ? 1.5 : nil)
    case "div" where node.has("step"): step(node, face)
    case "div" where node.has("row"): flow(node.kids, face, between: "  ")
    default: flow(node.kids, face)
    }
  }
  private mutating func stack(_ node: Node, _ face: Face, gap: Double, high: Double?) {
    for (n, kid) in node.elements.enumerated() {
      if n > 0 { space(gap) }
      if !inline(kid) { block(kid, face); continue }
      var line = Line(high: high); line.tab = kid.name == "label" || kid.has("choice") ? 7.75 : nil; paragraph([kid], face, line)
    }
  }
  /// Makes words small and gray, as all in an outline. An outline in another one has the same size.
  private mutating func outline(_ face: inout Face) { face.color = "soft"; face.size = style.rendered("fold"); plain = true }
  /// Writes a line of an outline: the sign of its state, its words, and what it took.
  private mutating func act(_ node: Node, _ face: Face) {
    if sign != nil { var line = Line(); let from = end; signs(&line); ends(from, line, face) }
    var face = face; outline(&face); var line = Line(high: style.rendered("fold_line")); let from = end, state = node.elements.first { $0.has("state") }
    if let state { var its = face; its.color = Self.colors[state["data-state"] ?? ""] ?? "soft"; for kid in state.kids { signs(kid, its) }; make("\t", face); line.hangs = true; left += 1.6 }
    let start = end; for one in node.elements where !one.has("state") { inline(one, face, from: start) }
    ends(from, line, face); if state != nil { left -= 1.6 }; plain = false
  }
  private static let colors = ["working": "link", "blocked": "link", "failed": "gone"]
  /// Writes the sign of a state, which can be a link.
  private mutating func signs(_ node: Node, _ face: Face) {
    var face = face; if node.name == "a" { face.link = node["href"]; face.press = node["data-press"] }
    if node.name.isEmpty { make(node.text, face) } else { for kid in node.kids { signs(kid, face) } }
  }
  /// Writes a step of a list: its sign, and its words beside that. The value of the sign is the state of the step.
  private mutating func step(_ node: Node, _ face: Face) {
    if sign != nil { var line = Line(); let from = end; signs(&line); ends(from, line, face) }
    var face = face, line = Line(); let from = end, state = node["data-state"] ?? ""; line.step = true; line.hangs = true
    face.bold = state == "working"; if state == "done" { face.color = "soft" }
    for one in node.elements where one.name == "input" { var its = input(one); its.kind = .step; its.value = state; item(.input(its), face) }
    for one in node.elements where one.has("state") { var its = face; its.color = Self.colors[state] ?? "soft"; for kid in one.kids { signs(kid, its) } }
    make("\t", face); left += 1.6; let start = end
    for one in node.elements where one.name != "input" && !one.has("state") { inline(one, face, from: start) }
    ends(from, line, face); left -= 1.6
  }
  private mutating func details(_ node: Node, _ face: Face) {
    var face = face; let n = fold, its = node.has("fold"), open = place.open.indices.contains(n - place.fold) && place.open[n - place.fold]
    fold += 1; if its { outline(&face) }; defer { plain = false }
    if let summary = node.elements.first(where: { $0.name == "summary" }) {
      var line = Line(high: style.rendered("fold_line")), head = face; line.cut = its; head.fold = n; sign = (open ? "▾" : "▸", head)
      left += 1; paragraph(summary.kids, head, line); left -= 1
    }
    let rest = node.elements.filter { $0.name != "summary" }, from = end, high = style.rendered("fold_line")
    if !open { fold += rest.reduce(0) { $0 + $1.count("details") } } else if its { space(0.25); box(.fold) { for one in rest { $0.stack(one, face, gap: 0.125, high: high) } } } else { flow(rest, face) }
    if open { folds.append((n, NSRange(location: from, length: end - from))) }
  }
}
