--- Addresses, those of comments among them, and the plumber, which decides what an address or a word opens.

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Makes a comment on `about` in the window `name`.
local function comment(desk: Desk, name: string, about: string, words: string)
  desk:select(name, about)
  desk:comment(name, words)
  desk:select(name, "")
end

--- Prints the exact address of each comment, as the window of one links it, after its words.
local WHERE <const> = [[
local Comments = require("lib.comments")
for _, one in ipairs(assert(Comments.find("", "/", false))) do print(one.says[1]!.text .. "\t" .. one.link .. ":" .. one.lines .. one.fragment) end
print("end")
]]

--- Returns the addresses of the comments, by the words of the comment.
local function addresses(desk: Desk, count: integer): {string: string}
  desk:line("home.md", "Where")
  local text = desk:text("+Where", "end\n").body
  local out: mut {string: string} = {}
  local found = 0
  for words, to in text:gmatch("([^\n]*)\t([^\n]*)\n") do
    out[words] = to
    found = found + 1
  end
  assert(found == count, text)
  return out
end

local WORDS <const> = "A window is here, a window there.\n\n- one window\n- two\n\n> a quoted window\n\nThe last window, and a window.\n"

local function test_the_address_of_a_short_comment_finds_its_word_again()
  Desk.run(function(desk)
    desk:line("home.md", "plumb w.md")
    local w = desk:window("w.md")
    local starts: mut {integer} = {}
    local at = 1
    while true do
      local from, last = WORDS:find("window", at, true)
      if from == nil or last == nil then break end
      starts[#starts + 1] = from - 1
      at = last + 1
    end
    for i, start in ipairs(starts) do
      w.held = { start = start, ["end"] = start + 6, text = "window" }
      desk:comment("w.md", "comment " .. tostring(i))
    end
    w.held = nil
    assert(#starts == 6)
    local all = addresses(desk, 6)
    -- Lines come above.
    local above <const> = "A window here.\n\n"
    desk:press("w.md", "Source")
    desk:type("w.md", above:rep(6) .. WORDS)
    desk:press("w.md", "View")
    for i, start in ipairs(starts) do
      w.held = nil
      local to = all["comment " .. tostring(i)]!
      desk:ctl("home.md", "plumb " .. to)
      desk:selected("w.md", "window")
      local held = assert(w.held)
      assert(held["start"] == start + 6 * #above and held["text"] == "window", tostring(i) .. ": " .. to .. " is at " .. tostring(held["start"]))
    end
  end, { files = { ["w.md"] = WORDS, ["apps/Where/main.tl"] = WHERE } })
end

local function test_an_address_names_the_lines_of_a_block()
  Desk.run(function(desk)
    desk:line("home.md", "plumb w.md")
    for _, one in ipairs({ { "one window\n- two", "3,4" }, { "a quoted window", "6" }, { "The last", "8" } }) do
      comment(desk, "w.md", one[1]!, "comment " .. one[2]!)
    end
    for words, to in pairs(addresses(desk, 3)) do
      assert(to:find("/w.md:" .. words:match("%S+$")! .. "#", 1, true) ~= nil, words .. ": " .. to)
    end
    desk:press("w.md", "Source")
    desk:line("home.md", "Comments")
    desk:text("+Comments", "3 open comments")
    desk:follow("+Comments", "w.md:6")
    desk:selected("w.md", "a quoted window")
  end, { files = { ["w.md"] = WORDS, ["apps/Where/main.tl"] = WHERE } })
end

local function test_an_address_whose_words_are_gone_says_so()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    comment(desk, "s.md", "Two b.", "hm")
    local to = addresses(desk, 1)["hm"]!
    desk:press("s.md", "Source")
    desk:type("s.md", "One a. Six f. Three c.\n")
    desk:ctl("home.md", "plumb " .. to)
    desk:text("+Errors", "s.md:1: the text no longer contains the words of that address")
  end, { files = { ["s.md"] = "One a. Two b. Three c.\n", ["apps/Where/main.tl"] = WHERE } })
end

local function test_a_click_on_a_line_of_grep_goes_to_that_line()
  Desk.run(function(desk)
    --- Clicks `at` in the output `out`, and checks the file and the selection there.
    local function goes(out: string, at: string, name: string, wanted: string)
      if desk:has(name) ~= nil then desk:select(name, "") end
      desk:ctl(out, "look " .. tostring(desk:place(out, at)))
      desk:selected(name, wanted)
    end
    desk:line("home.md", "cd proj; grep -n map *")
    desk:text("proj/+grep", "plan.md:3:- a map")
    desk:ctl("proj/+grep", "look " .. tostring(desk:place("proj/+grep", "plan.md:3")))
    desk:selected("proj/plan.md", "- a map")
    goes("proj/+grep", "a map", "proj/plan.md", "- a map")
    goes("proj/+grep", "b:4:c.txt", "proj/b:4:c.txt", "x map")
    desk:line("proj/plan.md", "grep -rnC1 map .")
    desk:text("proj/+grep", "./plan.md-2-- tickets")
    goes("proj/+grep", "z map", "proj/plan.md-2-z.md", "z map")
    goes("proj/+grep", "./plan.md-2", "proj/plan.md", "- tickets")
    goes("proj/+grep", "nacks", "proj/plan.md", "- snacks")
    desk:line("proj/plan.md", "echo 'plan.md:4:3: text'; echo 'at plan.md:3: in main'")
    desk:text("proj/+echo", "in main")
    goes("proj/+echo", "text", "proj/plan.md", "- snacks")
    goes("proj/+echo", "plan.md:3", "proj/plan.md", "- a map")
    -- A name of a missing file is no address in another file.
    desk:line("home.md", "plumb proj/plan.md-3-old")
    desk:text("+plumb", "fits: proj/plan.md-3-old")
  end, { files = { ["proj/plan.md"] = "# Bring\n- tickets\n- a map\n- snacks\n", ["proj/b:4:c.txt"] = "one\nx map\n", ["proj/plan.md-2-z.md"] = "one\nz map\n" } })
end

local function test_a_fault_that_an_app_prints_leads_to_its_line()
  Desk.run(function(desk)
    desk:line("home.md", "cd proj; Bad")
    local out = desk:text("proj/+Bad", "apps/Bad/main.tl:2").body
    desk:ctl("proj/+Bad", "look " .. tostring(assert(out:find("main.tl:2", 1, true)) - 1))
    desk:window("/use/apps/Bad/main.tl")
    desk:selected("/use/apps/Bad/main.tl", 'local x: integer = "a"')
    -- cosmic names a module from /use.
    desk:line("home.md", "cd proj; Worse")
    out = desk:text("proj/+Worse", "apps/Worse/part.tl:1").body
    desk:ctl("proj/+Worse", "look " .. tostring(assert(out:find("part.tl:1", 1, true)) - 1))
    desk:window("apps/Worse/part.tl")
    -- `New` there makes a file in the folder of the window.
    desk:line("proj/+Worse", "New lib/win.tl")
    desk:window("proj/lib/win.tl")
  end, { files = {
    ["proj/a.txt"] = "", ["apps/Bad/main.tl"] = 'local y = 1\nlocal x: integer = "a"\nprint(x, y)\n',
    ["apps/Worse/main.tl"] = 'local Part = require("apps.Worse.part")\nprint(Part.x)\n',
    ["apps/Worse/part.tl"] = 'local x: integer = "a"\nreturn { x = x }\n',
  } })
end

local function test_a_person_can_change_what_a_word_opens()
  Desk.run(function(desk)
    desk:line("home.md", "cp /use/original/plumbing.tl . && echo copied")
    desk:text("+cp", "copied")
    desk:line("home.md", "sed -i 's/^local plumbing.*/&\\n  { match = \"bug-([0-9]+)\", to = \"run\", data = \"echo number %1 of %0\" },/' plumbing.tl; plumb bug-12")
    desk:text("+echo", "number 12 of bug-12")
    -- A file with an error is told, and the rules that came with the page apply.
    desk:line("home.md", "echo 'local x = = 1' > plumbing.tl; plumb s.md:2")
    desk:selected("s.md", "two")
    desk:text("+Errors", "plumbing.tl:1")
  end, { files = { ["s.md"] = "one\ntwo\n" } })
end

--- After a click, each rule takes its part of what stands between two spaces.
local function test_a_click_finds_the_part_that_a_rule_names()
  local body = table.concat({
    'x = {url="https://a.example/b_(c)"}.',
    "[t](https://a.example/c?q=1#d), (see:https://a.example/e).",
    "(#7056), cosmic-lua/use#291 color:#333",
    "BUG-12/BUG-13 BUG-14x",
    "ls(1)",
    "mailto:w@a.example,",
    "https://a.example/it's",
    "f('https://a.example/f?a[1]=x')",
    "https://a.example/{id}/x.",
    "https://a.example/Foo_(Schindler's_List),",
    "[https://a.example/g](https://a.example/h)",
  }, "\n")
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.txt")
    desk:window("a.txt")
    local function opens(at: string, address: string)
      desk:ctl("a.txt", "look " .. tostring(assert(body:find(at, 1, true)) + 1))
      desk:heard("browse", function(said): boolean return said.text == address end)
    end
    opens("https", "https://a.example/b_(c)")
    opens("b_(c", "https://a.example/b_(c)")
    opens("https://a.example/c", "https://a.example/c?q=1#d")
    opens("https://a.example/e", "https://a.example/e")
    desk:ctl("a.txt", "look " .. tostring(assert(body:find("7056", 1, true)) + 1))
    desk:window("+cosmic-7056")
    opens("12/", "https://bugs.example.com/12")
    opens("BUG-13", "https://bugs.example.com/13")
    opens("ls(", "https://man.example.com/1/ls")
    opens("w@a", "mailto:w@a.example")
    opens("https://a.example/it", "https://a.example/it's")
    opens("a[1]", "https://a.example/f?a[1]=x")
    opens("Foo_", "https://a.example/Foo_(Schindler's_List)")
    opens("{id}", "https://a.example/{id}/x")
    opens("https://a.example/g", "https://a.example/g")
    opens("https://a.example/h", "https://a.example/h")
    -- Without a click, the whole text counts.
    desk:line("home.md", "plumb \"https://a.example/it's\"; plumb xBUG-15")
    desk:heard("browse", function(said): boolean return said.text == "https://a.example/it's" end)
    desk:ctl("a.txt", "look " .. tostring(assert(body:find("#291", 1, true)) + 1))
    desk:window("+use-291")
    -- A part of another name is no number of a pull request.
    desk:ctl("a.txt", "look " .. tostring(assert(body:find("#333", 1, true)) + 1))
    desk:text("+plumb", "fits: xBUG-15")
  end, { files = { ["a.txt"] = body, ["plumbing.tl"] = (assert(Fs.read("plumbing.tl")):gsub("local plumbing: {Plumb.Rule} = {\n", function(all: string): string
    return all .. '  { match = "BUG-([0-9]+)", to = "web", data = "https://bugs.example.com/%1" },\n  { match = "([a-z]+)\\\\(([1-8])\\\\)", to = "web", data = "https://man.example.com/%2/%1" },\n'
  end)) } })
end

--- A click opens a file or a page of the documentation that stands in code or in a link.
local function test_a_click_finds_a_file_in_code()
  local body = 'run(open("proj/a.md:2")); [b](b.md), c=proj/c.md; f(..) ' .. ("long"):rep(500)
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.txt")
    desk:window("a.txt")
    for at, name in pairs({ ["proj/a"] = "proj/a.md", ["b.md"] = "b.md", ["proj/c"] = "proj/c.md" }) do
      desk:ctl("a.txt", "look " .. tostring(assert(body:find(at, 1, true)) + 1))
      desk:window(name)
    end
    desk:selected("proj/a.md", "two")
    -- Two dots in code are no folder.
    desk:ctl("a.txt", "look " .. tostring((assert(body:find("..)", 1, true)))))
    -- The error of a long text is cut, and a click on it still shows nothing.
    desk:ctl("a.txt", "look " .. tostring((assert(body:find("long", 1, true)))))
    desk:line("home.md", "plumb d.md")
    desk:window("d.md")
    assert(desk:has("/") == nil and desk:has("../") == nil and desk:has("..") == nil, desk:picture())
    assert(desk:has("+Errors") == nil, desk:picture())
  end, { files = { ["a.txt"] = body, ["proj/a.md"] = "one\ntwo\n", ["b.md"] = "two\n", ["proj/c.md"] = "three\n", ["d.md"] = "four\n" } })
