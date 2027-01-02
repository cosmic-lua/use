// Tests the windows of the app without a person: `check ROOT OUT DOOR`. ROOT is the folder that `cmd/mac/main.tl` lays out, OUT gets a disk and pictures, and DOOR is
// the address of a `cosmic machine --page`, with its code.
// It shows no window on the screen, so it also works while the screen is locked.
import AppKit
import ImageIO
import Desk
import Host
import Inside

setvbuf(stdout, nil, _IOLBF, 0)
/// Whether the long tests run too, as they do each week (.github/workflows/weekly.yml).
let weekly = ProcessInfo.processInfo.environment["FULL"] == "1"
var wrong = 0
func expect(_ what: String, _ right: Bool, _ is_: @autoclosure () -> Any = "") { print(right ? "ok   \(what)" : "FAIL \(what): \(is_())"); if !right { wrong += 1 } }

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

/// Stands for the keychain, with the key of the person's keys.
final class Held: Secret { var key: Data?; func get() -> Data? { key }; func put(_ key: Data) { self.key = key } }
/// Stands for the Secure Enclave and for a passkey, which need a person.
final class Stand: Seal {
  let key = Data((0..<32).map { _ in UInt8.random(in: 0...255) }); var refuses = false, asked = 0
  func make() async throws -> (key: Data, record: Data) { let record = Data("{\"stand\": 1}".utf8); return (try await open(record), record) }
  func open(_ record: Data) async throws -> Data { asked += 1; if refuses { throw Fault("nobody confirmed") }; return key }
}
/// Stands for the keychain, with the key of a saved machine.
final class Kept: Safe { var key: Data?; func put(_ key: Data) { self.key = key }; func take() -> Data? { defer { key = nil }; return key } }
let safe = Kept()
let seal = Stand(), pass = Stand(), root = URL(fileURLWithPath: CommandLine.arguments[1]), out = URL(fileURLWithPath: CommandLine.arguments[2]), disk = out.appendingPathComponent("disk"), keys = Held()
NSApplication.shared.setActivationPolicy(.prohibited)
/// The address that `cosmic machine --page` printed, with its code. Its Claude Code is a stand-in (cmd/mac/main.tl).
let door = CommandLine.arguments[3], places = Places(disk: disk, computer: String(door.split(separator: "/sign-in")[0])), computer = Computer(places), folders = Folders(first: disk)
/// The keys and the safe of the environment `work`.
let work = (keys: Held(), safe: Kept())
let desk = Desk(of: folders, seal: seal, pass: pass, fonts: root.appendingPathComponent("fonts")) { name in
  let first = name.isEmpty, its = Places(disk: folders.folder(name), computer: places.computer), there = first ? computer : Computer(its, cookie: disk)
  return Environment(name: name, places: its, computer: there, keys: first ? keys : work.keys, carry: Inside.carry(its, parts: root, computer: there), nap: Nap(its, build: "1", safe: first ? safe : work.safe))
}, page = desk.page

/// Waits until `right` is true, for 30 seconds at most.
@discardableResult func until(_ what: String, _ is_: @autoclosure () -> Any = "", within limit: Double = 30, _ right: () -> Bool) -> Bool {
  let end = Date(timeIntervalSinceNow: limit)
  while !right() && Date() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
  expect(what, right(), is_()); return right()
}
func settle(_ seconds: Double = 0.3) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)); let end = Date(timeIntervalSinceNow: 10); while !page.settled && Date() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) } }
func picture(_ name: String) { settle(); page.picture(out.appendingPathComponent("\(name).png")) }

let began = Date()
page.start()
until("the machine starts, and shows home.md") { page.ready && page.text("home.md")?.hasPrefix("# ") == true }
print(String(format: "     it took %.2f s", -began.timeIntervalSinceNow))
page.ask("home.md", "ls ~/.cache/cosmic/standalone 2> /dev/null; echo no more")
until("the app has all programs of a start compiled", page.text("+ls") ?? "") { page.text("+ls") == "no more\n" || page.text("+ls") == "no more" }
page.press("Del", in: "+ls"); until("the window of the list closes") { page.tag("+ls") == nil }; page.clear("home.md")
picture("1-start")
// The settings as a person has them who changes them. Each command takes space from the windows of its column for a moment, and here home.md is alone.
page.ask("home.md", "cp -r /use/original/*.tl /use/original/themes ~"); settle(1); page.clear("home.md"); settle()
// home.md has a list with the numbers 9 to 12.
let (nine, twelve) = (page.place("Programs", in: "home.md"), page.place("Connections", in: "home.md"))
expect("numbers of one and two digits stand beside their words", nine != nil && nine!.minX == twelve?.minX && twelve!.minY - nine!.minY < 3.5 * nine!.height, [nine, twelve])
expect("code in a line has space beside it", { let (before, code) = (page.place("type", in: "home.md"), page.place("~/home.md", in: "home.md")); return before != nil && code != nil && code!.minX - before!.minX - before!.width > 7 }(), [page.place("type", in: "home.md"), page.place("~/home.md", in: "home.md")])

// A line that is longer than the tag.
let words = String(repeating: "words of a long line ", count: 12)
let still = page.starts("home.md")
for name in ["home.md", nil] {
  page.line(name, words); settle(); expect("a tag grows with the rows of its line, with all of its letters (\(name ?? "the page"))", page.rows(name).count > 1 && page.rows(name).whole, page.rows(name))
  if name != nil {
    picture("rows"); expect("the text below it does not move", page.starts("home.md")?.letter == still?.letter, page.starts("home.md") as Any)
    page.leaves("home.md"); expect("it moves below the tag when the person leaves the tag", page.starts("home.md").map { $0.letter > $0.tag } == true, page.starts("home.md") as Any)
    page.scroll("home.md", to: -1000); expect("the person can scroll to the covered lines", page.starts("home.md").map { $0.letter > $0.tag } == true, page.starts("home.md") as Any)
  }
  page.clear(name); settle(); expect("and has one row again without it", page.rows(name) == (1, true), page.rows(name))
  if name != nil { expect("and the text is where it was", page.starts("home.md")?.letter == still?.letter, page.starts("home.md") as Any) }
}
// A tag at rest hides its commands.
page.leaves("home.md"); settle(); let quiet = page.seen("home.md"); picture("rests")
expect("at rest, a tag shows its name, a sign and the bar", quiet.words.hasPrefix("home.md … |") && quiet.close, quiet)
expect("and that of the page its sign", page.seen(nil).words.hasPrefix("… |") && page.seen(nil).close, page.seen(nil))
page.nears("home.md", true); settle(0.1); expect("a mouse on its way opens nothing", page.seen("home.md").words == quiet.words, page.seen("home.md"))
settle(0.4); expect("a mouse that rests on the name opens the commands", page.seen("home.md").words == page.tag("home.md") && page.seen("home.md").close, page.seen("home.md"))
expect("and the text below does not move", page.starts("home.md")?.letter == still?.letter, page.starts("home.md") as Any)
page.nears("home.md", false); settle(0.4); expect("they close after the mouse has left", page.seen("home.md").words == quiet.words, page.seen("home.md"))
let many = page.names; page.clicks("|", in: "home.md", rests: true); settle(); expect("a press on a tag at rest puts the cursor in the line and runs nothing", page.cursor("home.md") == page.tag("home.md")?.utf16.count && page.names == many, [page.cursor("home.md") as Any, page.names])
page.line("home.md", "echo one two"); page.leaves("home.md"); settle(); page.clicks("two", in: "home.md", rests: true); settle()
expect("a press on a word of the line goes there", page.cursor("home.md").map { (page.tag("home.md")! as NSString).range(of: "two").contains($0) } == true, page.cursor("home.md") as Any); page.clear("home.md"); page.leaves("home.md"); settle()
page.line("home.md", "echo " + String(repeating: "many words ", count: 30)); page.leaves("home.md"); settle(0.4); let stays_ = page.stays("home.md")
page.nears("home.md", true); settle(0.5); expect("a tag with several rows at rest keeps its place when it opens", stays_.count == 2 && page.seen("home.md").words == page.tag("home.md") && page.stays("home.md") == stays_, [stays_, page.stays("home.md")])
page.nears("home.md", false); settle(0.4); expect("and when it closes", page.stays("home.md") == stays_, page.stays("home.md")); page.clear("home.md"); page.leaves("home.md"); settle()

page.line("home.md", "echo hello from the mac"); page.enter()
until("a typed line runs", page.names) { page.text("+echo")?.contains("hello from the mac") == true }
until("the window of the output is only as high as its text", page.height("+echo") ?? -1) { (page.height("+echo") ?? 999) < 200 }

page.line("home.md", "echo one after"); page.enter(); expect("Enter empties the line at once", page.tag("home.md")?.hasSuffix("| ") == true, page.tag("home.md") ?? "")
page.line("home.md", "echo the other"); page.enter(); until("a line typed before the answer runs too, and goes", page.tag("home.md") ?? "") { ["+echo", "+echo2"].contains { page.text($0)?.contains("the other") == true } && page.tag("home.md")?.hasSuffix("| ") == true }
// If the first of the two still ran, the second has a window of its own.
if page.tag("+echo2") != nil { settle(); page.press("Del", in: "+echo2"); until("its window closes") { page.tag("+echo2") == nil } }
page.line("home.md", "echo hello from the mac"); page.enter(); until("the first line runs again") { page.text("+echo")?.contains("hello from the mac") == true }; settle()

let source = "local word = \"é 😀\" -- a comment\n\nlocal function two(): integer\n  return 2\nend\n"
page.line("home.md", "New trial.tl"); page.enter()
until("a new file opens", page.names) { page.tag("trial.tl") != nil }
page.type(source, in: "trial.tl")
until("its text gets colors", page.text("trial.tl") ?? "") { page.kind("local", in: "trial.tl") == "keyword" && page.kind("-- a", in: "trial.tl") == "comment" }

// The program of the windows once read files from its disk five times a second, and the times in the texts were set again without a change.
/// Returns the part of a processor that the app with its machine uses in `seconds`.
func busy(_ seconds: Double) -> Double {
  func used() -> Double { var all = rusage(); getrusage(RUSAGE_SELF, &all); return [all.ru_utime, all.ru_stime].reduce(0) { $0 + Double($1.tv_sec) + Double($1.tv_usec) / 1e6 } }
  let before = used(), from = Date(); RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)); return (used() - before) / -from.timeIntervalSinceNow
}
var parts_ = [Double]()
repeat { parts_.append(busy(2)) } while parts_.last! >= 0.01 && parts_.count < 12
expect("at rest, the app uses less than a hundredth of a processor", parts_.last! < 0.01, parts_)
print("     it uses \(parts_.map { String(format: "%.2f %%", 100 * $0) }.joined(separator: ", "))")
page.type("x", in: "trial.tl", after: "😀"); expect("the colors move with a letter at once", page.kind("-- a", in: "trial.tl") == "comment" && page.kind(" -- a", in: "trial.tl") == nil)
settle(); expect("the text is as typed", page.text("trial.tl") == source.replacingOccurrences(of: "😀", with: "😀x"), page.text("trial.tl") ?? "")
page.click("function", in: "trial.tl", times: 2); until("two clicks select a word", page.selection("trial.tl") ?? "") { page.selection("trial.tl") == "function" }
picture("2-colors"); expect("a text stays in place when its width changes", page.scrolled("home.md") == 0, page.scrolled("home.md") ?? -1)
page.keys("alt+arrowup"); until("More selects more", page.selection("trial.tl") ?? "") { (page.selection("trial.tl") ?? "").count > 8 }
page.keys("cmd+f"); settle(); page.line("trial.tl", ""); page.escape(); settle()
page.press("Put", in: "trial.tl"); until("Put saves the file", page.tag("trial.tl") ?? "") { page.offers("Put", in: "trial.tl") == false }
page.keys("cmd+z"); until("Undo takes back a change") { page.text("trial.tl") != source.replacingOccurrences(of: "😀", with: "😀x") }

