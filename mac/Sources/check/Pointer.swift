// The tests of the pointer and of pictures: mouse buttons, scrolls between windows, pictures in texts, and drawing.
import AppKit
import Desk
import Host
import ImageIO

@MainActor func pointer() {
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
}
