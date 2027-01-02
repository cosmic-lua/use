import Foundation

/// A sign at a heading that closes or opens its section. `at` is the heading in the source, and `after` the last letter of its line in the text that has the sign.
public struct Sign: Equatable {
  public var at: Int, after: Int, closed: Bool
  public init(at: Int, after: Int, closed: Bool) { self.at = at; self.after = after; self.closed = closed }
}

/// An element of a rendered text that an app has put on the screen, and the place that its look depends on.
public protocol Laid { var node: Node { get }; var place: Paper.Place { get }; var paper: Paper { get } }

/// Which sections and folds of a rendered text are closed, and the free space in it. It finds what changes on the screen with the text.
public struct Outline {
  public var sections: [Section] = []
  /// The free space for comments: below the paragraphs of an element, by their numbers.
  public var spaces: [Int: [Int: Double]] = [:]
  /// The folds that are open, by their number.
  public private(set) var open: Set<Int> = []
  /// Whether each fold is open at first, as its view said last.
  private var begins: [Bool] = []
  public init() {}

  private static func isHeading(_ node: Node) -> Bool { ["h1", "h2", "h3", "h4", "h5", "h6"].contains(node.name) }
  /// Whether `sections` are those of the text. The text can be older than them.
  public static func fits(_ sections: [Section], _ text: Rendered) -> Bool { text.nodes.filter(isHeading).count == sections.count }
  /// Opens or closes a fold, by its number.
  public mutating func turn(_ fold: Int) { open.formSymmetricDifference([fold]) }
  /// Takes the folds of a text. A fold keeps what the person opened or closed, until its view says something else.
  public mutating func take(_ text: Rendered) {
    let first = text.nodes.flatMap(\.folds)
    for (n, its) in first.enumerated() where n < begins.count ? its != begins[n] : its { if its { open.insert(n) } else { open.remove(n) } }
    begins = first
  }
  /// Opens the folds that hide a part of the source, and returns whether there were any. This looks at the text with all folds open, without drawing it.
  public mutating func reveal(_ part: NSRange, _ text: Rendered, _ style: Style) -> Bool {
    var papers: [Paper] = [], count = 0, folds: [(fold: Int, range: NSRange)] = [], at = 0; let shown = NSMutableString()
    for node in text.nodes {
      var its = Paper.Place(); its.fold = count; its.open = Array(repeating: true, count: node.count("details")); count += its.open.count
      let paper = Paper(node, its, style); papers.append(paper); shown.append(paper.text as String)
      folds += paper.folds.map { ($0.fold, NSRange(location: $0.range.location + at, length: $0.range.length)) }; at += paper.text.length
    }
    guard !Set(0..<count).isSubset(of: open), let found = Letters(shown, papers, text).shows(part) else { return false }
    open.formUnion(folds.filter { NSIntersectionRange($0.range, found).length > 0 }.map(\.fold)); return true
  }

  /// The elements of a text on the screen after a change. `fresh` are the numbers of those that are new there, in the place of the part `range` of the text
  /// before. It is nil if nothing changes.
  public struct Change<Part> { public var parts: [Part], signs: [Sign], fresh: Range<Int>?, range = NSRange() }

  /// Lays out `text`, which was on the screen as `old`. An element stays if it and its place are the same and `again` is not true for it, also if the ones
  /// before it became more or fewer. `make` makes the others.
  public func lay<Part: Laid>(_ text: Rendered, over old: [Part], again: (Part) -> Bool, make: (Node, Paper.Place, Int) -> Part) -> Change<Part> {
    let all = text.nodes, (hidden, heads) = closed(all)
    var new: [Part] = [], folds = 0, above = 0.0, same = 0, ends = 0
    for (n, node) in all.enumerated() {
      var its = Paper.Place(); its.first = n == 0; its.above = above; its.hidden = hidden.contains(n); its.rooms = spaces[n] ?? [:]
      its.fold = folds; its.open = (0..<node.count("details")).map { open.contains(folds + $0) }
      func stays(_ k: Int) -> Bool { old.indices.contains(k) && old[k].node == node && old[k].place == its && !again(old[k]) }
      let late = old.count - (all.count - n)
      if n == same && stays(n) { new.append(old[n]); same += 1 } else if late >= same && stays(late) { new.append(old[late]); ends += 1 } else { new.append(make(node, its, n)); ends = 0 }
      folds += its.open.count; above = new[n].paper.below
    }
    var at = 0; let ats = new.map { one in defer { at += one.paper.text.length }; return at }
    let signs = heads.compactMap { n, its in new[n].paper.lines.first.flatMap { $0.range.length > 1 ? Sign(at: its.at, after: ats[n] + NSMaxRange($0.range) - 2, closed: its.closed) : nil } }
    if same == new.count && new.count == old.count { return Change(parts: new, signs: signs, fresh: nil) }
    let length = { (some: ArraySlice<Part>) in some.reduce(0) { $0 + $1.paper.text.length } }
    return Change(parts: new, signs: signs, fresh: same..<(new.count - ends), range: NSRange(location: length(old[..<same]), length: length(old[same..<(old.count - ends)])))
  }
  /// Returns the numbers of the elements that closed sections hide, and the headings that have a sign. Without one element for each heading, it is not clear
  /// which section belongs to an element.
  private func closed(_ all: [Node]) -> (hidden: Set<Int>, heads: [(n: Int, its: Section)]) {
    guard all.filter(Self.isHeading).count == sections.count else { return ([], []) }
    var section = 0, past = 0, hidden = Set<Int>(), heads: [(n: Int, its: Section)] = []
    for (n, node) in all.enumerated() {
      if Self.isHeading(node) {
        let its = sections[section]; section += 1
        // A sign needs something between this heading and the next.
        if its.at >= past { past = 0; if n + 1 < all.count, !(Self.isHeading(all[n + 1]) && sections[section].at >= its.to) { heads.append((n, its)); if its.closed { past = its.to } }; continue }
      }
      if past > 0 { hidden.insert(n) }
    }
    return (hidden, heads)
  }
}
