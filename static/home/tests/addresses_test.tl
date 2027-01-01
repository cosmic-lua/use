--- Addresses, those of comments among them, and the plumber, which decides what an address or a word opens.

local Desk = require("tests.desk")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Makes a comment on `about` in the window `name`.
local function comment(desk: Desk, name: string, about: string, words: string)
  desk:select(name, about)
  desk:comment(name, words)
  desk:select(name, "")
end

--- Shows the comments in the window `+Comments`, and returns the addresses there, by the words of the comment, when `count` comments are there.
local function addresses(desk: Desk, count: integer): {string: string}
  desk:line("home.md", "Comments")
  local text = desk:text("+Comments", tostring(count) .. " open comment").body
  local out: mut {string: string} = {}
  for to, words in text:gmatch("%]%(<([^!>][^>]*)>%).-%*%*you%*%* %S+\n\n> ([^\n]+)\n") do
    out[words] = to
  end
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
    desk:press("w.md", "Edit")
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
  end, { files = { ["w.md"] = WORDS } })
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
    desk:press("w.md", "Edit")
    desk:follow("+Comments", "w.md:6")
    desk:selected("w.md", "a quoted window")
  end, { files = { ["w.md"] = WORDS } })
end

local function test_an_address_whose_words_are_gone_says_so()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    comment(desk, "s.md", "Two b.", "hm")
    local to = addresses(desk, 1)["hm"]!
    desk:press("s.md", "Edit")
    desk:type("s.md", "One a. Six f. Three c.\n")
    desk:ctl("home.md", "plumb " .. to)
    desk:text("+Errors", "s.md:1: the text no longer contains the words of that address")
  end, { files = { ["s.md"] = "One a. Two b. Three c.\n" } })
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
    desk:text("+Errors", "proj/plan.md-3-old: there is no such file")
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

local function test_the_plumber_is_a_program_that_a_person_can_change()
  Desk.run(function(desk)
    desk:line("home.md", "cp -r /original/apps/plumber apps && echo copied")
    desk:text("+cp", "copied")
    desk:line("home.md", "plumb apps/plumber/main.tl")
    local mine = desk:text("apps/plumber/main.tl", "  local number =").body
    desk:type("apps/plumber/main.tl", (mine:gsub("  local number =", '  if text == "win" then return "run echo my own plumber" end\n  local number =', 1)))
    desk:press("apps/plumber/main.tl", "Put")
    desk:line("home.md", "plumb win")
    desk:text("+echo", "my own plumber")
    -- One that does not compile is told, and a press opens its text.
    desk:type("apps/plumber/main.tl", "local x = = 1\n")
    desk:press("apps/plumber/main.tl", "Put")
    desk:line("home.md", "plumb s.md:2")
    desk:selected("s.md", "two")
    desk:text("+Errors", "plumber/main.tl:1")
  end, { files = { ["s.md"] = "one\ntwo\n" } })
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

--- A window can close before the plumber answers its press. The file then opens in the active column.
local function test_a_window_closes_before_the_plumber_answers()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.md")
    local id = desk:drawn("a.md", "one").id
    desk:ctl(id, "plumb b.md")
    desk:press(id, "Del")
    desk:drawn("b.md", "two")
  end, { files = { ["a.md"] = "one\n", ["b.md"] = "two\n", ["apps/plumber/main.tl"] = 'local Clock = require("cosmic.clock")\nlocal Json = require("cosmic.json")\nlocal Stream = require("cosmic.stream")\nfor line in Stream.lines(Stream.from_fd(0)):each() do\n  local what = Json.string_of((Json.decode_object(line) or {})["text"]) or ""\n  if what == "b.md" then assert(Clock.sleep(Clock.ms(500))) end\n  print("open " .. what)\nend\n' } })
end