// The lists of `Go` and `Do`.
page.line(nil, "half a line"); page.keys("cmd+p"); until("Cmd+P lists the windows in the place of the tag", page.listed() as Any) { page.listed().map { $0.line == "Go " && $0.lines.contains { $0.hasPrefix("home.md\t") } } == true }; picture("go")
page.line(nil, "e"); until("letters choose among them", page.listed() as Any) { page.listed().map { $0.line == "Go e" && $0.lines.count > 1 && $0.chosen == 1 } == true }
page.arrow(#selector(NSResponder.moveDown(_:))); until("Down chooses the next one", page.listed() as Any) { page.listed()?.chosen == 2 }
page.clear(nil); page.line(nil, "Go home.md"); until("the typed word has the list too", page.listed() as Any) { page.listed()?.lines.first?.hasPrefix("home.md") == true }
page.enter(); until("Enter goes to the window, and the list ends", (page.listed() as Any, page.at)) { page.listed() == nil && page.at == "home.md" }
page.clear(nil); page.line(nil, "half a line"); page.keys("cmd+shift+p"); until("Cmd+Shift+P lists the commands", page.listed() as Any) { page.listed().map { $0.line == "Do " && $0.lines.count > 5 } == true }
page.escape(); until("Escape ends it, and the line comes back", (page.listed() as Any, page.line_)) { page.listed() == nil && page.line_ == "half a line" }
page.keys("cmd+p"); until("the list comes again") { page.listed() != nil }; page.clear(nil); page.line(nil, "Go trial.tl"); until("the list has trial.tl") { page.listed()?.lines.first?.hasPrefix("trial.tl") == true }
page.take(0); until("a click takes a line", (page.listed() as Any, page.at)) { page.listed() == nil && page.at == "trial.tl" }; page.clear(nil)
page.line("+echo", ""); page.arrow(#selector(NSResponder.moveUp(_:))); until("Up brings back the line before", page.tag("+echo") ?? "") { page.tag("+echo")?.hasSuffix("| echo hello from the mac") == true }
page.arrow(#selector(NSResponder.moveDown(_:))); until("and Down the empty line", page.tag("+echo") ?? "") { page.tag("+echo")?.hasSuffix("| ") == true }

page.line("trial.tl", "seq 1 3000"); page.enter()
until("a long output arrives") { page.text("+seq")?.hasSuffix("3000\n") == true }
settle(0.5); expect("its window follows the end", (page.scrolled("+seq") ?? 0) > 1000, page.scrolled("+seq") ?? -1)
page.line("+seq", ""); page.press("Look 1500", in: "+seq"); until("Look selects the match", page.selection("+seq") ?? "") { page.selection("+seq") == "1500" }
picture("3-look")

// The tests below look at many windows of a column at once.
page.press("Show 9 Windows", in: nil); page.press("Newcol", in: nil); page.press("Newcol", in: nil); settle()
expect("there are more columns than fit", page.names.count > page.numbersInView.count, page.names)
page.keys("cmd+1"); settle(); expect("Cmd+1 goes to the first column", page.numbersInView.first == 1, page.numbersInView)
expect("one frame is around the numbers in view, and a number says what is in its column", page.says_numbers.frames == 1 && page.says_numbers.words.contains { $0.hasSuffix(": empty") } && page.says_numbers.words.contains { $0.contains("trial.tl") }, page.says_numbers)
page.move("home.md", x: 0.9, y: 0.5); settle(); expect("a window moves to another column", page.names[0].contains("home.md") == false, page.names)
page.keys("cmd+."); settle(); picture("4-columns"); expect("the tag of each column is above its windows", page.topped)

// The map. It shows the windows of all columns, also of those out of view.
func map() { page.press("Map", in: nil); until("the map opens") { page.mapped }; settle(0.1) }
func number(_ name: String) -> Int? { page.names.firstIndex { $0.split(separator: " ").contains(Substring(name)) } }
page.go(3); page.go(4); settle(); let views = page.numbersInView
// The columns move to their places, and a short scroll moves them only for a moment.
page.motion = true; let still_ = page.lefts, views_ = page.numbersInView
page.swipes(40, over: page.active_!); expect("the columns follow a short scroll with resistance", page.away != 0 && abs(page.away) < 15 && page.lefts != still_, page.away)
until("and go back", page.away) { page.away == 0 && page.lefts == still_ }; expect("to the same columns", page.numbersInView == views_, page.numbersInView)
page.go(1); until("the columns move to the first one", page.away) { page.away != 0 }; until("and arrive", page.away) { page.settled }; expect("with it at the left", page.numbersInView.first == 1 && page.lefts.values.min() == 1, page.lefts)
page.go(views_.last!); until("and back", page.numbersInView) { page.numbersInView == views_ && page.settled }; expect("to where they were", page.lefts == still_, [still_, page.lefts]); page.motion = false
map(); picture("map")
page.leave(); until("Escape closes the map") { !page.maps }; settle(); expect("and the page is as before", page.numbersInView == views && page.names.count == 4, [views, page.numbersInView])
let far = number("home.md")!, order = page.names, last = order[far]
expect("a window is out of view", !page.numbersInView.contains(far + 1), page.numbersInView)
map(); page.pick("home.md"); until("a click in the map opens a window") { !page.maps && page.active_ == "home.md" }; settle(); expect("and brings it into view", page.numbersInView.contains(far + 1) && page.names == order, [page.numbersInView, page.names])
map(); page.pick("trial.tl", to: "home.md"); settle(); expect("a drag in the map moves a window below another one", page.mapped && page.names[far] == last.replacingOccurrences(of: "home.md", with: "home.md trial.tl"), page.names)
let left = page.names
page.pick("trial.tl", to: "+seq") { page.escapes() }; settle(); expect("Escape ends a drag, and the map stays", page.mapped && page.names == left, page.names)
page.pick("1", to: "2"); settle(); expect("a drag of the bar moves a column", page.names == [left[1], left[0]] + left[2...], page.names)
// What was dragged waits for the program.
let drops = (0..<8).map { _ in defer { settle() }; return page.drops("1", to: "2") }.sorted()
print(String(format: "     from a drop in the map to the new layout: %.1f ms, at most %.1f ms", drops[4], drops[7])); expect("each drop has moved a column", drops[0] > 0, drops)
picture("moved")
page.press("Map", in: nil); until("Map closes the map") { !page.maps }; settle()
let stands = page.names
page.stop(); page.start(); until("the program has the layout of the map", page.names) { page.ready && page.names == stands }
page.keys("cmd+."); settle()

page.press("sleep 90", in: "home.md"); settle(0.5)
let names = page.names, start = Date(), first = page.starts
page.press("Restart", in: nil); until("Restart ends the machine and starts another one", page.names) { page.starts == first + 1 && page.ready && !page.names.isEmpty }
expect("and it does not wait", -start.timeIntervalSinceNow < 4, -start.timeIntervalSinceNow)

page.stop(); page.start()
until("after a new start the windows are there again", [names, page.names]) { page.ready && page.names == names }
picture("5-again")

// The links of a rendered text.
open("own.md"); page.insert("# Own\n\n## Links\n\nThe keys come from [shortcuts](shortcuts.tl), and each window has tags.\n", in: "own.md"); settle(); page.press("Put", in: "own.md"); page.press("View", in: "own.md")
until("a text of its own is rendered", page.tag("own.md") ?? "") { page.tag("own.md")?.contains("Source") == true && page.shown("own.md")?.contains("Links") == true }; settle()
expect("a rendered text shows no Markdown", page.shown("own.md")?.contains("](shortcuts.tl)") == false && page.shown("own.md")?.contains("## ") == false)
expect("a link has the color of links", page.draws("shortcuts", in: "own.md", as: "link") && !page.draws("from", in: "own.md", as: "link"))
page.click("shortcuts", in: "own.md"); until("a click on a link follows it", page.names) { page.tag("shortcuts.tl") != nil }
picture("6-links")
page.select("tags", in: "own.md"); map(); expect("the map takes the keyboard from a rendered text", !page.types(in: "own.md"))
page.leave(); until("after the map the keyboard goes back to the rendered text") { !page.maps && page.types(in: "own.md") }

expect("a part of the rendered text is selected", page.selection("own.md") == "tags", page.selection("own.md") ?? "")
page.press("Back", in: nil); until("Back to a place without a selection clears the selection", page.selection("own.md") ?? "") { page.selection("own.md") == nil }; settle(); page.press("Del", in: "own.md"); until("the window closes", page.names) { page.tag("own.md") == nil }; settle()

// The guide. It shows each step in the windows, and goes on when the person did it too.
/// Waits until the guide asks the person for the step `title`.
func asks(_ title: String) { until("the guide asks: \(title)", (page.shown("+Guide") ?? "no guide", page.names), within: 45) { page.shown("+Guide")?.contains(title + "\n") == true && page.shown("+Guide")?.contains("Now you") == true }; settle(0.5) }
func ends(_ part: String) {
  until("the end of \(part)", page.shown("+Guide") ?? "no guide") { page.shown("+Guide")?.contains("\(part): done") == true }; settle()
  page.click("Close", in: "+Guide"); until("and the page is as before", page.names) { page.names == calm }; settle()
}
let calm = page.names, plan = "tour/plan.md"
page.ask("home.md", "Guide"); asks("click a command"); picture("guide")
page.press("View", in: plan); asks("type a command")
if weekly {
  page.ask(plan, "date"); asks("close a window")
  page.press("Del", in: "tour/+date"); asks("let Tab write")
  page.line(plan, "da"); page.tab(); asks("undo")
  page.press("Undo", in: plan); asks("make a command")
  page.adds("date", in: plan); settle(); page.press("date", in: plan); ends("Windows")
  page.ask("home.md", "Guide 2"); asks("a shell")
  page.end("tour/+win", "cat plan.md"); page.enter(); asks("folders")
  page.end("practice/+win", "cd ~/tour"); page.enter(); asks("stop a command")
  page.press("Stop", in: "tour/+win"); asks("no shell needed")
  page.ask(plan, "grep -n snacks *"); asks("a button in a text")
  page.click("Say hello", in: plan); ends("Commands")
} else {
  // static/home/tests/tour_test.tl does all steps.
  page.press("Del", in: "+Guide"); until("Del ends the guide, and the page is as before", page.names) { page.names == calm }; settle()
}
// The programs go on after the app was closed.
/// Closes the page while a line of the shell runs, and starts it again. Returns whether the program of that line went on.
func sleeps(_ what: String, _ meanwhile: () -> Void = {}) -> Bool {
  page.ask("home.md", "win"); until("\(what): the shell shows its prompt", page.text("+win") ?? "") { page.text("+win") == "$ " }; settle()
  page.end("+win", "x=kept; sleep 2; ls /mnt/factotum; echo $x"); page.enter(); settle(0.2); let begun = Date(); page.close(); let saved = has("saved.machine") && has("saved.json"), took = -begun.timeIntervalSinceNow
  print(String(format: "     to save took %.2f s", took)); expect("\(what): the machine is saved", saved && page.starts > 0, saved)
  meanwhile(); let back = Date(); page.start(); until("\(what): the windows come back", page.names) { page.ready && page.text("+win")?.contains("sleep 2") == true }
  print(String(format: "     to go on took %.2f s", -back.timeIntervalSinceNow)); settle(3); expect("\(what): the saved machine is used once", !has("saved.machine") && !has("saved.json"))
  let goes_on = page.text("+win")?.contains("\nkept\n") == true; if !goes_on { print("     \(page.text("+win") ?? "no shell") \(page.says_)") }
  if goes_on { expect("\(what): and so does the service of the keys", page.text("+win")?.contains("needkey") == true, page.text("+win") ?? "") }
  page.press("Del", in: "+win"); until("\(what): the shell closes", page.names) { page.tag("+win") == nil }; settle(); return goes_on
}
expect("a program goes on after the app was closed", sleeps("closed"))
expect("without the key of the saved machine the programs start anew", !sleeps("no key") { safe.key = nil })

// The environments.
/// Types a line in the tag of the page, and waits for the environment `name`.
func opens(_ name: String, _ line: String) { page.line(nil, line); page.enter(); until("\(line) opens the environment \"\(name)\"", page.named) { page.named == name && page.ready && page.text("home.md") != nil }; settle() }
page.ask("home.md", "echo first > ~/only.txt"); page.ask("home.md", "win"); until("the shell shows its prompt", page.text("+win") ?? "") { page.text("+win") == "$ " }; settle()
page.end("+win", "x=kept; sleep 2; echo $x"); page.enter(); settle(0.2)
opens("work", "Switch Work"); expect("it has a disk and a title of its own", FileManager.default.fileExists(atPath: folders.folder("work").appendingPathComponent("machine.db").path) && desk.window.title == "work - cosmic" && folders.names == ["work"], folders.names)
expect("it has other windows", page.tag("+win") == nil, page.names)
page.ask("home.md", "cat ~/only.txt"); until("and other files", page.text("+cat") ?? "") { page.text("+cat")?.contains("only.txt") == true && page.text("+cat")?.contains("first") == false }
// The person gives a key and deletes it, and no program can do that or read it.
/// Whether a window shows `words`, with any space between them, such as that of a button.
func has_(_ words: String, in name: String) -> Bool { page.shown(name)?.split(whereSeparator: \.isWhitespace).joined(separator: " ").contains(words) == true }
page.line(nil, "Keys api.example.com"); page.enter(); until("Keys asks for a key", page.asked("+Keys") ?? "\(page.names)") { page.asked("+Keys")?.contains("Type the key for api.example.com") == true }
page.gives("short", in: "+Keys"); expect("a key that is too short is refused", page.asked("+Keys")?.hasPrefix("This is not a valid key") == true, page.asked("+Keys") ?? "")
page.gives("a-key-of-work", in: "+Keys"); until("and a right one is there", page.shown("+Keys") ?? "") { page.asked("+Keys") == nil && has_("api.example.com Delete", in: "+Keys") }
page.ask("home.md", "cat /mnt/factotum/ctl; echo over"); until("its name is in a file, without the key", page.text("+cat") ?? "") { let its = page.text("+cat") ?? ""; return its.contains("over") && its.contains("api.example.com") && !its.contains("a-key-of-work") }
expect("and the file with the keys is encrypted", { let file = try? Data(contentsOf: folders.folder("work").appendingPathComponent("keys.db")); return file != nil && !file!.starts(with: Data("SQLite".utf8)) && file!.range(of: Data("a-key-of-work".utf8)) == nil }() && work.keys.key?.count == 32 && work.keys.key != keys.key)
expect("the next start of the app begins with it", folders.last == "work", folders.last)
page.line(nil, "Switch work"); page.enter(); until("Switch says that it is open", page.says) { page.says == "This environment is open already" }
page.line(nil, "Switch"); page.enter(); until("Switch lists both", page.shown("+Switch") ?? "") { let its = page.shown("+Switch") ?? ""; return its.contains("/") && its.contains("work") && its.contains("open now") }
expect("a name that no folder can have changes nothing", { page.line(nil, "Switch " + String(repeating: "a", count: 300)); page.enter(); settle(1); return page.named == "work" && page.says.contains("cannot open") }(), page.says)
opens("", "Switch /"); until("the programs of the first one go on", page.text("+win") ?? "\(page.names)") { page.text("+win")?.contains("\nkept\n") == true }
page.ask("home.md", "cat /mnt/factotum/ctl; echo over"); until("which has other keys", page.text("+cat") ?? "") { page.text("+cat")?.contains("over") == true && page.text("+cat")?.contains("api.example.com") == false }
page.press("Del", in: "+cat"); until("and its window closes", page.names) { page.tag("+cat") == nil }
opens("work", "Switch work"); until("the keys of the other one are still there", page.shown("+Keys") ?? "\(page.names)") { has_("api.example.com Delete", in: "+Keys") }
page.click("Delete", in: "+Keys"); until("a button names the key to delete", page.asked("+Keys") ?? "") { page.asked("+Keys") == "Delete the key for api.example.com" }; picture("keys")
page.gives(in: "+Keys"); until("and deletes it", page.shown("+Keys") ?? "") { page.asked("+Keys") == nil && page.shown("+Keys")?.contains("There are no keys") == true }
page.press("Del", in: "+Keys"); until("Keys closes", page.names) { page.tag("+Keys") == nil }; opens("", "Switch /")
expect("and the app remembers it", folders.last == "" && desk.window.title == "cosmic", folders.last)
page.press("Del", in: "+win"); until("the shell closes", page.names) { page.tag("+win") == nil }; settle()

// The tailnet. Its control server refuses each connection here, so the node goes on to try.
/// Runs `line` in the shell, and returns what it prints.
func prints(_ line: String) -> String {
  page.ask("home.md", "cat /dev/null; \(line); echo over"); until("\(line.prefix(40)) ends", page.text("+cat") ?? "\(page.names)", within: 60) { page.text("+cat")?.contains("over\n") == true }
  let its = page.text("+cat") ?? ""; page.press("Del", in: "+cat"); until("and its window closes", page.names) { page.tag("+cat") == nil }; return its
}
/// The state of the node in `text`.
func node(_ text: String) -> String { text.firstMatch(of: /"state"\s*:\s*"(\w+)"/).map { String($0.1) } ?? text }
expect("the machine is not on a tailnet", node(prints("cat /net/tailnet/status")) == "Stopped")
page.line(nil, "Tailnet"); page.enter(); until("Tailnet offers to join", page.shown("+Tailnet") ?? "\(page.names)") { page.shown("+Tailnet")?.contains("is not on a tailnet") == true }; picture("tailnet")
page.press("Del", in: "+Tailnet"); until("and closes", page.names) { page.tag("+Tailnet") == nil }
let joins = prints("echo up name=desk server=http://127.0.0.1:9 serverkey=mkey:\(String(repeating: "9", count: 64)) > /net/tailnet/ctl; cat /net/tailnet/status")
expect("the node tries to join", node(joins) == "Starting" && joins.contains("the last try to join failed"), joins)
page.close(); page.start(); until("the windows come back", page.names) { page.ready && page.text("home.md") != nil }; settle()
let again = prints("cat /net/tailnet/status"); expect("the node starts again with its state after the app was closed", node(again) == "Starting" && again.contains("desk"), again)
if weekly {
  // The node waits 20 s for the join before it refuses such a name.
  let inside = prints("cosmic fetch http://nosuch/ 2>&1"), outside = prints("cosmic fetch http://no.such.invalid/ 2>&1")
  expect("the node takes a name of the tailnet, and leaves others to this computer", inside.contains("refused") && !outside.contains("refused") && outside.contains("no.such.invalid"), (inside, outside))
  // Only the node itself gives this answer, so the connection went by its files.
  let byFiles = prints("(bind /net.alt/tcp /net/tcp; cosmic fetch http://nosuch/ 2>&1)")
  expect("a person can make programs connect by the files of the node", byFiles.contains("has not joined its tailnet yet"), byFiles)
}
expect("and ends when the person leaves", node(prints("echo logout > /net/tailnet/ctl; cat /net/tailnet/status")) == "Stopped")
// A person can make programs connect by the files of the node, also while the machine is on no tailnet.
let boundNet = prints("(bind /net.alt/tcp /net/tcp; ls /net/tcp; cosmic fetch http://no.such.invalid/ 2>&1); echo then; ls /net/tcp")
expect("the files of the node lead to the network of this computer", boundNet.hasPrefix("clone\n") && !boundNet.contains("refused") && !boundNet.contains("tailnet") && boundNet.contains("no.such.invalid") && boundNet.contains("then\nover"), boundNet)

// The lock.
/// Runs the program that locks the disk, with a key and without a record.
func locks(_ copy: String) -> (status: Int, output: String, errors: String) {
  let one = try! Inside.lock(places, parts: root, copy: copy), end = DispatchSemaphore(value: 0); var said = (status: -1, output: "", errors: "")
  try! one.start(output: { said.output += String(decoding: $0, as: UTF8.self) }, errors: { said.errors += String(decoding: $0, as: UTF8.self) }, ended: { said.status = $0; end.signal() })
  one.write(seal.key); one.close(); end.wait(); return said
}
/// The files of the open disk and their bytes. Its file alone is not enough, because the last changes can still be in the log beside it. Each page of it has a
/// checksum, so only cosmic reads it. This program runs in the folder of the repository.
func rows() -> Data {
  ["SELECT * FROM file ORDER BY id", "SELECT id, hex(bytes) FROM piece ORDER BY id"].reduce(Data()) { all, ask in
    let one = Process(), output = Pipe(); one.executableURL = URL(fileURLWithPath: "bin/cosmic"); one.arguments = ["sql", ask, disk.path + "/machine.db"]; one.standardOutput = output
    try! one.run(); let more = output.fileHandleForReading.readDataToEndOfFile(); one.waitUntilExit(); return all + more
  }
}
page.stop(); let rows_ = rows(), files = page.names
let locked = locks("locking-a"); expect("a lock whose app ended fails after the copy", locked.status != 0 && locked.output == "ready\n" && locked.errors.contains("the app ended before"), locked); let now = rows(), rest = ["locked.json", "locked.db", "locking-a"].filter(has)
let differs = Set(now.split(separator: 10)).symmetricDifference(rows_.split(separator: 10)).prefix(4).map { String(decoding: $0.prefix(160), as: UTF8.self) }
expect("and it leaves the disk as it was", rows_.count > 1000 && now == rows_ && rest.isEmpty, [rows_.count, now.count, rest, differs] as [Any])
try! Data("rest".utf8).write(to: disk.appendingPathComponent("locking-x")); page.start(); until("a start deletes the rest of a copy", page.names) { page.ready && page.names == files && !has("locking-x") }

func has(_ file: String) -> Bool { FileManager.default.fileExists(atPath: disk.appendingPathComponent(file).path) }
let begun = page.starts; seal.refuses = true; page.press("Lock", in: nil); settle(0.5); expect("without the person nothing is locked", page.ready && !has("locked.json") && page.starts == begun, page.starts)
seal.refuses = false; page.press("Lock new", in: nil); until("Lock new makes no passkey and locks nothing", page.says) { page.says.contains("uses no passkey") && !has("locked.json") }
let open_ = page.names; page.press("Lock", in: nil)
until("Lock encrypts the disk, and the windows come back", page.names) { page.starts == begun + 2 && page.ready && page.names == open_ }
expect("the open disk is gone", has("locked.db") && has("locked.json") && !has("machine.db"))
expect("nobody can read the locked disk", (try? Data(contentsOf: disk.appendingPathComponent("locked.db")))?.range(of: Data("local function two".utf8)) == nil)
let asked = seal.asked; page.press("Restart", in: nil); until("Restart does not ask again") { page.starts == begun + 3 && page.ready && seal.asked == asked }
page.press("echo hello > /mnt/acme/screens/main/status", in: nil); until("the page has a status", page.says) { page.says == "hello" }
page.press("Lock", in: nil); until("Lock ends the machine", page.names) { page.names.isEmpty }; picture("locked"); expect("and its status is empty", page.says == "", page.says)
let mark = disk.appendingPathComponent("locked.json").path
try! FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: mark); page.start(); settle(0.5)
expect("without the record of its key the disk stays closed", !page.ready && page.says_.contains("cannot read locked.json") && !has("machine.db"), page.says_)
try! FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: mark); seal.refuses = false; page.start(); until("and opens when it can be read", page.names) { page.ready && page.names == open_ }
page.press("Lock", in: nil); until("Lock ends the machine again", page.names) { page.names.isEmpty }
seal.refuses = true; page.start(); settle(0.5); expect("the machine stays locked without the person", !page.ready)
seal.refuses = false; page.start(); until("the person opens it", page.names) { page.ready && page.names == open_ }
let once = seal.asked; expect("a program goes on after a locked machine was closed", sleeps("locked") { page.forgets() }); expect("the person confirmed once for the disk and the programs", seal.asked == once + 1 && safe.key == nil, seal.asked - once)

// The program changes the windows while the button of the mouse is down.
func column(_ name: String) -> Int? { page.names.firstIndex { $0.split(separator: " ").contains(Substring(name)) } }
/// Brings a window into view.
func view(_ name: String) { page.views(name); settle() }
func open(_ name: String) { page.press("New \(name)", in: nil); until("\(name) opens", page.names) { page.tag(name) != nil }; settle() }
open("link.md"); page.type("[words](words)", in: "link.md"); settle(); page.press("View", in: "link.md"); until("the text is rendered") { page.tag("link.md")?.contains("Source") == true }
settle(); page.click("words", in: "link.md", beside: true); settle(0.5); expect("a click beside a link does not follow it", page.tag("words") == nil, page.names)
// Rendered texts: every kind of element, forms, folds, selections.
let rendered = """
# A *title* with `code`

Words, **bold words** and a [link](words) with [a button](!New%20pressed.md). A time: 2026-12-01T10:00:00Z.

- one
- two
  1. inner

| Name | Size |
|---|--:|
| a long name in a cell | 12 |
| b | 3 |

> A quote with several words

```lua
local word = "text" -- a comment
return word
```

```form
Name: Will
On: [ ]
Pick: (x) one ( ) two
```

```meter
Upload 40%
```

```chart
Monday 12
Tuesday 7
```

```steps
▸ two commands
  ✓ ran one command with so many words that they do not all fit in a line of this window, however wide it is
  ✓ ran another command
```

---

The end.

"""
open("rich.md"); page.insert(rendered, in: "rich.md"); settle(); page.press("View", in: "rich.md")
until("a text with all kinds of elements is rendered", page.shown("rich.md") ?? "") { page.shown("rich.md")?.contains("two commands") == true && page.fields("rich.md").count == 4 }
view("rich.md"); page.box("rich.md"); picture("7-rendered")
let ground = { (words: String) in [1.0, 14].map { page.behind(words, in: "rich.md", off: $0) } }
expect("code in a line has a background", ground("code")[0] != ground("code")[1], ground("code")); expect("and the lines of a code block have none of their own", ground("local")[0] == ground("local")[1] && !ground("local")[0].isEmpty, ground("local"))
expect("code in a heading has the font of code, in bold", page.font("code", in: "rich.md") == "IBMPlexMono-SmBld", page.font("code", in: "rich.md") ?? "")
let under = page.line(under: "link", in: "rich.md"); expect("the line under a link is thin and stands below the letters", under.count == 2 && under[0] >= 2 && under[0] <= 4 && under[1] == 1, under)
let picks_ = page.picks("title", "return", in: "rich.md"); picture("selection"); expect("a selection has areas, and its copy has all words", picks_.areas.count > 8 && picks_.copy.hasPrefix("title with code\n"), picks_)
let cells = page.picks("Name", "b\n3", in: "rich.md"), rows__ = cells.areas
expect("a selected table has one area for each row, without a gap between them", rows__.count == 3 && Set(rows__.map { Int($0.minX.rounded()) }).count == 1 && Set(rows__.map { Int($0.width.rounded()) }).count == 1 && zip(rows__, rows__.dropFirst()).allSatisfy { abs($1.minY - $0.maxY) < 2.5 }, rows__)
expect("and a copy of it has a line for each row, with tabs", cells.copy == "Name\tSize\na long name in a cell\t12\nb\t3", cells.copy)
expect("a part of one cell is only as wide as its words", page.picks("long", "name", in: "rich.md").areas.count == 1 && page.picks("long", "name", in: "rich.md").areas[0].width < rows__[0].width / 2, page.picks("long", "name", in: "rich.md").areas)
page.click("bold", in: "rich.md", times: 2); until("two clicks select a word of a rendered text", page.selection("rich.md") ?? "") { page.selection("rich.md") == "bold" }
expect("and its place is that in the source", page.held("rich.md").map { (rendered as NSString).substring(with: NSRange(location: $0[0], length: $0[1] - $0[0])) } == "bold", page.held("rich.md") ?? [])
page.keys("alt+arrowup"); until("More selects more of it", page.selection("rich.md") ?? "") { (page.selection("rich.md") ?? "").count > 4 }; picture("8-selected")
page.line("rich.md", ""); page.press("Look inner", in: "rich.md"); until("Look finds words in it", page.selection("rich.md") ?? "") { page.selection("rich.md") == "inner" }
page.click("two comm", in: "rich.md"); until("a click opens a fold") { page.shown("rich.md")?.contains("ran another command") == true }
page.fill("Name", in: "rich.md", "Ada"); until("a field changes the text", page.text("rich.md") ?? "") { page.text("rich.md")?.contains("Name: Ada") == true }
page.fill("On", in: "rich.md", nil); until("a box changes the text") { page.text("rich.md")?.contains("On: [x]") == true }
page.fill("Pick", in: "rich.md", nil, n: 1); until("a choice changes the text") { page.text("rich.md")?.contains("Pick: ( ) one (x) two") == true }
settle(); expect("the fields show the text", page.fields("rich.md") == ["Name Ada", "On true", "Pick false", "Pick true"], page.fields("rich.md")); expect("and the fold is still open", page.shown("rich.md")?.contains("ran another command") == true)
page.click("a button", in: "rich.md"); until("a button runs its command", page.names) { page.tag("pressed.md") != nil }
let short_ = page.shown("rich.md")?.firstMatch(of: /A time: ([^.]*)\./).map { String($0.1) } ?? "no time", full_ = { page.fullTime?.words.contains("2026") == true && page.fullTime?.inside == true }, timed_ = page.shown("rich.md")
page.hovers(short_, in: "rich.md"); expect("a time shows its full form under the mouse", full_(), (short_, page.fullTime as Any)); picture("time")
page.hovers("bold", in: "rich.md"); expect("and not beside it", page.fullTime == nil, page.fullTime as Any)
page.click(short_, in: "rich.md"); page.hovers("bold", in: "rich.md"); expect("after a click it stays", full_(), page.fullTime as Any); expect("and the text is the same", page.shown("rich.md") == timed_, page.shown("rich.md") ?? "")
page.click(short_, in: "rich.md"); page.hovers(short_, in: "rich.md"); expect("the next click closes it", page.fullTime == nil, page.fullTime as Any)
page.click(short_, in: "rich.md"); page.scroll("rich.md", to: (page.scrolled("rich.md") ?? 0) > 20 ? 0 : 60); settle(0.1); expect("and a scroll closes it", page.fullTime == nil, page.fullTime as Any)
page.scroll("rich.md", to: 10_000); picture("9-end")
page.click("bold", in: "rich.md", times: 2); until("a word is selected again") { page.selection("rich.md") == "bold" }; let part = page.held("rich.md")
page.press("Source", in: "rich.md"); until("Source shows the source") { page.shown("rich.md")?.hasPrefix("# A *title*") == true }; settle()
// The steps of an agent, and the state of a program that is longer than its room.
open("steps.md"); page.insert("Steps:\n\n```todo\n[x] Read the file\n[~] Find where requests and startup are recorded, which takes more words than a line of this narrow window has room for\n[!] Ask\n[ ] Report\n```\n\n```form\nName: Ada\nOn: [x]\n```\n\nThe end.\n", in: "steps.md"); settle(); page.press("View", in: "steps.md")
until("a list of steps has the signs of the page", page.steps("steps.md")) { page.steps("steps.md").signs == "\u{2713}\u{25b8}?\u{25cb}" }; settle(); expect("and little space between them", (0.5...4).contains(page.steps("steps.md").space), page.steps("steps.md"))
page.ask("steps.md", "printf now; sleep 0.1; echo works 40% Find where the requests and the startup are recorded, and more words than a tag has room for > /mnt/acme/$winid/status; sleep 60")
until("a long state gives way to the words of the tag, and is shortened", page.state("+printf") ?? "no window") { page.state("+printf").map { $0.rows == 1 && $0.short && $0.inside } == true }; picture("steps")
until("its handle shows that it works, and the tag for how long", page.sign("+printf") as Any) { page.sign("+printf").map { $0.state == "works" && $0.words.contains(/[0-9]s/) } == true }
page.press("Del", in: "+printf")
// The scrollbar of a window whose program writes, as an agent does. It moves once for each change, and never back.
open("apps/Flow/main.tl"); page.insert("""
local Clock = require("cosmic.clock")
local Win = require("lib.win")
local State = require("lib.state")
local function add(text: string) assert(Win.write(Win.own .. "/cons", text)) end
assert(Win.write(Win.own .. "/consctl", "fieldon"))
Win.does(Win.own, "stops\\nview\\nline")
for n = 1, 40 do add("Paragraph " .. tostring(n) .. ".\\n\\n") end
State.works()
for _ = 1, 3 do
  for _ = 1, 30 do add("more words "); assert(Clock.sleep(Clock.ms(40))) end
  add("\\n\\n- a `thing`\\n\\n")
end
assert(Clock.sleep(Clock.seconds(3)))
State.idle()
assert(Clock.sleep(Clock.seconds(2)))
add("The end.\\n")
assert(Clock.sleep(Clock.seconds(100)))

""", in: "apps/Flow/main.tl"); settle(); page.press("Put", in: "apps/Flow/main.tl"); settle()
for style in [NSScroller.Style.overlay, .legacy] {
  page.press("Flow", in: nil); until("a program writes", page.names) { page.text("+Flow")?.contains("Paragraph 40.") == true }
  if let watch = page.watch("+Flow", style: style) {
    // A change of the style is a scroll, after which the scrollbar can stay in sight for a second.
    settle(1.2); watch.again(); until("up to its end", page.text("+Flow") ?? "") { watch.look(); return page.text("+Flow")?.contains("The end.") == true }; settle(0.2); watch.look()
    let all = watch.all, steps = Array(zip(all, all.dropFirst()))
    expect("the scrollbar stays at the end", all.count > 3 && all.allSatisfy { $0.place > 0.999 }, all.map(\.description))
    expect("and the text never gets lower", steps.allSatisfy { $0.high <= $1.high && $0.part >= $1.part }, all.map(\.description))
    expect(style == .overlay ? "a scrollbar that shows during a scroll alone stays hidden" : "a scrollbar that always shows stays in sight", all.dropFirst().allSatisfy { $0.seen == (style == .legacy) }, all.map(\.description))
  }
  page.press("Stop", in: "+Flow"); settle(); page.press("Del", in: "+Flow"); until("its window closes", page.names) { page.tag("+Flow") == nil }
}
page.press("Del", in: "apps/Flow/main.tl"); until("the window of its source closes", page.names) { page.tag("apps/Flow/main.tl") == nil }
page.ticks(3, in: "steps.md"); until("a click on a sign sets the step to done", page.text("steps.md") ?? "") { page.text("steps.md")?.contains("[x] Report") == true }; until("and shows that") { page.steps("steps.md").signs.hasSuffix("\u{2713}") }
page.ticks(0, in: "steps.md"); until("and another one sets it back", page.text("steps.md") ?? "") { page.text("steps.md")?.contains("[ ] Read the file") == true }
page.press("Source", in: "steps.md"); settle(); page.press("Put", in: "steps.md"); settle(); page.press("Del", in: "steps.md"); until("the window closes") { page.tag("steps.md") == nil }
expect("and keeps the selected part", part != nil && page.held("rich.md") == part, page.held("rich.md") ?? [])
page.press("View", in: "rich.md"); until("View keeps it too", page.held("rich.md") ?? []) { page.shown("rich.md")?.hasPrefix("A title") == true && page.held("rich.md") == part && page.selection("rich.md") == "bold" }
page.press("Source", in: "rich.md"); until("Source shows the source again") { page.shown("rich.md")?.hasPrefix("# A *title*") == true }; settle()

// Code at the end of a line.
open("code.md"); page.insert((1...40).map { "\(String(repeating: "x", count: $0)) with some more words before it and so near to the end of the line, the folder `/disk` and `cosmic test`.\n\n" }.joined()
  + (1...20).map { "\($0 % 2 == 0 ? "> " : "- ")\(String(repeating: "x", count: 2 * $0)) with some more words before it and so near to the end of the line, the folder `/disk` and `cosmic test`.\n\n" }.joined()
  + "| one | two |\n| --- | --- |\n" + (1...20).map { "| \(String(repeating: "word ", count: 12)) | \(String(repeating: "x", count: 2 * $0)) and some words before `/disk` and `cosmic test` |\n" }.joined() + "\n"
  + "- a list with `\(String(repeating: "one/folder in/another ", count: 12))end` in it\n", in: "code.md"); settle(); page.press("View", in: "code.md")
until("a text with code is rendered") { page.shown("code.md")?.contains("a list with") == true && page.codes("code.md").count == 161 }; view("code.md"); picture("code")
let brief = page.codes("code.md").dropLast(), long_ = page.codes("code.md").last!
expect("short code goes to the next line as a whole", brief.allSatisfy { $0.boxes.count == 1 } && Set(brief.map { $0.boxes[0].minX.rounded() }).count > 10, brief.filter { $0.boxes.count != 1 })
expect("each box is as wide as its letters", Set(brief.map { "\($0.words) \($0.boxes[0].width.rounded())" }).count == 2, Set(brief.map { "\($0.words) \($0.boxes[0].width.rounded())" }))
expect("long code breaks at a space or after a slash, and fills its lines", long_.boxes.count > 1 && long_.boxes.count < 8 && long_.boxes.dropLast().allSatisfy { $0.width > long_.boxes.map(\.width).max()! * 0.7 }, long_)

// Only the parts that changed are drawn again.
let changed_ = Page.changes(weekly ? 1...4 : 1...2, steps: weekly ? 250 : 60); expect("after random changes, a rendered text looks as if it was drawn anew", changed_ == nil, changed_ ?? "")
// The program finds the widest cell, and the tab stops fit it.
page.line(nil, #"printf 'NAME\tLENGTH\nGo\tshort\nProgramming Language\tlong\n'"#); page.enter(); until("the columns of an output line up", (page.place("short", in: "+printf"), page.place("long", in: "+printf"))) {
  guard let short = page.place("short", in: "+printf"), let long = page.place("long", in: "+printf"), let first = page.place("Programming Language", in: "+printf") else { return false }
  return abs(short.minX - long.minX) < 0.5 && abs(long.minX - first.minX - first.width / 20 * 24) < 1
}
page.press("Del", in: "+printf"); until("+printf closes", page.names) { page.tag("+printf") == nil }

// Folds in folds.
func fold(_ name: String, _ text: String) -> String { "<details>\n<summary>\(name)</summary>\n\n\(text)\n\n</details>\n" }
open("folds.md"); page.insert("# Folds\n\n" + fold("one", "some [link](address)") + "\n" + fold("two", "outer words\n\n" + fold("three", "hidden words") + "\n" + fold("four", "other words")) + "\n" + fold("five", "last words") + "\nThe end.\n", in: "folds.md"); settle(); page.press("View", in: "folds.md")
until("folds are closed at first", page.shown("folds.md") ?? "") { page.shown("folds.md")?.contains("two") == true && page.shown("folds.md")?.contains("outer") == false }
page.show("address", in: "folds.md"); expect("the address of a link, which is not visible, opens no fold", page.opened("folds.md") == [], page.opened("folds.md"))
page.press("Look hidden", in: "folds.md"); until("a search opens the folds around its match", page.shown("folds.md") ?? "") { page.selection("folds.md") == "hidden" }
expect("and no others", page.opened("folds.md") == [1, 2], page.opened("folds.md"))

// The next windows need the room of these.
for name in ["code.md", "folds.md", "pressed.md", "link.md"] where page.tag(name) != nil {
  page.press("Source", in: name); settle(); page.press("Put", in: name); settle(); page.press("Del", in: name); until("\(name) closes", page.names) { page.tag(name) == nil }
}
page.press("Del", in: "+seq"); until("+seq closes", page.names) { page.tag("+seq") == nil }; settle()
// They open in the column of the active window, and `trial.tl` is in another one.
view("shortcuts.tl"); for name in ["a.txt", "b.txt", "c.txt", "d.txt"] { open(name) }
view("trial.tl")
page.drag("a.txt", onto: "trial.tl"); settle(); expect("a drag of the box moves a window", column("a.txt") == column("trial.tl"), page.names)
let before = page.names
page.drag("a.txt", onto: "b.txt") { page.press("Del", in: "c.txt") }; settle()
expect("a drag goes on when the program changes the windows", page.tag("c.txt") == nil && column("a.txt") != column("trial.tl"), [before, page.names])
page.drag("a.txt", onto: "b.txt") { page.press("Del", in: "a.txt") }; settle(); expect("the program can delete the window that is dragged", page.tag("a.txt") == nil, page.names)
open("e.txt"); view("b.txt"); let low = page.height("b.txt")!
page.box("b.txt") { page.press("Del", in: "e.txt"); until("a layout comes while the button is on a box") { page.tag("e.txt") == nil } }; settle()
expect("a click on a box makes its window high, also then", page.height("b.txt")! > low + 100 && page.height("b.txt")! > 2 * page.height("d.txt")!, [low, page.height("b.txt")!, page.height("d.txt")!, page.names, page.numbersInView])
view("b.txt"); page.box("b.txt"); settle(); expect("a second click gives it its share", page.height("d.txt")! > 60 && page.height("b.txt")! > 60, [page.height("b.txt")!, page.height("d.txt")!, page.names] as [Any])
page.box("b.txt"); settle(); expect("and a third one leaves only its tag", page.height("b.txt")! < 36, page.height("b.txt")!)
page.box("b.txt"); settle(); page.press("Share", in: "b.txt"); settle()
view("b.txt"); let high = page.height("d.txt")!
page.divide(above: "d.txt", by: -30); settle(); expect("a drag of a line divides two windows", abs(page.height("d.txt")! - high - 30) < 2, [high, page.height("d.txt")!, page.names] as [Any])
let there = page.names
page.divide(above: "d.txt", by: -30) { page.press("Del", in: "d.txt"); until("the window below the line goes") { page.tag("d.txt") == nil } }; settle()
expect("and the layout is that of the program", page.names == there.map { $0.split(separator: " ").filter { $0 != "d.txt" }.joined(separator: " ") }, [there, page.names])

page.type("one", in: "b.txt"); until("a change offers Put") { page.tag("b.txt")?.contains("Del Undo Redo Put") == true }; settle()
page.hold("Undo", in: "b.txt") { page.press("Put", in: "b.txt") }; until("a press runs its command when the tag changes around it", page.text("b.txt") ?? "") { page.text("b.txt") != "one" }
settle(); page.hold("Del", in: "b.txt") { page.retag("b.txt") { $0.replacingOccurrences(of: " Del", with: "") } }; settle(); expect("a press on a command that goes away does nothing", page.tag("b.txt") != nil, page.names)

page.line("trial.tl", " words"); settle(); let typed = page.tag("trial.tl")!
page.keys("cmd+z"); settle(); expect("Undo in a tag takes back what the person typed", page.tag("trial.tl") != typed, typed)
page.line("trial.tl", " words"); settle(); page.retag("trial.tl") { "x" + $0.dropFirst(3) }; let changed = page.tag("trial.tl")!
page.keys("cmd+z"); expect("and nothing after the program changed the tag", page.tag("trial.tl") == changed, page.tag("trial.tl")!)

// The shell in a window, whose text takes the lines.
page.ask("home.md", "win"); let typed_ = { page.text("+win") ?? "\(page.names)" }
until("the shell shows its prompt", typed_()) { typed_() == "$ " }; settle(); expect("and has the cursor at its end", page.types(in: "+win") && page.rest("+win") == "", page.rest("+win") ?? "")
page.end("+win", "echo one"); page.enter(); until("Enter runs the line", typed_()) { typed_() == "$ echo one\none\n$ " }; settle(); expect("and the cursor stays at the end", page.rest("+win") == "", page.rest("+win") ?? "")
page.end("+win", "sleep 1; echo late"); page.enter(); page.end("+win", "echo "); until("output comes before what the person types meanwhile", typed_()) { typed_().hasSuffix("late\nlate\n$ echo ") }
settle(); expect("and the cursor stays behind it", page.rest("+win") == "", page.rest("+win") ?? ""); page.put(cursor: 4, in: "+win"); page.enter(); until("Enter in a line above runs it again", typed_()) { typed_().hasSuffix("$ echo one\none\n$ echo ") }
settle(); page.end("+win", "prac"); page.tab(); until("Tab completes the name of a folder", typed_()) { typed_().hasSuffix("$ echo practice/") }; settle(); expect("and puts the cursor behind it", page.rest("+win") == "", page.rest("+win") ?? "")
page.enter(); until("the completed line runs", typed_()) { typed_().hasSuffix("$ echo practice/\npractice/\n$ ") }; settle()
page.end("+win", "sleep 1; echo more"); page.enter(); until("Enter ends the line", typed_()) { typed_().hasSuffix("echo more\n") }; page.end("+win", "ni", composes: true); settle(2.5); expect("output does not end the word of an input method", typed_().hasSuffix("more\nni") || typed_().hasSuffix("more\n$ ni"), typed_())
page.end("+win", "\u{4f60}"); until("and comes after it", typed_()) { typed_().hasSuffix("more\nmore\n$ \u{4f60}") }; picture("shell")
page.end("+win", ""); page.pastes("; echo two\r\necho three\r\n", in: "+win"); until("pasted lines run", typed_()) { typed_().contains("\ntwo\n") && typed_().hasSuffix("three\n$ ") }
page.press("Del", in: "+win"); until("the shell closes", page.names) { page.tag("+win") == nil }; settle()
// The field for messages to a program, such as an agent.
page.ask("home.md", "cd /mnt/acme/$winid; echo fieldon > consctl; echo view > ctl; while text=$(cat cons); do echo \"heard $text\"; done"); until("a program that takes messages has a field", page.names) { page.message("+cd") == "" }; settle()
page.say("one\ntwo", in: "+cd"); settle(); expect("a message can have several lines", page.message("+cd") == "one\ntwo", page.message("+cd") ?? "none"); picture("message")
page.enter(); until("Enter sends the message", page.text("+cd") ?? "") { page.text("+cd")?.contains("heard one\ntwo") == true }; expect("and empties the field", page.message("+cd") == "" && page.answering == "", page.message("+cd") ?? "none"); page.say("three", in: "+cd"); settle(); page.keys("cmd+enter"); until("Cmd+Enter sends it too", page.text("+cd") ?? "") { page.text("+cd")?.contains("heard three") == true }
page.press("Del", in: "+cd"); until("its window closes", page.names) { page.tag("+cd") == nil }; settle()
open("pasted.txt"); page.pastes("plain é\r\n", in: "pasted.txt"); expect("a paste goes into the text", page.text("pasted.txt") == "plain é\n", page.text("pasted.txt") ?? ""); settle()
page.pastes("rich", rich: true, in: "pasted.txt"); expect("a paste of rich text gives its words", page.text("pasted.txt") == "plain é\nrich", page.text("pasted.txt") ?? ""); settle(); page.press("Del", in: "pasted.txt"); settle()
page.line("home.md", " th"); page.tab(); until("Tab in a tag completes a name", page.tag("home.md") ?? "") { page.tag("home.md")?.contains("theme") == true }; settle(); page.escape(); until("and Escape brings the typed word back", page.tag("home.md") ?? "") { page.tag("home.md")?.hasSuffix(" th") == true }
open("noted.txt"); page.insert("two cups", in: "noted.txt"); settle(); page.select("cups", in: "noted.txt"); page.press("Comment", in: "noted.txt")
/// Writes `words` in the window that `Comment` opened, and closes that window.
func notes(_ words: String) {
  let its = { page.names.flatMap { $0.split(separator: " ") }.map(String.init).first { $0.hasSuffix("+Comment") } }
  until("a comment has a window with a field", page.names) { its().map { page.message($0) == "" } == true }; guard let name = its() else { return }
  page.say(words, in: name); page.enter(); until("the window shows the comment", page.text(name) ?? "") { page.text(name)?.contains(words) == true }; page.press("Del", in: name); until("and it closes", page.names) { its() == nil }
}
notes("enough?"); until("the words of a comment are marked", page.marked("noted.txt")) { page.marked("noted.txt") == ["cups"] }; page.put(cursor: 0, in: "noted.txt"); settle()
page.keys("cmd+k"); let kept_ = page.types(in: "noted.txt"); page.keys("cmd+k"); expect("Cmd+K goes to the tag and back", !kept_ && page.types(in: "noted.txt")); page.press("Del", in: "noted.txt"); settle()

// The sections of a text, and the comments on it. static/home/tests/sections_test.tl and comments_test.tl have the rules.
open("plan.md"); page.insert("# Plan\n\nBegin.\n\n## One\n\nfirst words\n\n### Deep\n\ndeep words\n\n## Two\n\nsecond\n\n## Three\n\nlast words\n", in: "plan.md"); settle(); page.press("Put", in: "plan.md"); page.box("plan.md")
until("each heading of the source has a sign", page.signs("plan.md")) { page.signs("plan.md") == ["▾", "▾", "▾", "▾", "▾"] }; expect("the signs show only below the mouse", page.signs("plan.md", over: false) == [], page.signs("plan.md", over: false))
page.folds(1, in: "plan.md"); let short__ = ["# Plan", "", "Begin.", "", "## One", "## Two", "", "second", "", "## Three", "", "last words"]
until("a closed section takes no space in the source", page.lines("plan.md")) { page.lines("plan.md") == short__ }; expect("and its sign stays", page.signs("plan.md", over: false) == ["▸ …"], page.signs("plan.md", over: false)); picture("sections-source")
page.put(cursor: 23, in: "plan.md"); page.arrow(#selector(NSResponder.moveRight(_:))); expect("the cursor goes over it", page.rest("plan.md")?.hasPrefix("## Two") == true, page.rest("plan.md") ?? ""); page.arrow(#selector(NSResponder.moveLeft(_:))); expect("and back", page.rest("plan.md")?.hasPrefix("\n\nfirst") == true, page.rest("plan.md") ?? "")
page.type(" it", in: "plan.md", after: "second"); settle(); expect("a letter below it leaves it closed", page.lines("plan.md").contains("second it") && !page.lines("plan.md").contains("first words"), page.lines("plan.md"))
page.press("View", in: "plan.md"); until("it is closed in the rendered text too", page.shown("plan.md") ?? "") { page.shown("plan.md") == "Plan\nBegin.\nOne\nTwo\nsecond it\nThree\nlast words\n" }; expect("with signs", page.signs("plan.md") == ["▾", "▸ …", "▾", "▾"], page.signs("plan.md")); picture("sections")
page.ask("plan.md", "Look deep words"); until("a search opens the section of its match", page.shown("plan.md") ?? "") { page.shown("plan.md")?.contains("deep words") == true }; page.escape(); settle()
page.select("second", in: "plan.md"); page.press("Comment", in: "plan.md"); notes("enough?")
until("a comment is a line", page.remarks("plan.md")) { page.remarks("plan.md") == ["◂ you: enough?"] }; let beside__ = { page.beside("second it", in: "plan.md") }
func stands(_ what: String) { let its = beside__(); expect(what, its.count == 3 && its[0] >= 4 && its[0] < 40 && abs(its[1]) < 4 && its[2] >= 8, its) }
stands("beside its words"); picture("comment"); let talk__ = { page.names.flatMap { $0.split(separator: " ") }.map(String.init).first { $0.hasSuffix("+Comment") } ?? "none" }
page.ask("home.md", "Comments answer plan.md#\(page.comment("plan.md") ?? "") yes"); until("an answer changes the line", page.remarks("plan.md")) { page.remarks("plan.md").first?.hasSuffix("yes (2)") == true }
page.press("Source", in: "plan.md"); until("the line is in the source too", page.lines("plan.md")) { page.lines("plan.md").contains("second it") && !page.remarks("plan.md").isEmpty }; stands("beside its words there"); picture("comment-source")
page.remark(in: "plan.md"); until("a press opens the comment", page.names) { page.text(talk__())?.contains("enough?") == true }; picture("comment-window")
page.press("Close", in: talk__()); until("Close removes it", page.remarks("plan.md")) { page.remarks("plan.md") == [] }; if talk__() != "none" { page.press("Del", in: talk__()) }; page.press("Del", in: "plan.md"); settle()

// Where the lines of comments stand, for both apps.
final class Stand: RemarkSign { var at = [CGFloat](); var place: CGRect? { at.isEmpty ? nil : CGRect(x: at[0], y: at[1], width: 1, height: 1) }; func shows(_: Remark, left: CGFloat, middle: CGFloat, tall: CGFloat, wide: CGFloat?) { at = [left, middle, tall, wide ?? -1] }; func leaves() { at = [] } }
func remarks(_ all: [Int], _ edge: CGFloat) -> [[CGFloat]] {
  let its = Remarks<Stand>({}), list = all.enumerated().map { "{\"id\":\"\($0)\",\"line\":\"you: a\",\"on\":{\"from\":\($1),\"to\":\($1 + 1)}}" }.joined(separator: ",")
  its.set(try! JSONDecoder().decode([Remark].self, from: Data("[\(list)]".utf8)))
  its.place(edge: edge, step: 18, tall: 32, seat: { $0.on.from < 0 ? nil : $0.on.from / 10 }, end: { CGPoint(x: 100, y: 20 * CGFloat($0)) }) { Stand() }; return its.visible.map(\.sign.at)
}
expect("a comment has the room to the edge", remarks([3], 400) == [[110, 0, 32, 280]], remarks([3], 400)); expect("two on a line share it", remarks([3, 5], 400) == [[110, 0, 32, 135], [255, 0, 32, 135]], remarks([3, 5], 400))
expect("without room, only the signs stand there", remarks([3, 5], 240) == [[110, 0, 32, -1], [128, 0, 32, -1]], remarks([3, 5], 240)); expect("and at the edge at least", remarks([3], 105) == [[87, 0, 32, -1]], remarks([3], 105))
expect("lines near each other share the height", remarks([3, 13], 400) == [[110, 0, 20, 280], [110, 20, 20, 280]], remarks([3, 13], 400)); expect("lost words have no line", remarks([-1], 400) == [], remarks([-1], 400))

// A stand-in for the pointer moves, and not the mouse of this computer.
let mouse_ = Still(); page.points(mouse_); let there_ = { page.pointed(mouse_) }

// Keys in place of the other buttons of a mouse, as in Plan 9. The stand-in is where the drag ends.
open("keys.txt"); page.insert("one two\nthree\nuname\n", in: "keys.txt"); settle()
let clip_ = { NSPasteboard.general.string(forType: .string) ?? "none" }
page.chord([.option], on: "one two", in: "keys.txt"); expect("Option cuts while the button is down", page.text("keys.txt") == "\nthree\nuname\n" && clip_() == "one two", "\(page.text("keys.txt") ?? "none"), \(clip_())")
page.chord([.command], on: "three", in: "keys.txt"); expect("and Cmd pastes over the selection", page.text("keys.txt") == "\none two\nuname\n" && page.selection("keys.txt") == "one two", "\(page.text("keys.txt") ?? "none"), \(page.selection("keys.txt") ?? "none")")
page.select("uname", in: "keys.txt"); page.click("one", in: "keys.txt")
page.chord([.option, .command], on: "one two", in: "keys.txt"); expect("both copy", page.text("keys.txt") == "\none two\nuname\n" && clip_() == "one two", "\(page.text("keys.txt") ?? "none"), \(clip_())")
page.click("uname", in: "keys.txt", flags: .option); until("a click with Option runs the word", page.names) { page.text("+uname")?.isEmpty == false }; settle()
page.press("Del", in: "+uname"); page.press("Del", in: "keys.txt"); settle()

// The pointer goes along with a click, as in Acme.
open("way.txt"); page.insert("one apple\ntwo\nthree apple\nfour\napple five\nkinds.tl\n", in: "way.txt"); settle(); page.box("way.txt"); settle()
page.click("apple", in: "way.txt", flags: .command); until("a click on a word takes the pointer to its next place", there_()) { there_() == "way.txt text apple\nfour\na" }; settle()
page.click(at: mouse_, in: "way.txt", flags: .command); until("so the same click goes on", there_()) { there_() == "way.txt text apple five\nk" }; settle()
page.click(at: mouse_, in: "way.txt", flags: .command); until("and comes around", there_()) { there_() == "way.txt text apple\ntwo\nth" }; settle()
page.click("kinds.tl", in: "way.txt", flags: .command); until("the pointer goes into a window that a click opens", there_()) { there_().hasPrefix("kinds.tl text") }; settle()
page.hold("Del", in: "kinds.tl"); until("and back after Del", there_()) { there_() == "way.txt text kinds.tl\n" }; settle()
var moves = mouse_.moves; page.click("kinds.tl", in: "way.txt", flags: .command); page.keys("escape"); until("a window opens after a key", page.names) { page.tag("kinds.tl") != nil }; settle(); expect("and the pointer stays", mouse_.moves == moves, there_())
page.press("Del", in: "kinds.tl"); until("a window closes without a click", page.names) { page.tag("kinds.tl") == nil }; settle(); expect("and the pointer stays then too", mouse_.moves == moves, there_())
page.click("nds.tl", in: "way.txt", flags: .command); mouse_.at.x += 50; until("a window opens after a move of the mouse", page.names) { page.tag("kinds.tl") != nil }; settle(); expect("and the pointer stays where the person put it", mouse_.moves == moves, there_())
page.drag("kinds.tl", onto: "way.txt"); settle(); expect("the pointer stays on the handle of a window that was dragged", there_() == "kinds.tl handle", there_())
mouse_.at = .zero; page.box("way.txt"); settle(); expect("and on one that was clicked", there_() == "way.txt handle", there_())
page.hold("Del", in: "way.txt"); until("after Del the pointer is on the Del of the next window", there_()) { there_().hasPrefix("kinds.tl tag Del") }; settle(); moves = mouse_.moves
page.click("local", in: "kinds.tl"); page.ask("home.md", "+echo done"); settle(1); expect("a click that only puts the cursor does not move it later", mouse_.moves == moves, there_())
page.hold("Del", in: "kinds.tl"); until("the last window goes", page.names) { page.tag("kinds.tl") == nil }; settle()

// With Cmd, a scroll up or down goes through the windows of a column.
for name in ["one.txt", "two.txt", "three.txt"] { open(name); page.insert(String(repeating: "\(name)\n", count: 200), in: name) }
let row_ = page.names.first { $0.contains("one.txt") }!.split(separator: " ").map(String.init)
for _ in row_ { _ = page.swipe(120, over: row_[0]); settle(0.2) }
let below_ = page.height(row_[1]) ?? 0, text_ = page.scrolled(row_[1])
expect("the page takes a scroll with Cmd", page.swipe(-120, over: row_[1])); until("it goes to the next window", page.active_ ?? "") { page.active_ == row_[1] }
until("which grows", [below_, page.height(row_[1]) as Any]) { (page.height(row_[1]) ?? 0) > below_ }; settle(); expect("and its text stays in place", page.scrolled(row_[1]) == text_, [text_, page.scrolled(row_[1])])
expect("one more", page.swipe(-120, over: row_[1])); until("goes on", page.active_ ?? "") { page.active_ == row_[2] }; settle(); expect("with the cursor", page.types(in: row_[2]))
expect("a short one does nothing", page.swipe(40, over: row_[1]) && page.active_ == row_[2], page.active_ ?? "")
_ = page.swipe(120, over: row_[1]); until("and back", page.active_ ?? "") { page.active_ == row_[1] }; settle()
for _ in 1...2 { _ = page.swipe(120, over: row_[0]); settle(0.4) }; expect("nothing is above the first one", page.active_ == row_[0], page.active_ ?? "")
expect("without Cmd, the text scrolls", !page.swipe(-120, over: row_[1], held: false) && page.active_ == row_[0], page.active_ ?? ""); picture("scrolled")

// A column shows as many windows as the person wants, and the letters of the others.
let place_ = column("one.txt")!, many_ = row_.count
page.press("Show 2 Windows", in: nil); until("a column shows two windows, and letters for the others", page.lettered(place_)) { page.lettered(place_).seen.count == 2 && page.lettered(place_).above.count + page.lettered(place_).below.count == many_ - 2 }
expect("the active window stays in view", page.lettered(place_).seen.contains(row_[0]), page.lettered(place_)); picture("letters")
let last_ = page.lettered(place_).below.last ?? ""; page.press(letter: last_, of: place_); until("a press on a letter shows its window", page.lettered(place_)) { page.lettered(place_).seen.last == row_.last && page.active_ == row_.last && page.lettered(place_).below.isEmpty }
expect("the tag of the column is above the letters", page.topped); expect("and the windows fill the rest", page.filled(place_), page.lettered(place_))
page.press("Collapse", in: row_.last!); until("Collapse leaves the tag", page.height(row_.last!) ?? 0) { page.height(row_.last!)! < 36 }; settle(); picture("collapsed")
page.press("Maximize", in: row_.last!); until("Maximize gives a window all the space", page.height(row_.last!) ?? 0) { page.height(row_.last!)! > 300 }
page.press("Show 9 Windows", in: nil); page.press("Collapse", in: row_[0]); until("the first one is a tag too", page.height(row_[0]) ?? 0) { page.height(row_[0])! < 36 }; settle()
let under_ = page.tops[row_[1]] ?? -1; page.line(row_[0], words); settle(); expect("a long line in it lies over the next window", page.rows(row_[0]).whole && page.height(row_[0])! > 50 && page.tops[row_[1]] == under_ && page.above(row_[0]), [page.height(row_[0]) as Any, under_, page.tops]); picture("covers")
page.clear(row_[0]); settle(); expect("and then it is one row again", page.height(row_[0])! < 36, page.height(row_[0]) as Any);
until("all windows are in view again", page.lettered(place_)) { page.lettered(place_).seen.count == many_ }; settle()
for name in ["one.txt", "two.txt", "three.txt"] { page.press("Del", in: name); until("\(name) closes", page.names) { page.tag(name) == nil } }
// With one column in view, the new one moves there.
page.press("Show 1 Column", in: nil); settle(); page.motion = true
let count_ = page.names.count; page.clicks("Newcol", in: nil); until("Newcol takes the cursor and the pointer to the tag of the new column", page.ends(mouse_) as Any) { page.settled && page.ends(mouse_).map { $0.column == count_ + 1 && $0.pointed } == true }
page.motion = false; page.types("Delcol"); page.enter(); until("where a line can close it", page.names) { page.names.count == count_ }
page.press("Show 2 Columns", in: nil)
settle(); page.points(nil)

// The cursor after a click on a command, and a paste.
open("said.md"); page.insert("Hear: ", in: "said.md"); settle()
page.adds("Less", in: "said.md"); settle(); page.put(cursor: 2, in: "said.md"); let rest_ = page.rest("said.md"); page.clicks("Less", in: "said.md"); settle(); expect("a click on a command leaves the cursor in the text", page.types(in: "said.md") && page.rest("said.md") == rest_, page.rest("said.md") ?? "")
page.line("home.md", ""); page.clicks("Less", in: "said.md"); settle(); expect("and brings it there from another window", page.types(in: "said.md") && page.rest("said.md") == rest_, page.rest("said.md") ?? "")
page.press("+Plan", in: nil); until("a window without a file opens", page.names) { page.tag("+Plan") != nil }; page.insert("My **plan**.\n\n", in: "+Plan"); settle(); page.press("View", in: "+Plan"); until("its text is rendered", page.shown("+Plan") ?? "") { page.shown("+Plan")?.contains("**") == false }
page.pastes("Pasted *words*", in: "+Plan"); until("a paste in a rendered text of the person goes to its end", page.text("+Plan") ?? "") { page.text("+Plan")?.hasSuffix("\n\nPasted *words*") == true }; settle()
page.pastes("a pasted\nremark\n", in: "home.md"); until("a paste in another rendered text goes to its tag", page.tag("home.md") ?? "") { page.tag("home.md")?.hasSuffix("| a pasted remark") == true }; page.line("home.md", ""); page.escape(); settle()
let all = page.names
map(); page.press("Lock", in: nil); until("Lock ends the machine and the map", page.maps) { page.names.isEmpty && !page.maps }
page.start(); until("the person opens the machine again", page.names) { page.ready && page.names == all }; settle()

// Pictures. Each frame has a color of its own.
func image(_ name: String, _ wide: Int, _ high: Int, _ colors: [[Double]], _ frame: [CFString: Any], _ whole: [CFString: Any] = [:]) -> URL {
  let file = out.appendingPathComponent(name), to = CGImageDestinationCreateWithURL(file as CFURL, (name.hasSuffix("gif") ? "com.compuserve.gif" : "public.png") as CFString, colors.count, nil)!
  CGImageDestinationSetProperties(to, whole as CFDictionary)
  for color in colors {
    let one = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    one.setFillColor(red: color[0], green: color[1], blue: color[2], alpha: 1); one.fill(CGRect(x: 0, y: 0, width: wide, height: high)); CGImageDestinationAddImage(to, one.makeImage()!, frame as CFDictionary)
  }
  CGImageDestinationFinalize(to); return file
}
let dots = { (n: Int) in [kCGImagePropertyDPIWidth: n, kCGImagePropertyDPIHeight: n] as [CFString: Any] }, hues = [[1.0, 0, 0], [0, 1, 0], [0, 0, 1]]
let gif = { (loops: Int) in [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: loops]] as [CFString: Any] }, short = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.05]] as [CFString: Any]
let shots = [image("dense.png", 400, 200, [hues[0]], dots(144)), image("plain.png", 400, 200, [hues[1]], [:]), image("print.png", 400, 200, [hues[2]], dots(300)), image("ever.gif", 120, 60, hues, short, gif(0)), image("once.gif", 120, 60, hues, short)]
page.drop(shots, on: "home.md"); until("dropped files open", page.names) { shots.allSatisfy { page.tag($0.lastPathComponent) != nil } }
for one in shots { page.press("Del", in: one.lastPathComponent) }; settle()
open("shots.md"); page.insert("Pictures\n\n" + shots.enumerated().map { ($0 == 3 ? String(repeating: "words\n\n", count: 10) : "") + "![](\($1.lastPathComponent))\n\n" }.joined() + String(repeating: "words\n\n", count: 80), in: "shots.md"); settle(); page.box("shots.md"); page.press("View", in: "shots.md")
let sizes = { page.pictures("shots.md").map { [Double($0.size.width), Double($0.size.height)] } }, full = [400.0, 200], small = [120.0, 60]
until("a screenshot has two pixels for each point, and other pictures one", sizes()) { sizes() == [[200, 100], full, full, small, small] }
/// Draws the page for some seconds, as a screen does, and returns the colors of a picture.
func watch(_ n: Int, _ seconds: Double) -> [[Double]] {
  var seen: [[Double]] = []; let end = Date(timeIntervalSinceNow: seconds)
  while Date() < end { if let one = page.middle(n, in: "shots.md")?.map({ $0.rounded() }), !seen.contains(one) { seen.append(one) }; RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01)) }
  return seen
}
let frames = { (n: Int) in page.pictures("shots.md")[n].frames }
// It can come into sight for a moment, before the pictures above it have their sizes.
settle(1.5); let idle = frames(3); _ = watch(3, 0.5); expect("a picture that nobody sees does not move", page.middle(3, in: "shots.md") == nil && frames(3) == idle, [idle, frames(3)]); picture("sizes")
page.scroll("shots.md", to: 900); let moving = watch(3, 1); expect("a moving picture shows all its frames", Set(moving) == Set(hues) && frames(3) > 8, [moving, frames(3)] as [Any]); picture("moving")
let blue = page.middle(4, in: "shots.md")?.map { $0.rounded() }, played = frames(4); _ = watch(4, 0.5)
expect("a picture that plays once stays at its last frame", blue == hues[2] && page.middle(4, in: "shots.md")?.map { $0.rounded() } == hues[2] && frames(4) == played, [blue ?? [], played, frames(4)] as [Any])
// It plays 20 more frames, which take 2 s, and longer on a Mac that is busy.
page.scroll("shots.md", to: 3000); var rests = -1, looks = 0
while rests != frames(3), looks < 20 { rests = frames(3); looks += 1; _ = watch(3, 0.5) }
expect("it stops after a scroll away from it", frames(3) == rests, [rests, frames(3)])
page.scroll("shots.md", to: 900); let more = watch(3, 1); expect("and moves again after a scroll back", frames(3) > rests + 3 && more.count == 3, [rests, frames(3), more] as [Any])