end

--- Without its service, each press opens its text, and the person gets the reason.
local function test_a_press_without_the_plumber()
  Desk.run(function(desk)
    desk:ctl("home.md", "plumb s.md:2")
    desk:selected("s.md", "two")
    desk:text("+Errors", "/mnt/plumb")
  end, { files = { ["s.md"] = "one\ntwo\n", ["services/plumb.tl"] = "local x = = 1\n" } })
end

--- A text that goes nowhere holds no other one, and a press on spaces does nothing.
local function test_presses_that_go_nowhere()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.txt")
    desk:window("a.txt")
    desk:select("a.txt", "   ")
    desk:ctl("a.txt", "look 4")
    desk:line("home.md", "plumb b.md")
    desk:drawn("b.md", "two")
    assert(desk:has("/") == nil and desk:has("+Errors") == nil, desk:picture())
  end, { files = { ["a.txt"] = "one   two\n", ["b.md"] = "two\n" } })
end

--- The windows read their ports again after the service was away.
local function test_the_plumber_starts_again()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.md")
    desk:window("a.md")
    desk:line("home.md", "kill -9 $(cat ~/pid); plumb b.md")
    desk:text("+Errors", "/mnt/plumb ended")
    desk:window("b.md")
  end, { files = { ["a.md"] = "one\n", ["b.md"] = "two\n", ["services/plumb.tl"] = [[
local Fs = require("cosmic.fs")
local Own = require("lib.own")
local Plumb = require("lib.plumb")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
assert(Fs.write(Own.HOME .. "/pid", tostring(Proc.pid())))
assert(Service.run("plumb", Plumb.service))
]] } })
end

