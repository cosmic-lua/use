// Tests the windows of the app without a person: `check ROOT OUT`. ROOT is the folder that `cmd/mac/main.tl` lays out, and OUT gets a disk and pictures.
// It shows no window on the screen, so it also works while the screen is locked.
import AppKit
import AVFoundation
import Desk
import Host

setvbuf(stdout, nil, _IOLBF, 0)
var wrong = 0
func expect(_ what: String, _ right: Bool, _ is_: @autoclosure () -> Any = "") { print(right ? "ok   \(what)" : "FAIL \(what): \(is_())"); if !right { wrong += 1 } }

// The arithmetic.
expect("a flex box divides by shares", divided(100, shares: [1, 3], least: 10, most: [.infinity, .infinity]) == [25, 75])
expect("a part keeps its minimum", divided(100, shares: [0.01, 1], least: 34, most: [.infinity, .infinity]) == [34, 66])
expect("a part keeps its maximum", divided(100, shares: [1, 1], least: 10, most: [20, .infinity]) == [20, 80])
var ring = Strip(); ring.width = 1000; ring.narrowest = 320; ring.count = 2; ring.lay((1...5).map { .init(id: "\($0)", size: 1, windows: []) })
expect("the ring shows the first columns", ring.seen == [0, 1], ring.seen)
ring.show(3); expect("a column comes into view with the one before it", ring.seen == [2, 3], ring.seen)
ring.turn(by: 2); expect("the ring goes on after the last column", ring.seen == [4, 0], ring.seen)
ring.show(2); expect("the way back is short", ring.seen == [2, 3] || ring.seen == [1, 2], ring.seen)
ring.width = 400; ring.settle(); expect("a narrow page shows one column", ring.fits == 1)
var colors = Colors(["string": [4, 3, 10, 2], "keyword": [0, 3]]); colors.edited(at: 5, was: 0, now: 2)
expect("a color grows with its word, and the next ones move", colors.from == [0, 4, 16] && colors.to == [3, 9, 18], (colors.from, colors.to))
expect("a link is found by position", link(in: "see [a b](!Send) now" as NSString, at: 1) == nil && link(in: "see [a b](!Send) now" as NSString, at: 6)?.address == "!Send")
expect("the status has links", pieces("<a href=\"!Do%20it\">Do &amp; it</a> x") == [Piece(text: "Do & it", link: "!Do%20it"), Piece(text: " x")])
let style = Style(":root { --a: light-dark(#fff, #00000080); /* --a: red; */ --size: 20px; --w: 2em }")
expect("the style has colors and sizes", style.color("a", dark: false) == [1, 1, 1, 1] && style.color("a", dark: true)?.last.map { abs($0 - 0.5) < 0.01 } == true && style.number("w", 0) == 40)

final class Held: Keys { var its: [String: String] = [:]; func all() -> [String: String] { its }; func keep(_ key: String, for host: String) { its[host] = key } }
let root = URL(fileURLWithPath: CommandLine.arguments[1]), out = URL(fileURLWithPath: CommandLine.arguments[2]), disk = out.appendingPathComponent("disk"), keys = Held()
NSApplication.shared.setActivationPolicy(.prohibited)
let places = Places(disk: disk, cosmic: root.appendingPathComponent("cosmic"), boot: root.appendingPathComponent("boot"), files: root.appendingPathComponent("home"))
let desk = Desk(places, keys: keys, fonts: root.appendingPathComponent("fonts")), page = desk.page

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
picture("1-start")

page.line("home.md", "echo hello from the mac"); page.enter()
until("a typed line runs", page.names) { page.text("+echo")?.contains("hello from the mac") == true }
expect("the window of the output is only as high as its text", (page.height("+echo") ?? 999) < 200, page.height("+echo") ?? -1)

let source = "local word = \"é 😀\" -- a comment\n\nlocal function two(): integer\n  return 2\nend\n"
page.line(nil, "New trial.tl"); page.enter()
until("a new file opens", page.names) { page.tag("trial.tl") != nil }
page.type(source, in: "trial.tl")
until("its text gets colors", page.text("trial.tl") ?? "") { page.kind("local", in: "trial.tl") == "keyword" && page.kind("-- a", in: "trial.tl") == "comment" }
page.type("x", in: "trial.tl", after: "😀"); expect("the colors move with a letter at once", page.kind("-- a", in: "trial.tl") == "comment" && page.kind(" -- a", in: "trial.tl") == nil)
settle(); expect("the text is as typed", page.text("trial.tl") == source.replacingOccurrences(of: "😀", with: "😀x"), page.text("trial.tl") ?? "")
page.click("function", in: "trial.tl", times: 2); until("two clicks select a word", page.selection("trial.tl") ?? "") { page.selection("trial.tl") == "function" }
picture("2-colors"); expect("a text stays in place when its width changes", page.scrolled("home.md") == 0, page.scrolled("home.md") ?? -1)
page.keys("alt+arrowup"); until("More selects more", page.selection("trial.tl") ?? "") { (page.selection("trial.tl") ?? "").count > 8 }
page.keys("cmd+f"); settle(); page.line("trial.tl", ""); page.escape(); settle()
page.press("Put", in: "trial.tl"); until("Put saves the file", page.tag("trial.tl") ?? "") { page.tag("trial.tl")?.contains("Put") == false }
page.keys("cmd+z"); until("Undo takes back a change") { page.text("trial.tl") != source.replacingOccurrences(of: "😀", with: "😀x") }