// Drawing on a window. static/home/tests/drawing_test.tl has the rules for the words of a mark.
open("soup.md"); page.insert("# Soup\n\nBuy **two** cups of beans.\n\nCook the beans.\n", in: "soup.md"); settle(); page.press("Put", in: "soup.md"); page.press("View", in: "soup.md"); page.box("soup.md")
until("a text to draw on is rendered") { page.shown("soup.md")?.contains("Buy two cups") == true }; settle()
page.press("Draw", in: nil); until("Draw begins with the pen", page.tag("soup.md") ?? "") { page.tool("soup.md") == "pen" && page.inks("soup.md") }; settle()
expect("the tag has all rows of the tools", page.rows("soup.md").whole)
page.press("Box", in: "soup.md"); until("a press in the tag changes the tool") { page.tool("soup.md") == "box" }
page.stroke("soup.md", from: "two", to: "cups") { picture("draws") }; until("a box is on the words that it covers", page.marks("soup.md")) { page.marks("soup.md") == ["box two** cups [6, 4, 6, 4]"] }
page.press("Arrow", in: "soup.md"); until("the arrow is the tool") { page.tool("soup.md") == "arrow" }; page.stroke("soup.md", from: "Cook", to: "Soup", off: .zero); until("an arrow is drawn", page.marks("soup.md")) { page.marks("soup.md").last?.hasPrefix("arrow Cook") == true }
page.press("Text", in: "soup.md"); until("the text is the tool") { page.tool("soup.md") == "text" }; page.label("soup.md", at: "beans", "which ones, and how many of them do we need?"); until("a text has lines", page.marks("soup.md")) { page.marks("soup.md").last?.hasPrefix("text beans [\"which ones") == true }
picture("marks"); page.grab("soup.md"); expect("a click selects a mark", page.chosen("soup.md") != nil && page.chosen("soup.md") == page.first("soup.md"), page.chosen("soup.md") ?? "")
page.grab("soup.md", from: "two", to: "Cook"); until("a drag moves it to other words", page.marks("soup.md")) { page.marks("soup.md").first?.hasPrefix("box Cook the") == true }; picture("chosen")
page.press("Undo", in: "soup.md"); until("Undo takes the move back", page.marks("soup.md")) { page.marks("soup.md").first == "box two** cups [6, 4, 6, 4]" }
page.key(53); page.key(53); until("two times Escape end the drawing", page.tool("soup.md") ?? "") { page.tool("soup.md") == nil && page.types(in: "soup.md") }
page.press("Source", in: "soup.md"); until("the marks are on the source too", page.marks("soup.md")) { page.shown("soup.md")?.contains("**") == true && page.marks("soup.md").first == "box two** cups [6, 4, 6, 4]" }
page.type("x\n", in: "soup.md"); expect("they move with a letter at once", page.marks("soup.md").first == "box two** cups [6, 4, 6, 4]", page.marks("soup.md")); settle()
page.type("s", in: "soup.md", after: "cup"); page.select("two** cupss ", in: "soup.md"); page.insert("", in: "soup.md"); until("a mark without its words is pale", page.marks("soup.md")) { page.marks("soup.md").first?.hasSuffix("pale") == true }; picture("pale")
page.keys("cmd+z"); page.keys("cmd+z"); until("and fits them again when they are back", page.marks("soup.md")) { page.marks("soup.md").first == "box two** cups [6, 4, 6, 4]" }
page.press("Draw", in: "soup.md"); until("the person draws again") { page.tool("soup.md") != nil }; settle(); page.grab("soup.md"); page.key(51); until("Delete deletes a mark", page.marks("soup.md")) { page.marks("soup.md").count == 2 }
page.press("Done", in: "soup.md"); until("Done ends the drawing") { page.tool("soup.md") == nil }; page.press("Del", in: "soup.md"); settle()