--- The files of /mnt/plumb, for a program of a person that reads a port of its own.
local function test_the_plumber_as_files()
  Desk.run(function(desk)
    local function prints(line: string, out: string)
      desk:line("home.md", "(" .. line .. ") > out.part 2>&1; mv out.part out")
      local got = desk:wait("the end of " .. line, function(): string? return desk:file("out") end)
      desk:line("home.md", "rm out")
      desk:wait("no file", function(): true?
        return if desk:file("out") == nil then true else nil end
      end)
      assert(got:find(out, 1, true) ~= nil, got)
    end
    prints("until ls /mnt/plumb 2> /dev/null; do sleep 0.1; done", "README\nedit\n")
    -- The reader of a port gets all fields.
    prints("(read -r line < /mnt/plumb/image; echo \"$line\" > one) & echo '{\"data\": \"a.png\", \"dst\": \"image\", \"mine\": 5}' > msg; until cat msg > /mnt/plumb/send 2> /dev/null; do sleep 0.05; done; wait; cat one", '"mine":5')
    prints("echo '{\"data\": \"#12\"}' > /mnt/plumb/send; echo $?", "0\n")
    desk:window("+cosmic-12")
    prints("echo '{\"date\": \"#12\"}' > /mnt/plumb/send", "data: write the text")
    prints("echo '{\"data\": \"a\", \"click\": 2}' > /mnt/plumb/send", "click: write the number of bytes")
    prints("echo 'local a: T = { { match = \"(\", to = \"edit\" } } return a' > /mnt/plumb/rules", "plumbing.tl:1: 1.match: ")
    prints("echo 'local a: T = { { to = \"Edit\" } } return a' > /mnt/plumb/rules", "plumbing.tl:1: 1.to: write the name of a port")
    assert(desk:file("plumbing.tl") == nil)
    -- A name is relative to the folder where the program runs, and a file that the windows serve opens too.
    desk:line("home.md", "echo hi")
    desk:text("+echo", "hi")
    prints("cd proj; plumb +echo; plumb a.md", "")
    desk:window("proj/a.md")
    assert(desk:has("+Errors") == nil, desk:picture())
    prints("mkdir 'my docs'; echo one > 'my docs/a.md'; cd 'my docs'; plumb a.md", "")
    desk:text("+Errors", "my docs/a.md: a window cannot show this file")
    prints("echo one > 'my f.txt'; plumb 'my f.txt:1: boom'", "")
    desk:text("+Errors", "my f.txt: a window cannot show this file")
    prints("echo one > top.md; plumb top.md", "")
    desk:window("top.md")
    prints("cd proj; plumb top.md; echo $?", "fits: top.md")
    prints("cd proj; plumb top.md; echo $?", "1\n")
    desk:line("home.md", "plumb /mnt/acme/index")
    desk:window("/mnt/acme/index")
    prints("echo '{\"data\": \"x\", \"dst\": \"nobody\"}' > /mnt/plumb/send", "no program reads /mnt/plumb/nobody")
  end, { files = { ["proj/a.md"] = "one\n" } })