page.line("trial.tl", "seq 1 3000"); page.enter()
until("a long output arrives") { page.text("+seq")?.hasSuffix("3000\n") == true }
settle(0.5); expect("its window follows the end", (page.scrolled("+seq") ?? 0) > 1000, page.scrolled("+seq") ?? -1)
page.line("+seq", ""); page.press("Look 1500", in: "+seq"); until("Look selects the match", page.selection("+seq") ?? "") { page.selection("+seq") == "1500" }
picture("3-look")

page.press("Newcol", in: nil); page.press("Newcol", in: nil); settle()
expect("there are more columns than fit", page.names.count > page.numbersInView.count, page.names)
page.keys("cmd+1"); settle(); expect("Cmd+1 goes to the first column", page.numbersInView.first == 1, page.numbersInView)
page.move("home.md", x: 0.9, y: 0.5); settle(); expect("a window moves to another column", page.names[0].contains("home.md") == false, page.names)
page.keys("cmd+."); settle(); picture("4-columns")

/// Returns whether a process whose command has `words` runs.
func runs(_ words: String) -> Bool {
  let ps = Process(), out = Pipe(); ps.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep"); ps.arguments = ["-f", words]; ps.standardOutput = out
  try! ps.run(); ps.waitUntilExit(); return ps.terminationStatus == 0
}
page.press("sleep 98765", in: "home.md")
until("a program runs in a window") { runs("sleep 98765") }
let start = Date()
page.press("Restart", in: nil); until("Restart ends the machine and starts another one", page.names) { page.starts == 2 && page.ready }
expect("and it does not wait", -start.timeIntervalSinceNow < 4, -start.timeIntervalSinceNow)
until("a program in a window ends with its machine", within: 1) { !runs("sleep 98765") }

let names = page.names
page.stop(); page.start()
until("after a new start the windows are there again", page.names) { page.ready && page.names == names }
picture("5-again")

// The links of a rendered text.
expect("a link has the color of links", page.draws("[shortcuts](shortcuts)", in: "home.md", as: "link") && !page.draws("from [shortcuts](shortcuts)", in: "home.md", as: "link"))
page.click("[shortcuts](shortcuts)", in: "home.md"); until("a click on a link follows it", page.names) { page.tag("shortcuts") != nil }
picture("6-links")

// The program changes the windows while the button of the mouse is down.
func open(_ name: String) { page.press("New \(name)", in: nil); until("\(name) opens", page.names) { page.tag(name) != nil }; settle() }
open("link.md"); page.type("[words](words)", in: "link.md"); settle(); page.press("View", in: "link.md"); until("the text is rendered") { page.tag("link.md")?.contains("Edit") == true }
settle(); page.click("[words](words)", in: "link.md", beside: true); settle(0.5); expect("a click beside a link does not follow it", page.tag("words") == nil, page.names)
func column(_ name: String) -> Int? { page.names.firstIndex { $0.split(separator: " ").contains(Substring(name)) } }
for name in ["a.txt", "b.txt", "c.txt", "d.txt"] { open(name) }
page.keys("cmd+1"); settle()
page.drag("a.txt", onto: "trial.tl"); settle(); expect("a drag of the box moves a window", column("a.txt") == column("trial.tl"), page.names)
let before = page.names
page.drag("a.txt", onto: "b.txt") { page.press("Del", in: "c.txt") }; settle()
expect("a drag ends when the program changes the windows", page.tag("c.txt") == nil && column("a.txt") == column("trial.tl"), [before, page.names])
page.drag("a.txt", onto: "b.txt") { page.press("Del", in: "a.txt") }; settle(); expect("the program can delete the window that is dragged", page.tag("a.txt") == nil, page.names)
open("e.txt"); let low = page.height("b.txt")!
page.box("b.txt") { page.press("Del", in: "e.txt"); until("a layout comes while the button is on a box") { page.tag("e.txt") == nil } }; settle()
expect("a click on a box makes its window high, also then", page.height("b.txt")! > low + 100 && page.height("b.txt")! > 2 * page.height("d.txt")!, [low, page.height("b.txt")!, page.height("d.txt")!])
page.box("b.txt"); settle(); expect("and a second click makes the windows equal", abs(page.height("b.txt")! - page.height("d.txt")!) < 2, [page.height("b.txt")!, page.height("d.txt")!])
let high = page.height("d.txt")!
page.divide(above: "d.txt", by: -30); settle(); expect("a drag of a line divides two windows", abs(page.height("d.txt")! - high - 30) < 2, [high, page.height("d.txt")!])
page.divide(above: "d.txt", by: -30) { page.press("Del", in: "d.txt"); until("the window below the line goes") { page.tag("d.txt") == nil } }; settle()
expect("and the layout is that of the program", page.settled, page.names)