// Pictures of the page and of windows, as programs get them.
open("took.md"); page.insert("Some words\n" + String(repeating: "more\n", count: 300), in: "took.md"); settle(); page.press("Put", in: "took.md"); page.scroll("took.md", to: 0); page.press("Draw", in: "took.md"); until("the pen is there") { page.tool("took.md") == "pen" }
page.press("Box", in: "took.md"); until("and the box") { page.tool("took.md") == "box" }; page.stroke("took.md", from: "Some", to: "words"); until("a mark is drawn") { page.marks("took.md").count == 1 }
page.press("Erase", in: "took.md"); until("without a selected mark, Erase is a tool") { page.tool("took.md") == "erase" }; page.stroke("took.md", from: "Some", to: "words"); until("and a drag removes the marks that it crosses", page.marks("took.md")) { page.marks("took.md").isEmpty }
page.press("Undo", in: "took.md"); until("Undo brings the mark back", page.marks("took.md")) { page.marks("took.md").count == 1 }
page.press("Done", in: "took.md"); until("the drawing ends") { page.tool("took.md") == nil }; settle()
let taken_ = page.taken("took.md"), owns_ = page.size("took.md") ?? []; expect("a picture of a window has one pixel for each point, and the marks", taken_?.size == owns_ && taken_?.marked == true, [taken_ as Any, owns_])
map(); let small_ = page.taken("took.md"); expect("so has one in the map", small_?.size == page.size("took.md") && small_?.marked == true, [small_ as Any, page.size("took.md") as Any]); page.press("Map", in: nil); until("the map closes") { !page.maps }; settle()
page.ask("took.md", "cp /mnt/acme/$FROMID/window one.png; cp /dev/screen all.png; echo ready; sleep 1; cp /dev/window mine.png; echo took all"); until("a program takes pictures", page.text("+cp") ?? "") { page.text("+cp")?.contains("took all") == true }; expect("without an error", page.text("+cp")?.contains("cp:") == false, page.text("+cp") ?? "")
open("shown.md"); page.insert("![](one.png)\n\n![](all.png)\n", in: "shown.md"); settle(); page.press("View", in: "shown.md")
until("they have the shapes of the window and of the page", page.pictures("shown.md").map(\.size)) { let its = page.pictures("shown.md").map(\.size); return its.count == 2 && zip(its, [owns_, page.size]).allSatisfy { abs($0.height / $0.width - Double($1[1]) / Double($1[0])) < 0.003 } }; picture("taken")
page.press("Show 2 Windows", in: nil); var filled = 0; while page.sees("took.md"), filled < 12 { filled += 1; open("fill\(filled).md") }; settle()
let sized_ = page.size("took.md") ?? [], hid_ = page.taken("took.md"); expect("a window out of view has the height of its column", !page.sees("took.md") && hid_?.size == [sized_.first ?? 0, page.room("took.md") ?? 0] && hid_?.marked == true, [filled, hid_ as Any, sized_, page.room("took.md") as Any])
expect("and it stays as it was", !page.sees("took.md") && page.size("took.md") == sized_, page.size("took.md") ?? [])
page.scroll("took.md", to: 900); let spot_ = page.scrolled("took.md") ?? 0, goes_ = page.follows("took.md"); _ = page.taken("took.md"); expect("also in the middle of its text", spot_ > 800 && page.scrolled("took.md") == spot_ && page.follows("took.md") == goes_, [spot_, page.scrolled("took.md") as Any])
for n in 1..<(filled + 1) { page.press("Del", in: "fill\(n).md") }; for one in ["shown.md", "+cp", "took.md"] { page.press("Del", in: one) }; until("the windows of this part close", page.names) { page.tag("took.md") == nil && page.tag("fill1.md") == nil }; page.press("Show 9 Windows", in: nil); settle()