end

--- A rule starts the program that reads its port, and gives it each text. The words of a program come to no shell.
local function test_a_rule_starts_a_program()
  Desk.run(function(desk)
    desk:line("home.md", "plumb pic.png; plumb pic2.png:3; plumb 'say-it'\\''s; echo no > made'")
    desk:text("+Seer", '"file":"' .. desk.home .. '/pic.png"')
    local seen = desk:text("+Seer", '"addr":"3"').body
    local _, count = seen:gsub("pic2?%.png\"", "")
    assert(seen:find("words: " .. desk.home .. "/pic.png", 1, true) ~= nil and count >= 2 and desk:has("+Seer2") == nil, seen)
    desk:text("+Say", "(it's; echo no > made)")
    assert(desk:file("made") == nil)
    -- The program that ended is started again for the next text.
    desk:line("home.md", "plumb one.txt")
    desk:wait("the first run", function(): true?
      return if (desk:file("seen") or ""):find("one.txt", 1, true) ~= nil then true else nil end
    end)
    desk:line("home.md", "plumb two.txt")
    desk:wait("the second run", function(): true?
      return if (desk:file("seen") or ""):find("two.txt", 1, true) ~= nil then true else nil end
    end)
  end, { files = {
    ["one.txt"] = "1", ["two.txt"] = "2", ["pic.png"] = "a", ["pic2.png"] = "b",
    ["plumbing.tl"] = [[local p: T = {
      { match = ".*\\.png(:[0-9]+)?", is = "file", to = "see", start = { "Seer", "%file" } },
      { match = ".*\\.txt", is = "file", to = "once", start = { "Once" } },
      { match = "say-(.*)", start = { "Say", "(%1)" } },
    } return p]],
    ["apps/Once/main.tl"] = [[
local Fs = require("cosmic.fs")
local Own = require("lib.own")
local Stream = require("cosmic.stream")
local port = assert(Stream.open("/mnt/plumb/once"))
local seen = ""
for line in Stream.lines(port):each() do
  seen = line
  break
end
assert(port:close())
assert(Fs.write(Own.HOME .. "/seen", seen))
]],
    ["apps/Say/main.tl"] = "print(arg[1])\n",
    ["apps/Seer/main.tl"] = [[
local Stream = require("cosmic.stream")
print("words: " .. arg[1]!)
for line in Stream.lines(assert(Stream.open("/mnt/plumb/see"))):each() do print(line) end
]],
  } })