page.type("one", in: "b.txt"); until("a change offers Put") { page.tag("b.txt")?.contains("Undo Put Del") == true }
page.hold("Undo", in: "b.txt") { page.press("Put", in: "b.txt") }; until("a press runs its command when the tag changes around it", page.text("b.txt") ?? "") { page.text("b.txt") != "one" }
settle(); page.hold("Del", in: "b.txt") { page.retag("b.txt") { $0.replacingOccurrences(of: " Del", with: "") } }; settle(); expect("a press on a command that goes away does nothing", page.tag("b.txt") != nil, page.names)

page.line("trial.tl", " words"); settle(); let typed = page.tag("trial.tl")!
page.keys("cmd+z"); settle(); expect("Undo in a tag takes back what the person typed", page.tag("trial.tl") != typed, typed)
page.line("trial.tl", " words"); settle(); page.retag("trial.tl") { "x" + $0.dropFirst(3) }; let changed = page.tag("trial.tl")!
page.keys("cmd+z"); expect("and nothing after the program changed the tag", page.tag("trial.tl") == changed, page.tag("trial.tl")!)

// Speech. The sound comes from a file, which `say` writes.
final class Spoken: Sound {
  var words = "", stopped = false
  func start(_ take: @escaping @Sendable (AVAudioPCMBuffer) -> Void) async throws {
    let file = out.appendingPathComponent("said.aiff"), say = Process(); say.executableURL = URL(fileURLWithPath: "/usr/bin/say"); say.arguments = ["-v", "Samantha", "-o", file.path, words]
    try say.run(); say.waitUntilExit(); stopped = false
    let sound = try AVAudioFile(forReading: file)
    while sound.framePosition < sound.length, let piece = AVAudioPCMBuffer(pcmFormat: sound.processingFormat, frameCapacity: 4096) { try sound.read(into: piece); take(piece) }
  }
  func stop() { stopped = true }
}
let spoken = Spoken(); page.hear(spoken)
spoken.words = "The quick brown fox jumps over the lazy dog."
open("said.md"); page.type("Hear: ", in: "said.md"); settle(); page.put(cursor: 6, in: "said.md")
page.press("Talk", in: "said.md"); until("words arrive while the person speaks", page.text("said.md") ?? "") { page.text("said.md")?.lowercased().contains("quick brown") == true }
page.press("Talk", in: "said.md"); until("a second press of Talk ends the speech") { !page.listens }
settle(); expect("the text has all words after the cursor", page.text("said.md")?.lowercased().hasPrefix("hear: the quick brown fox jumps over the lazy dog") == true, page.text("said.md") ?? "")
expect("the microphone is off", spoken.stopped)
page.keys("cmd+z"); until("Undo takes back the whole speech", page.text("said.md") ?? "") { page.text("said.md") == "Hear: " }
spoken.words = "A purple elephant."
page.press("Talk", in: "home.md"); until("words for a rendered text go to its tag", page.tag("home.md") ?? "") { page.tag("home.md")?.lowercased().contains("purple") == true }
page.enter(in: "home.md"); expect("Enter ends the speech at once", !page.listens && spoken.stopped)

// The time from a letter to its text on the screen, in a text of 1 MB.
let long = String(repeating: "local number = 1 -- a line of a long text\n", count: 24_000)
page.line(nil, "New long.tl"); page.enter(); until("a window for a long text opens") { page.tag("long.tl") != nil }
page.type("", in: "long.tl"); page.insert(long, in: "long.tl"); settle(1)
let times = (0..<40).map { _ in let from = ContinuousClock.now; page.type("x", in: "long.tl"); page.picture(URL(fileURLWithPath: "/dev/null")); return Double((ContinuousClock.now - from).components.attoseconds) / 1e15 }.sorted()
print(String(format: "     a letter in a text of 1 MB takes %.1f ms with a picture of the page, at most %.1f ms", times[20], times[39]))
settle(1); expect("the program has the long text", page.settled)
page.stop()
print(wrong == 0 ? "all passed" : "\(wrong) failed"); exit(wrong == 0 ? 0 : 1)