// The theme of the person.
/// Returns whether the page behind the text of theme.tl has the color `right`.
func paper(_ right: [Double]) -> Bool { let its = page.behind("local Host", in: "theme.tl"); return its.count == 3 && zip(its, right).allSatisfy { abs($0 - $1) < 0.02 } }
func theme(_ values: String) { page.select(page.text("theme.tl")!, in: "theme.tl"); page.insert("local Host = require(\"lib.host\")\nlocal came = require(\"original.theme\")\nlocal theme: Host.Theme = { ...came, \(values) }\nreturn theme\n", in: "theme.tl"); settle(); page.press("Put", in: "theme.tl") }
let sees = { page.behind("local Host", in: "theme.tl") }, ten = [10 / 255.0, 10 / 255.0, 10 / 255.0], red = [0x60 / 255.0, 0x20 / 255.0, 0x20 / 255.0], light = [1, 1, 0xd0 / 255.0]
open("theme.tl"); until("theme.tl opens with its text") { page.text("theme.tl")?.contains("Host.Theme") == true }; view("theme.tl"); page.box("theme.tl"); settle(); expect("the first theme is dark, with its tags at the top", paper(ten) && page.below("theme.tl") == false, sees())
theme("colors = { ...came.colors!, paper = \"#602020\" }"); until("a changed color shows at once", sees()) { paper(red) }; expect("and the rest of the theme stays", page.below("theme.tl") == false)
theme("colors = { ...came.colors!, paper = \"#602020\" }, tags = \"bottom\""); until("the tags go to the bottom", within: 2) { page.below("theme.tl") == true }; picture("tags-bottom")
theme("colors = { ...came.colors!, paper = \"reed\" }"); until("a theme with a fault says why") { page.text("+Errors")?.contains("write a color such as") == true }; page.press("Del", in: "+Errors"); settle(); expect("and it changes nothing", paper(red) && page.below("theme.tl") == true, sees())
page.appearance = NSAppearance(named: .aqua); theme("scheme = \"both\", colors = { ...came.colors!, paper = \"#ffffd0\" }, night = { paper = \"#602020\" }"); until("by day the page has its colors", sees()) { paper(light) && page.below("theme.tl") == false }
page.appearance = NSAppearance(named: .darkAqua); until("by night it has the colors of the night", sees()) { paper(red) }; page.appearance = NSAppearance(named: .aqua); until("and by day the first ones again", sees()) { paper(light) }; page.appearance = nil
page.ask("home.md", "cp /use/original/themes/acme.tl ~/theme.tl"); until("a program changes the theme", sees()) { paper([1, 1, 0xea / 255.0]) }; picture("acme")
page.ask("home.md", "cp /use/theme.tl ~/theme.tl"); until("the first theme comes back", sees()) { paper(ten) }

