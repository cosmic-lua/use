// The tests that need no window: the arithmetic of the columns, the clipboard, marks, rendered texts and their sources.
import AppKit
import Desk
import Host

@MainActor func rules() {
  // The arithmetic.
  expect("a flex box divides by shares", divided(100, shares: [1, 3], least: 10, most: [.infinity, .infinity]) == [25, 75])
  expect("a part keeps its minimum", divided(100, shares: [0.01, 1], least: 34, most: [.infinity, .infinity]) == [34, 66])
  expect("a part keeps its maximum", divided(100, shares: [1, 1], least: 10, most: [20, .infinity]) == [20, 80])
  func rows_(_ count: Int, seen: Range<Int>) -> [Strip.Column] { (0..<count).map { n in var one = Strip.Column(id: "\(n)", size: 1, windows: []); one.seen = seen.contains(n); return one } }
  var strip = Strip(); strip.width = 1000; strip.lay(rows_(5, seen: 2..<4)); strip.shares = [0.6, 0.4]
  expect("the program says which columns are in view", strip.seen == [2, 3] && strip.more == 3 && strip.widths == [600, 400], (strip.seen, strip.widths))
  expect("a column out of view has the width of its place", (0..<5).map { strip.width(of: $0) } == [600, 400, 600, 400, 600])
  var colors = Colors(["string": [4, 3, 10, 2], "keyword": [0, 3]]); colors.edited(at: 5, was: 0, now: 2)
  expect("a color grows with its word, and the next ones move", colors.from == [0, 4, 16] && colors.to == [3, 9, 18], (colors.from, colors.to))

  // The clipboard as files, in a clipboard that no other program uses.
  let board = NSPasteboard.withUniqueName()
  func snarf(_ how: String, _ more: [String: Any] = [:]) -> [String: Any] {
    let asks = json(["kind": "snarf", "how": how].merging(more) { $1 }), it = try! JSONDecoder().decode(Message.self, from: Data(asks.utf8))
    do { return try Snarf.answer(it, board) } catch { return ["error": error.localizedDescription] }
  }
  func form(_ type: String) -> Data? { (snarf("read", ["name": type])["forms"] as? [String: String])?[type].flatMap { Data(base64Encoded: $0) } }
  func coded(_ text: String) -> String { Data(text.utf8).base64EncodedString() }
  _ = snarf("copy", ["forms": ["text/plain": coded("übër"), "text/html": coded("<b>übër</b>")]])
  expect("a copy has both forms for other programs", board.string(forType: .string) == "übër" && board.string(forType: .html) == "<meta charset='utf-8'><b>übër</b>", board.types ?? [])
  expect("a read gives a form as it was written", form("text/html") == Data("<b>übër</b>".utf8), snarf("read"))
  expect("the types are those of the web", Set(snarf("types")["types"] as? [String] ?? []) == ["text/plain", "text/html"], snarf("types"))
  let dot = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 3, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  board.clearContents(); board.setData(dot.tiffRepresentation, forType: .tiff)
  expect("a TIFF is a PNG too", form("image/png").flatMap { NSBitmapImageRep(data: $0) }?.pixelsWide == 3, snarf("types"))
  board.clearContents(); board.setData(NSAttributedString(string: "rich").rtf(from: NSRange(location: 0, length: 4)), forType: .rtf)
  expect("a rich text is HTML too", form("text/html").map { String(decoding: $0, as: UTF8.self) }?.contains("rich") == true, snarf("types"))
  board.clearContents(); expect("an empty clipboard adds nothing to the history", Snarf.kept("paste", board) == nil)
  board.setString("wren", forType: .string)
  expect("the history keeps what is pasted", Snarf.kept("paste", board) == #"{"forms":{"text/plain":"d3Jlbg=="},"how":"paste"}"#, Snarf.kept("paste", board) ?? "")
  board.setString("", forType: .init("org.nspasteboard.ConcealedType"))
  expect("the history leaves out a password", Snarf.kept("paste", board) == nil)
  board.releaseGlobally()

  // The marks.
  let ends = try! JSONDecoder().decode([Mark].self, from: Data(#"[{"id":"m1","kind":"box","on":{"from":4,"to":7},"points":[[0,0,-4,-2],[1,1,4,2]]},{"id":"m2","kind":"arrow","on":{"from":0,"to":3},"to":{"from":4,"to":7}},{"id":"m3","kind":"pen","on":{"from":0,"to":0,"picture":true,"wide":50},"path":"M1 2L3 4M5 -6L7 8"}]"#.utf8))
  expect("a box keeps its distance from each side of its words", ends[0].placed(on: CGRect(x: 10, y: 20, width: 30, height: 10)).points == [CGPoint(x: 6, y: 18), CGPoint(x: 44, y: 32)])
  expect("an arrow without points goes to the near side of its words", ends[1].placed(on: CGRect(x: 0, y: 0, width: 20, height: 10), end: CGRect(x: 50, y: 0, width: 20, height: 10)).points == [CGPoint(x: 23, y: 5), CGPoint(x: 45, y: 5)])
  expect("a mark on a picture changes its size with it", ends[2].placed(on: CGRect(x: 10, y: 10, width: 100, height: 50)).strokes == [[CGPoint(x: 12, y: 14), CGPoint(x: 16, y: 18)], [CGPoint(x: 20, y: -2), CGPoint(x: 24, y: 26)]])
  var follows = ends[0]; follows.edited(at: 4, was: 0, now: 2); expect("a mark moves with its words at once", follows.on.range == NSRange(location: 6, length: 3), follows.on.range)
  expect("a drag of a corner turns a box round", Placed(.box, [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 10)]).dragged(20, 0, end: 0).points == [CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 10)])

  // A rendered text and its source.
  let html = "<h1>One <em>two</em></h1>\n\n<p>Some <strong>bold</strong> &amp; <a href=\"./a.md:3\" data-open=\"a.md:3\">a.md:3</a>\nwords</p>\n\n<ul>\n<li>first</li>\n<li>second\n<ul>\n<li>inner</li>\n</ul></li>\n</ul>"
  let style = try! JSONDecoder().decode(Style.self, from: Data(##"{"scheme":"both","colors":{"paper":"#ffffff"},"night":{"paper":"#00000080"},"sans":["Plex"],"mono":["Menlo"],"sizes":{"size":20,"width":2},"rendered":{"list":1.5,"h1":2},"tags":"top"}"##.utf8))
  let its = tree(html).filter { !$0.name.isEmpty }.map { Paper($0, Paper.Place(), style) }
  expect("a rendered text has the words of its elements", its.map { String($0.text) } == ["One two\n", "Some bold & a.md:3 words\n", "•\tfirst\n•\tsecond\n•\tinner\n"], its.map { String($0.text) })
  expect("words keep their look", its[1].runs.first { $0.face.link != nil }?.face.open == "a.md:3" && its[1].runs.contains { $0.face.bold && $0.range == NSRange(location: 5, length: 4) }, its[1].runs)
  expect("the program gives the sizes", its[0].runs[0].face.size == 2, its[0].runs[0].face.size)
  expect("a list in a list stands further to the right", its[2].lines.map(\.left) == [1.5, 1.5, 3], its[2].lines.map(\.left))
  let all_ = its.map { String($0.text) }.joined() as NSString, source_ = "# One *two*\n\nSome **bold** & a.md:3\nwords\n\n- first\n- second\n  - inner\n"
  /// Returns the blocks for the elements of `html`, with their places and the length of their source.
  func blocks(_ html: String, _ places: [[Int]], _ sizes: [Int]) -> [Message.Block] {
    tree(html).filter { !$0.name.isEmpty }.enumerated().map { n, one in Message.Block(html: one.xml { _ in [:] }, places: places[n], size: sizes[n]) }
  }
  var rendered_ = Rendered(); rendered_.take(blocks(html, [[0, 2, 4, 0, 0, 1, 3, 0], [0, 0, 5, 0, 0, 2, 4, 0, 0, 2, 15, 0], [1, 2, 5, 0, 1, 3, 6, 0, 2, 5, 5, 0]], [13, 30, 27]))
  let letters = Letters(all_, its, rendered_)
  expect("a rendered place has its place in the source", letters.from(13) == 20 && letters.source(NSRange(location: 13, length: 4)) == NSRange(location: 20, length: 4), letters.from(13))
  struct Shown: Laid { var node: Node, place: Paper.Place, paper: Paper }
  func lay_(_ outline: Outline, _ html: String, over old: [Shown] = []) -> Outline.Change<Shown> { outline.lay(Rendered(html), over: old, again: { _ in false }) { node, place, _ in Shown(node: node, place: place, paper: Paper(node, place, style)) } }
  var outline_ = Outline(); outline_.sections = [Section(at: 0, closed: true, from: 5, to: 9), Section(at: 9, closed: false, from: 14, to: 20)]
  let heads_ = "<h1>A</h1><p>a</p><h1>B</h1>", closed_ = lay_(outline_, heads_ + "<p>b</p><p>c</p>"), more_ = lay_(outline_, heads_ + "<p>b</p><p>d</p><p>c</p>", over: closed_.parts)
  expect("a closed section hides its elements and has a sign", closed_.parts.map(\.place.hidden) == [false, true, false, false, false] && closed_.signs.map(\.closed) == [true, false], closed_.signs)
  expect("only a new element is made, between those that stay", closed_.fresh == 0..<5 && more_.fresh == 4..<5 && more_.range.length == 0 && lay_(outline_, heads_ + "<p>b</p><p>c</p>", over: closed_.parts).fresh == nil, (more_.fresh as Any, more_.range))
  var plan_ = Overview(bar: 20)
  plan_.columns = [0, 1].map { Overview.Part(id: "c\($0)", column: $0, box: CGRect(x: 100 * $0, y: 20, width: 100, height: 200), name: "") }
  plan_.windows = [0, 1].map { Overview.Part(id: "w\($0)", column: 0, box: CGRect(x: 0, y: 20 + 100 * $0, width: 100, height: 100), name: "") }
  expect("a point in the map has its window, or the column by its bar", plan_.hit(CGPoint(x: 50, y: 150))?.id == "w1" && plan_.hit(CGPoint(x: 150, y: 5))?.id == "c1", plan_)
  expect("a drag in the map is an act", plan_.place("w0", CGPoint(x: 50, y: 200)).map { plan_.move("w0", $0) } == "move c0 2" && plan_.place("c0", CGPoint(x: 180, y: 50)).map { plan_.move("c0", $0) } == "move 2", plan_)
  expect("the end of a paragraph is not the next one", letters.from(7) == 10 && letters.from(33) == 45 && letters.source(NSRange(location: 52, length: 5)) == NSRange(location: 64, length: 5), (letters.from(7), letters.from(33), letters.source(NSRange(location: 52, length: 5)) as Any))
  expect("a part of the source is found with its signs", letters.shows(NSRange(location: 27, length: 8)).map(all_.substring) == "& a.md:3", letters.shows(NSRange(location: 27, length: 8)) ?? "none")
  var link__ = Rendered(); link__.take(blocks("<p>a <a href=\"./x.md\">b</a> c</p>", [[0, 0, 2, 0, 0, 1, 1, 0, 0, 7, 2, 0]], [13]))
  let link_ = Letters("a b c\n" as NSString, tree("<p>a <a href=\"./x.md\">b</a> c</p>").map { Paper($0, Paper.Place(), style) }, link__)
  expect("a part of the source with a link is found by its words there", link_.shows(NSRange(location: 0, length: 13)) == NSRange(location: 0, length: 5), link_.shows(NSRange(location: 0, length: 13)) ?? "none")
  // Letters that stand as a whole for their source, and an image.
  let whole_ = "<p>a &lt; b <img data-file=\"/c.png\" alt=\"\"> d</p>", wholes = tree(whole_).map { Paper($0, Paper.Place(), style) }
  var one_ = Rendered(); one_.take(blocks(whole_, [[0, 0, 2, 0, 0, 0, 1, 4, 0, 0, 3, 0, 0, 0, 1, 10, 0, 0, 2, 0]], [22]), ahead: 1)
  let whole = Letters(wholes[0].text, wholes, one_)
  expect("letters that stand for others are taken as a whole", whole.source(NSRange(location: 2, length: 1)) == NSRange(location: 3, length: 4) && whole.shows(NSRange(location: 4, length: 1)) == NSRange(location: 2, length: 1), whole.source(NSRange(location: 2, length: 1)) as Any)
  expect("a selection with a picture has its source", whole.source(NSRange(location: 4, length: 3)) == NSRange(location: 8, length: 12) && whole.shows(NSRange(location: 12, length: 1)) == NSRange(location: 6, length: 1), whole.source(NSRange(location: 4, length: 3)) as Any)
  expect("a picture has its part of the source", whole.picture(0, 6) == NSRange(location: 10, length: 10), whole.picture(0, 6) as Any)
  one_.take([], from: 1, gone: 0, ahead: 0)
  expect("a change ahead of a block moves its places", Letters(wholes[0].text, wholes, one_).picture(0, 6) == NSRange(location: 9, length: 10), one_.ahead)
  expect("a call has the name of its file or its command", [("a1/body", "x"), ("a1/ctl", "press Get x"), ("a1/ctl", "a\nplumb secret"), ("page/layout", "[]"), ("a1/ctl", "")].map { Measures.named($0, $1) } == ["body", "press Get", "plumb", "layout", ""], Measures.named("a1/ctl", ""))
  var kept: [String] = [], takes = false; let measures = Measures(quiet: ["draw"]) { if takes { kept.append($0) }; return takes }
  measures.add("round", "body", 1.234, at: Date(timeIntervalSince1970: 1)); measures.flush(); for n in 0..<1200 { measures.add("draw", "body", Double(n)) }
  takes = true; measures.flush(); measures.flush()
  expect("records wait for the machine, and too many are counted", kept.count == 1 && kept[0].hasPrefix(#"[{"at":1000,"kind":"round","ms":1.23,"name":"body"},"#) && kept[0].contains(#""kind":"lost","more":{"count":201}"#), kept.map { $0.prefix(80) + "..." + $0.suffix(120) })
  expect("the status has links", pieces("<a href=\"!Do%20it\" data-press=\"Do it\">Do &amp; it</a> x") == [Piece(text: "Do & it", link: "!Do%20it", press: "Do it"), Piece(text: " x")])
  expect("the style has colors and sizes", style.color("paper", dark: false) == [1, 1, 1, 1] && style.color("paper", dark: true)?.last.map { abs($0 - 0.5) < 0.01 } == true && style.number("width", 0) == 40)
}
