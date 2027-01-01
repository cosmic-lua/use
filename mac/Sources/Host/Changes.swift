import Foundation

/// Random changes of a rendered text, for the tests of both apps. An app draws only the elements that changed, and must then show what it shows if it draws all
/// of them anew. tests/draw_test.tl does the same with the page.
public struct Changes {
  private var state: UInt64
  /// The blocks that the text has after the changes so far.
  private var all: [Message.Block] = [], forms = 0
  private init(_ seed: Int) { state = UInt64(seed) }

  /// Makes `steps` changes for each of `seeds`, from an empty text on. `take` draws a change, `turn` opens or closes a fold, and `has` gives what shows then.
  /// `wants` gives what shows if the blocks are drawn anew with these open folds. Returns the first difference, or nil.
  public static func fault(_ seeds: ClosedRange<Int>, steps: Int, take: (Message) -> Void, turn: (Int) -> Void, has: () -> [String], wants: (Message, Set<Int>) -> [String]) -> String? {
    var open: Set<Int> = []
    for seed in seeds {
      var its = Changes(seed); take(Message(ahead: 0, blocks: [], from: 1, kind: .html))
      for step in 1...steps {
        let was = its.all, change = its.next(); take(change)
        let folds = its.all.filter { $0.html.hasPrefix("<details") }.count
        if folds > 0, its.below(3) == 0 { let fold = its.below(folds); turn(fold); open.formSymmetricDifference([fold]) }
        let has = has(), wants = wants(Message(ahead: change.ahead, blocks: its.all, from: 1, kind: .html), open)
        if has == wants { continue }
        let n = zip(has, wants).prefix { $0 == $1 }.count, line = { (all: [String]) in n < all.count ? all[n] : "nothing" }
        return "seed \(seed), change \(step), open folds \(open.sorted()): shows \(line(has)) and not \(line(wants))\nbefore: \(was.map(\.html))\nfrom \(change.from ?? 0), gone \(change.gone ?? 0): \((change.blocks ?? []).map(\.html))"
      }
    }
    return nil
  }

  /// Returns a number from 0 to less than `most`.
  private mutating func below(_ most: Int) -> Int { state = (state * 1_103_515_245 + 12_345) % 2_147_483_648; return Int(state / 65_536) % most }
  private mutating func words() -> String {
    (0...below(4)).map { _ in ["one", "two", "&amp;", "é😀", "<strong>bold</strong>", "<code>code</code>", "<a href=\"./a.md\" data-open=\"a.md\">a.md</a>"][below(7)] }.joined(separator: " ")
  }
  private mutating func block() -> String {
    switch below(10) {
    case 0...2: "<p>\(words())</p>"
    case 3: "<h2>\(words())</h2>"
    case 4: "<ul>\n<li>\(words())</li>\n<li>\(words())</li>\n</ul>"
    case 5: "<blockquote>\n<p>\(words())</p>\n</blockquote>"
    case 6: "<pre><code>\(words())\n</code></pre>"
    case 7: "<details>\n<summary>\(words())</summary>\n<p>\(words())</p>\n</details>"
    case 8: "<table>\n<thead>\n<tr><th>\(words())</th><th>\(words())</th></tr>\n</thead>\n<tbody>\n<tr><td>\(words())</td><td>\(words())</td></tr>\n</tbody>\n</table>"
    default: form()
    }
  }
  /// Each form of a text has a number of its own.
  private mutating func form() -> String { forms += 1; return "<form class=\"block\" data-block=\"\(forms)\"><p><input type=\"text\" data-name=\"a\" value=\"\(below(3))\" data-from=\"1\"> \(words())</p></form>" }
  /// Gives all words of `html` one place in the source, behind a sign.
  private static func placed(_ html: String) -> Message.Block {
    let long = tree(html).reduce(0) { $0 + $1.words.utf16.count }; return Message.Block(html: html, places: [0, 1, long, 0], size: long + 2)
  }
  private mutating func next() -> Message {
    let from = below(all.count + 1), how = below(5); var gone = min(below(3), all.count - from), coming = (0..<below(all.count > 12 ? 2 : 4)).map { _ in Self.placed(block()) }
    // A paragraph that grows, a form with another value, and blocks that come as they were.
    if how == 0, from < all.count, all[from].html.hasSuffix("</p>") { gone = 1; coming.insert(Self.placed("\(all[from].html.dropLast(4)) \(words())</p>"), at: 0) }
    if how == 0, from < all.count, all[from].html.hasPrefix("<form") { gone = 1; coming = [Self.placed(all[from].html.replacing(/value="\d"/, with: "value=\"\(below(3))\""))] }
    if how == 1 { coming = (all[from..<min(from + below(2), all.count)] + coming + all[max(from, from + gone - 1)..<(from + gone)]).filter { !$0.html.hasPrefix("<form") } }
    all.replaceSubrange(from..<(from + gone), with: coming)
    return Message(ahead: below(3), blocks: coming, from: from + 1, gone: gone, kind: .html)
  }
}

/// Returns what `value` says about itself, without the addresses of its objects.
public func plain(_ value: Any) -> String { "\(value)".replacing(/0x[0-9a-f]+/, with: "") }
/// Returns a rectangle for a comparison. Sums of parts differ in the last digits.
public func plain(_ one: CGRect) -> String { [one.minX, one.minY, one.width, one.height].map { String(format: "%.2f", $0 + 0.001) }.joined(separator: " ") }