// Without the sign-in, no program reaches the computer.
page.ask("home.md", "Claude sonnet low"); until("the window of an agent says where to sign in", page.text("+Claude") ?? "") { page.text("+Claude")?.contains("[Sign in](\(places.computer)/sign-in)") == true }
// The app signs in to the computer. That does not know the key of the app at first.
let signs = URL(string: places.computer + "/sign-in")!; var codes = 0, code = " http://localhost:8100/sign-in#wrong\n"; page.code = { codes += 1; return code }
page.browse(signs); until("the first sign-in asks for the code, and a wrong one is refused", page.says) { page.says == "Not signed in to your computer: this is not the code that it printed last" && codes == 1 && pass.asked == 1 }
code = door; page.browse(signs); until("the right code opens it, and the app asks for the passkey only once", [page.says, codes, pass.asked] as [Any]) { page.says == "Signed in to your computer" && codes == 2 && pass.asked == 2 }
page.press("echo hello > /mnt/acme/screens/main/status", in: nil); until("the status is another one", page.says) { page.says == "hello" }
page.browse(signs); until("a key that it knows opens it", page.says) { page.says == "Signed in to your computer" }; expect("without the code", codes == 2 && pass.asked == 3, [codes, pass.asked])

// The services of the computer.
page.ask("home.md", "cat /n/notes/today"); until("the machine has the files of a service", page.text("+cat") ?? "") { page.text("+cat")?.contains("a sunny day") == true }
page.ask("home.md", "cp /n/notes/big big.txt; cp big.txt /n/notes/back; cat /n/notes/same"); until("a service carries 3 MB in each direction", page.text("+cp") ?? "") { page.text("+cp")?.contains("all the same") == true }
expect("a service that is not there is refused", computer.connect("/dev/machine/host/nobody") == -ENOENT)
expect("a service of the machine itself is not one of the computer", computer.connect("/srv/notes") == -ENOENT)
// As after a new start of `cosmic machine --page`: the sign-in is not valid. A link of the person stays.
let other = Computer(Places(disk: out.appendingPathComponent("other"), computer: places.computer)), gone = out.appendingPathComponent("other/root/dev/machine/host")
try! FileManager.default.createDirectory(at: gone, withIntermediateDirectories: true)
FileManager.default.createFile(atPath: gone.appendingPathComponent("notes").path, contents: nil); symlink("/dev/machine/host/notes", gone.appendingPathComponent("a").path)
expect("no sign-in, no service", other.connect("/dev/machine/host/notes") == -ECONNREFUSED)
until("and its name goes") { (try? FileManager.default.contentsOfDirectory(atPath: gone.path)) == ["a"] }
// A sign-in counts for all environments, which share the cookie.
let third = Computer(Places(disk: out.appendingPathComponent("third"), computer: places.computer), cookie: disk), offered = out.appendingPathComponent("third/root/dev/machine/host/notes").path
page.press("echo hello > /mnt/acme/screens/main/status", in: nil); until("the status is another one again", page.says) { page.says == "hello" }
page.browse(signs); until("after a sign-in, another environment has the services too", page.says) { page.says == "Signed in to your computer" && FileManager.default.fileExists(atPath: offered) }; withExtendedLifetime(third) {}

