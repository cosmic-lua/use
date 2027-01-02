// The tests of the texts in the windows: rendered texts, tables, folds, the scrollbar, shells, messages, sections and comments.
import AppKit
import Desk
import Host

@MainActor func texts() {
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
  final class Spot_: RemarkSign { var at = [CGFloat](); var place: CGRect? { at.isEmpty ? nil : CGRect(x: at[0], y: at[1], width: 1, height: 1) }; func shows(_: Remark, left: CGFloat, middle: CGFloat, tall: CGFloat, wide: CGFloat?) { at = [left, middle, tall, wide ?? -1] }; func leaves() { at = [] } }
  func remarks(_ all: [Int], _ edge: CGFloat) -> [[CGFloat]] {
    let its = Remarks<Spot_>({}), list = all.enumerated().map { "{\"id\":\"\($0)\",\"line\":\"you: a\",\"on\":{\"from\":\($1),\"to\":\($1 + 1)}}" }.joined(separator: ",")
    its.set(try! JSONDecoder().decode([Remark].self, from: Data("[\(list)]".utf8)))
    its.place(edge: edge, step: 18, tall: 32, seat: { $0.on.from < 0 ? nil : $0.on.from / 10 }, end: { CGPoint(x: 100, y: 20 * CGFloat($0)) }) { Spot_() }; return its.visible.map(\.sign.at)
  }
  expect("a comment has the room to the edge", remarks([3], 400) == [[110, 0, 32, 280]], remarks([3], 400)); expect("two on a line share it", remarks([3, 5], 400) == [[110, 0, 32, 135], [255, 0, 32, 135]], remarks([3, 5], 400))
  expect("without room, only the signs stand there", remarks([3, 5], 240) == [[110, 0, 32, -1], [128, 0, 32, -1]], remarks([3, 5], 240)); expect("and at the edge at least", remarks([3], 105) == [[87, 0, 32, -1]], remarks([3], 105))
  expect("lines near each other share the height", remarks([3, 13], 400) == [[110, 0, 20, 280], [110, 20, 20, 280]], remarks([3, 13], 400)); expect("lost words have no line", remarks([-1], 400) == [], remarks([-1], 400))
}