end

--- A rule can ask for a window or a folder, and a file of rules can take in others.
local function test_rules_by_window_and_folder()
  Desk.run(function(desk)
    local function opens(name: string, line: string, address: string)
      desk:line(name, line)
      desk:heard("browse", function(said): boolean return said.text == address end)
    end
    desk:line("home.md", "plumb proj/a.log; plumb b.md")
    desk:window("proj/a.log")
    desk:window("b.md")
    opens("proj/a.log", "plumb x-1", "https://a.example/log/1")
    opens("b.md", "plumb x-2", "https://a.example/other/2")
    opens("b.md", "cd proj; plumb y-3", "https://a.example/proj/3")
    -- The rules of /use come after those of work.tl.
    desk:line("b.md", "plumb '#12'")
    desk:window("+cosmic-12")
    -- A change of a file that is taken in counts at once.
    opens("b.md", "sed -i s/other/new/ work.tl; plumb x-4", "https://a.example/new/4")
    desk:line("home.md", table.concat({
      "echo 'local w = require(\"plumbing\") local p: T = { { rules = w } } return p' > /mnt/plumb/rules",
      "echo 'local w = require(\"work\") local p: T = { { rules = w, to = \"web\" } } return p' > /mnt/plumb/rules",
      "echo 'local w = require(\"work\") local p: T = { { match = w, to = \"web\" } } return p' > /mnt/plumb/rules",
    }, "; "))
    desk:text("+echo", "1.rules: plumbing.tl takes in itself")
    desk:text("+echo", "1.to: a rule with `rules` can have no other field")
    desk:text("+echo", "`work` is no original")
    -- The next line goes to this window again once this one has ended.
    desk:text("+echo", "exit 1")
    desk:line("b.md", "echo 'local w = require(\"use.plumbing\") local p: T = { { rules = w } } return p' > /mnt/plumb/rules")
    desk:text("+echo", "write `require(\"original.plumbing\")`")
    -- A line that goes nowhere stops no other line.
    desk:line("home.md", "printf '{\"data\": \"#13\"}\\n{\"data\": \"no-file\"}\\n{\"data\": \"#14\"}' > /mnt/plumb/send")
    for _, n in ipairs({ "13", "14" }) do
      desk:window("+cosmic-" .. n)
    end
    desk:text("+printf", "fits: no-file")
    -- The windows tell an error in a file that is taken in.
    desk:line("b.md", "echo 'local x = = 1' > work.tl")
    desk:text("+Errors", "work.tl:1")
  end, { files = { ["proj/a.log"] = "one\n", ["b.md"] = "two\n",
    ["plumbing.tl"] = [[local work = require("work")
local usual = require("original.plumbing")
local p: T = { { rules = work }, { rules = usual } } return p]],
    ["work.tl"] = [[local p: T = {
      { match = "x-(.)", from = ".*\\.log", to = "web", data = "https://a.example/log/%1" },
      { match = "x-(.)", to = "web", data = "https://a.example/other/%1" },
      { match = "y-(.)", wdir = ".*/proj", to = "web", data = "https://a.example/proj/%1" },
    } return p]] } })