// The Claude Code of this computer.
page.ask("+Claude", "run echo $((6*7))"); until("Claude Code answers in a window", page.text("+Claude") ?? "") { page.text("+Claude")?.contains("claude/sonnet answers here, with low effort") == true }
until("and runs a line in the machine", page.text("+Claude") ?? "") { page.text("+Claude")?.contains("It printed 42.") == true }
page.box("+Claude"); picture("agent")

/// Writes a program for the shell and returns its path.
func script(_ name: String, _ lines: String) -> String {
  let file = out.appendingPathComponent("programs/\(name)"); try! FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
  try! Data("#!/bin/sh\n\(lines)\n".utf8).write(to: file); chmod(file.path, 0o755); return file.path
}
page.press("Del", in: "+Claude"); until("the window of the agent goes") { page.tag("+Claude") == nil }
let broken = script("claude", "echo 'no model' >&2; exit 3"); page.ask("home.md", "Claude sonnet low"); until("a window for another agent opens") { page.tag("+Claude") != nil }; settle(0.5)
page.ask("+Claude", "hello"); until("an agent that ends says why", page.text("+Claude") ?? "") { page.text("+Claude")?.contains("Claude Code ended: no model") == true }; try! FileManager.default.removeItem(atPath: broken)

if weekly {
  // This asks GitHub itself for a code.
  page.press("GitHub", in: nil); until("GitHub shows a code", page.text("+GitHub") ?? "\(page.names)") { page.text("+GitHub")?.contains("Enter this code at") == true }
  let code_ = (page.text("+GitHub") ?? "").firstMatch(of: /\n# (\S+)\n/).map { String($0.1) }; expect("the code is there", code_ != nil, page.text("+GitHub") ?? "")
  // The app asks GitHub every 5 seconds. A machine that does not know the code any more would say that it has expired.
  if let code = code_ {
    page.stop(); page.start(); until("the next machine starts") { page.ready && page.tag("home.md") != nil }
    page.press("GitHub", in: nil); until("and shows the same code", page.text("+GitHub") ?? "\(page.names)") { page.text("+GitHub")?.contains(code) == true }
    settle(8); expect("and it still waits for the person", page.text("+GitHub")?.contains(code) == true, page.text("+GitHub") ?? "\(page.names)")
    // Another program asks GitHub again after the app was closed, which needs the part of the machine that holds the keys.
    page.close(); page.start(); until("the machine goes on") { page.ready && page.tag("+GitHub") != nil }
    page.press("Del", in: "+GitHub"); until("the window closes", page.names) { page.tag("+GitHub") == nil }; settle()
    page.press("GitHub", in: nil); until("and knows the same code", page.text("+GitHub") ?? "\(page.names)") { page.text("+GitHub")?.contains(code) == true }
  }
}
page.press("Docs", in: nil); until("Docs shows the documentation", page.text("+Docs") ?? "") { page.text("+Docs")?.contains("[Modules]") == true }

// The records of speed. This is late, because its window changes where the next ones open.
page.lags(0.1); settle()
let kinds = ["page\tstart", "machine\tstart", "input\tkeydown", "frame\tkeydown", "round\troom", "act\troom", "size\tpage"]
func recorded() -> Bool { let its = page.text("+Measure") ?? ""; return kinds.allSatisfy { its.contains($0 + "\n") } }
// While another program writes its records, those of the app wait for the next time.
for _ in 0..<10 where !recorded() {
  page.line(nil, "Measure \"SELECT kind, name FROM summary UNION SELECT kind, name FROM event\""); page.enter(); settle(1); page.lags(0.1)
}
expect("the machine has the records of the app", recorded(), page.text("+Measure") ?? "")
page.press("Del", in: "+Measure"); until("Del closes a window", page.names) { page.tag("+Measure") == nil }; settle()
page.press("Info", in: nil)
until("Info shows what the app tells", page.shown("+Info") ?? "", within: 60) { let its = page.shown("+Info") ?? ""; return ["app for the Mac", "macOS Version", "MB used, "].allSatisfy(its.contains) && (its.contains("not locked") || its.contains("locked with a key")) }
page.press("Del", in: "+Info"); until("Del closes it", page.names) { page.tag("+Info") == nil }; settle()
expect("no program reports an error", page.text("+Errors") == nil, page.text("+Errors") ?? "")

// The time from a letter to its text on the screen, in a text of 1 MB.
let long = String(repeating: "local number = 1 -- a line of a long text\n", count: 24_000)
page.line(nil, "New long.tl"); page.enter(); until("a window for a long text opens") { page.tag("long.tl") != nil }
page.type("", in: "long.tl"); page.insert(long, in: "long.tl"); settle(1)
let times = (0..<40).map { _ in let from = ContinuousClock.now; page.type("x", in: "long.tl"); page.picture(URL(fileURLWithPath: "/dev/null")); return Double((ContinuousClock.now - from).components.attoseconds) / 1e15 }.sorted()
print(String(format: "     a letter in a text of 1 MB takes %.1f ms with a picture of the page, at most %.1f ms", times[20], times[39]))
let turns = (0..<60).map { n in let from = ContinuousClock.now; page.scroll("long.tl", to: Double(n * 700)); page.picture(URL(fileURLWithPath: "/dev/null")); return Double((ContinuousClock.now - from).components.attoseconds) / 1e15 }.sorted()
print(String(format: "     a scroll of a page in it takes %.1f ms with a picture, at most %.1f ms", turns[30], turns[59]))
var usage = rusage(); getrusage(RUSAGE_SELF, &usage); print("     the app used at most \(usage.ru_maxrss / 1_048_576) MB")
settle(1); expect("the program has the long text", page.settled)
let errors = page.text("+Errors")

// A window program of the person that fails.
view("home.md"); page.ask("home.md", "mkdir -p ~/apps/windows; echo 'error(\"it is broken\")' > ~/apps/windows/main.tl; echo written"); until("the person changes the window program", page.text("+mkdir") ?? page.names) { page.text("+mkdir")?.hasPrefix("written") == true }
page.press("Del", in: "+mkdir"); until("its window closes", page.names) { page.tag("+mkdir") == nil }; page.clear("home.md"); settle(); let stood_ = page.names; page.stop(); page.start()
until("the app tells its status and its error", [page.says_, page.faults]) { page.says_.contains("the machine ended with status 1") && page.faults.contains("it is broken") }
page.start(plain: true); until("the original program starts", [stood_, page.names]) { page.ready && page.names == stood_ }
page.stop()
if wrong > 0, let errors { print("     +Errors: \(errors)") }
print(wrong == 0 ? "all passed" : "\(wrong) failed"); exit(wrong == 0 ? 0 : 1)
