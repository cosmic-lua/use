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

rules()

/// Stands for the keychain, with the key of the person's keys.
final class Held: Secret { var key: Data?; func get() -> Data? { key }; func put(_ key: Data) { self.key = key } }
/// Stands for the Secure Enclave and for a passkey, which need a person.
final class Stand: Seal {
  let key = Data((0..<32).map { _ in UInt8.random(in: 0...255) }); var refuses = false, asked = 0
  func make() async throws -> (key: Data, record: Data) { let record = Data("{\"stand\": 1}".utf8); return (try await open(record), record) }
  func open(_ record: Data) async throws -> Data { asked += 1; if refuses { throw Fault("nobody confirmed") }; return key }
}
let seal = Stand(), pass = Stand(), root = URL(fileURLWithPath: CommandLine.arguments[1]), out = URL(fileURLWithPath: CommandLine.arguments[2]), disk = out.appendingPathComponent("disk"), keys = Held()
NSApplication.shared.setActivationPolicy(.prohibited)
/// The address that `cosmic machine --page` printed, with its code. Its Claude Code is a stand-in (cmd/mac/main.tl).
let door = CommandLine.arguments[3], places = Places(disk: disk, computer: String(door.split(separator: "/sign-in")[0])), computer = Computer(places), folders = Folders(first: disk)
/// The keys of the environment `work`.
let works = Held()
let desk = Desk(of: folders, seal: seal, pass: pass, fonts: root.appendingPathComponent("fonts")) { name in
  let first = name.isEmpty, its = Places(disk: folders.folder(name), computer: places.computer), there = first ? computer : Computer(its, cookie: disk)
  return Environment(name: name, places: its, computer: there, keys: first ? keys : works, carry: Inside.carry(its, parts: root, computer: there))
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
// Beside the compiled programs, cosmic keeps what the files of a program require (`.requires`), which a first start always writes.
page.ask("home.md", "ls ~/.cache/cosmic/standalone/*.lua 2> /dev/null; echo no more")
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
// The app closes and starts again.
/// Closes the machine, runs `meanwhile`, and starts it again. A shell then starts again in its window, without its variables.
func closes(_ what: String, _ meanwhile: () -> Void = {}) {
  page.ask("home.md", "win"); until("\(what): the shell shows its prompt", page.text("+win") ?? "") { page.text("+win") == "$ " }; settle()
  page.end("+win", "x=kept; echo $x"); page.enter(); until("\(what): the shell answers", page.text("+win") ?? "") { page.text("+win")?.hasSuffix("\nkept\n$ ") == true }; settle()
  page.stop(); meanwhile(); page.start(); until("\(what): the window of the shell comes back", page.names) { page.ready && page.text("+win")?.contains("\nkept\n") == true }; settle(1)
  page.end("+win", "echo now-$x; ls /mnt/factotum"); page.enter()
  until("\(what): the shell and the service of the keys start again", page.text("+win") ?? "\(page.names)") { let its = page.text("+win") ?? ""; return its.contains("\nnow-\n") && its.contains("needkey") }
  page.press("Del", in: "+win"); until("\(what): the shell closes", page.names) { page.tag("+win") == nil }; settle()
}
closes("closed")

// The environments.
/// Types a line in the tag of the page, and waits for the environment `name`.
func opens(_ name: String, _ line: String) { page.line(nil, line); page.enter(); until("\(line) opens the environment \"\(name)\"", page.named) { page.named == name && page.ready && page.text("home.md") != nil }; settle() }
page.ask("home.md", "echo first > ~/only.txt"); page.ask("home.md", "win"); until("the shell shows its prompt", page.text("+win") ?? "") { page.text("+win") == "$ " }; settle()
page.end("+win", "echo one"); page.enter(); until("and answers", page.text("+win") ?? "") { page.text("+win")?.hasSuffix("\none\n$ ") == true }; settle()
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
expect("and the file with the keys is encrypted", { let file = try? Data(contentsOf: folders.folder("work").appendingPathComponent("keys.db")); return file != nil && !file!.starts(with: Data("SQLite".utf8)) && file!.range(of: Data("a-key-of-work".utf8)) == nil }() && works.key?.count == 32 && works.key != keys.key)
expect("the next start of the app begins with it", folders.last == "work", folders.last)
page.line(nil, "Switch work"); page.enter(); until("Switch says that it is open", page.says) { page.says == "This environment is open already" }
page.line(nil, "Switch"); page.enter(); until("Switch lists both", page.shown("+Switch") ?? "") { let its = page.shown("+Switch") ?? ""; return its.contains("/") && its.contains("work") && its.contains("open now") }
expect("a name that no folder can have changes nothing", { page.line(nil, "Switch " + String(repeating: "a", count: 300)); page.enter(); settle(1); return page.named == "work" && page.says.contains("cannot open") }(), page.says)
opens("", "Switch /"); until("the windows of the first one are back", page.text("+win") ?? "\(page.names)") { page.text("+win")?.contains("\none\n") == true }
page.ask("home.md", "cat /mnt/factotum/ctl; echo over"); until("which has other keys", page.text("+cat") ?? "") { page.text("+cat")?.contains("over") == true && page.text("+cat")?.contains("api.example.com") == false }
page.press("Del", in: "+cat"); until("and its window closes", page.names) { page.tag("+cat") == nil }
opens("work", "Switch work"); page.line(nil, "Keys"); page.enter(); until("the keys of the other one are still there", page.shown("+Keys") ?? "\(page.names)") { has_("api.example.com Delete", in: "+Keys") }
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
page.stop(); page.start(); until("the windows come back", page.names) { page.ready && page.text("home.md") != nil }; settle()
let again = prints("cat /net/tailnet/status"); expect("the node starts again with its state after the app was closed", node(again) == "Starting" && again.contains("desk"), again)
if weekly {
  // The node waits 20 s for the join before it says so.
  let inside = prints("cosmic fetch http://nosuch/ 2>&1"), outside = prints("cosmic fetch http://no.such.invalid/ 2>&1")
  expect("the node takes a name of the tailnet, and leaves others to this computer", inside.contains("has not joined its tailnet yet") && !outside.contains("tailnet") && outside.contains("no.such.invalid"), (inside, outside))
  // Only the node itself gives this answer, so the connection went by its files.
  let byFiles = prints("(bind /net.alt/tcp /net/tcp; https_proxy= http_proxy= cosmic fetch http://nosuch/ 2>&1)")
  expect("a person can make programs connect by the files of the node", byFiles.contains("has not joined its tailnet yet"), byFiles)
}
expect("and ends when the person leaves", node(prints("echo logout > /net/tailnet/ctl; cat /net/tailnet/status")) == "Stopped")
// A person can make programs connect by the files of the node, also while the machine is on no tailnet.
let boundNet = prints("(bind /net.alt/tcp /net/tcp; ls /net/tcp; https_proxy= http_proxy= cosmic fetch http://no.such.invalid/ 2>&1); echo then; ls /net/tcp")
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
let once = seal.asked; closes("locked") { page.forgets() }; expect("the person confirmed once", seal.asked == once + 1, seal.asked - once)

// The program changes the windows while the button of the mouse is down.
func column(_ name: String) -> Int? { page.names.firstIndex { $0.split(separator: " ").contains(Substring(name)) } }
/// Brings a window into view.
func view(_ name: String) { page.views(name); settle() }
func open(_ name: String) { page.press("New \(name)", in: nil); until("\(name) opens", page.names) { page.tag(name) != nil }; settle() }
open("link.md"); page.type("[words](words)", in: "link.md"); settle(); page.press("View", in: "link.md"); until("the text is rendered") { page.tag("link.md")?.contains("Source") == true }
settle(); page.click("words", in: "link.md", beside: true); settle(0.5); expect("a click beside a link does not follow it", page.tag("words") == nil, page.names)
texts()
pointer()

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
page.ask("+Claude", "run echo $((6*7))"); until("Claude Code answers in a window", page.text("+Claude") ?? "") { page.text("+Claude")?.contains("claude/sonnet, with low effort, answers at your computer") == true }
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