end

local function test_back_goes_to_where_the_person_was()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:window("s.md")
    local from, to = desk:window("home.md").id, desk:window("s.md").id
    desk:write("page/ctl", 'jumped {"from":{"id":"' .. from .. '","top":120},"to":{"id":"' .. to .. '","top":0}}')
    local before = #desk.said
    desk:write("page/ctl", "back")
    desk:heard("place", function(said): boolean
      return said.id == from
    end, before)
    -- The history of the browser goes back too, and the person can go forward there.
    desk:heard("back", function(_): boolean return true end, before)
    before = #desk.said
    desk:write("page/ctl", "go 1")
    desk:heard("place", function(said): boolean
      return said.id == to
    end, before)
    -- After the last step and before the first one there is nothing.
    before = #desk.said
    desk:write("page/ctl", "go 1")
    desk:write("page/ctl", "back")
    desk:write("page/ctl", "back")
    local places, backs = 0, 0
    for i = before + 1, #desk.said do
      if desk.said[i]!.kind == "place" then places = places + 1 end
      if desk.said[i]!.kind == "back" then backs = backs + 1 end
    end
    assert(places == 1 and backs == 1, tostring(places) .. " " .. tostring(backs))
  end, { files = { ["s.md"] = "one\ntwo\n" } })
end

--- A window can close before the plumber has its press. The file then opens in the active column.
local function test_a_window_closes_before_the_plumber_answers()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.md")
    local id = desk:drawn("a.md", "one").id
    desk:line("home.md", "echo '{\"data\": \"b.md\", \"src\": \"" .. id .. "\"}' > go; until [ -e gone ]; do sleep 0.02; done; cat go > /mnt/plumb/send")
    desk:press(id, "Del")
    desk:put("gone", "")
    desk:drawn("b.md", "two")
  end, { files = { ["a.md"] = "one\n", ["b.md"] = "two\n" } })
end
