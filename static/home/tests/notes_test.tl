--- Notes, the addresses in them, and the plumber, which decides what an address or a word opens.

local Desk = require("tests.desk")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Writes the note `words` about `about` in the window `name`.
local function note(desk: Desk, name: string, about: string, words: string)
  desk:select(name, about)
  desk:comment(name, words)
  desk:select(name, "")
end

local function test_a_note_has_an_address_the_words_and_a_quote()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb s.md")
    note(desk, "s.md", "Two b.", "why b?")
    local text = desk:text("+Notes", "why b?").body
    assert(text:find("[s.md:1](<./s.md:1", 1, true) == 1 and text:find("\n\n> Two b.\n\nwhy b?\n", 1, true) ~= nil, text)
    desk:drawn("+Notes", "<blockquote>")
    -- What is noted is marked in its window.
    desk:wait("the mark", function(): true?
      return if desk:window("s.md").marks:find("Two b.", 1, true) ~= nil then true else nil end
    end)
    -- The notes stay, and an address in them leads to the words.
    local again = Desk.again(desk)
    again:follow("+Notes", "s.md:1")
    again:selected("s.md", "Two b")
    again:line("home.md", "win take +Notes/body")
    again:text("+win", "why b?")
    assert(again:window("+Notes").body == "", again:picture())
    again:close()
  end, { files = { ["s.md"] = "One a. Two b. Three c.\n" } })
end

local function test_a_note_begins_a_new_paragraph()
  Desk.run(function(desk)
    note(desk, "home.md", "text windows", "one")
    desk:window("+Notes")
    for _, old in ipairs({ "foo bar", "foo bar\n", "foo bar\n\n" }) do
      desk:press("+Notes", "Edit")
      desk:type("+Notes", old)
      note(desk, "home.md", "text windows", "two")
      local text = desk:text("+Notes", "two").body
      assert(text:sub(1, 18) == "foo bar\n\n[home.md:", text)
    end
  end)
end

local function test_a_selection_runs_in_each_text_and_comment_takes_it_to_the_notes()
  Desk.run(function(desk)
    local state <const> = ' {"here":false,"asking":true,"words":false}'
    local function does(name: string, what: string, how: string)
      local after = #desk.said
      desk:ctl(name, "key " .. what .. state)
      desk:heard("act", function(said): boolean return said.how == how end, after)
    end
    desk:select("home.md", "text windows")
    does("home.md", "Run", "run")
    does("home.md", "Comment", "quote")
    desk:press("home.md", "Edit")
    desk:select("home.md", "text windows")
    does("home.md", "Run", "run")
    desk:ctl("home.md", 'runs {"text":"echo a\\n\\necho b"}')
    desk:text("+echo", "a\nb\n")
    -- Lines that belong together stay as they are.
    desk:ctl("home.md", 'runs {"text":"echo a # no\\ncase x in\\nx)\\n  echo \'it\\n; is\'\\n  ;;\\nesac"}')
    desk:text("+eval", "a\nit\n; is\n")
    note(desk, "home.md", "text windows", "one")
    desk:press("+Notes", "Edit")
    desk:select("+Notes", "one")
    does("+Notes", "Run", "send")
    -- A text without a file has notes too.
    desk:line("home.md", "+Plan")
    desk:type("+Plan", "first thing")
    desk:select("+Plan", "first")
    does("+Plan", "Comment", "quote")
  end)
end

local WORDS <const> = "A window is here, a window there.\n\n- one window\n- two\n\n> a quoted window\n\nThe last window, and a window.\n"

local function test_the_address_of_a_short_note_finds_its_word_again()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb w.md")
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
      desk:comment("w.md", "note " .. tostring(i))
    end
    w.held = nil
    local notes = desk:text("+Notes", "note " .. tostring(#starts))
    -- Lines come above.
    local above <const> = "A window here.\n\n"
    desk:press("w.md", "Edit")
    desk:type("w.md", above:rep(6) .. WORDS)
    desk:press("w.md", "View")
    local i = 0
    for to in notes.body:gmatch("%]%(<%./(.-)>%)") do
      i = i + 1
      w.held = nil
      desk:ctl("+Notes", "plumb " .. to)
      desk:selected("w.md", "window")
      local held = assert(w.held)
      assert(held["start"] == starts[i]! + 6 * #above and held["text"] == "window", tostring(i) .. ": " .. to .. " is at " .. tostring(held["start"]))
    end
    assert(i == #starts and i == 6, tostring(i))
  end, { files = { ["w.md"] = WORDS } })
end

local function test_an_address_names_the_lines_of_a_block()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb w.md")
    for i, one in ipairs({ { "one window\n- two", "3,4" }, { "a quoted window", "6" }, { "The last", "8" } }) do
      note(desk, "w.md", one[1]!, "note " .. tostring(i))
      desk:text("+Notes", "[w.md:" .. one[2]! .. "]")
    end
    desk:press("w.md", "Edit")
    desk:follow("+Notes", "w.md:6")
    desk:selected("w.md", "a quoted window")
  end, { files = { ["w.md"] = WORDS } })
end

local function test_a_note_whose_words_are_gone_says_so()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb s.md")
    note(desk, "s.md", "Two b.", "hm")
    desk:press("s.md", "Edit")
    desk:type("s.md", "One a. Six f. Three c.\n")
    desk:follow("+Notes", "s.md:1")
    desk:text("+Errors", "s.md:1: the text no longer contains the words of that address")
  end, { files = { ["s.md"] = "One a. Two b. Three c.\n" } })
end

local function test_a_quote_moves_to_the_notes_and_back()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb s.md")
    desk:window("s.md")
    desk:ctl("s.md", 'quote {"text":"Two b.","start":7,"end":13}')
    local notes = desk:window("+Notes")
    assert(notes.body:sub(-10) == "> Two b.\n\n" and notes.status:find("back", 1, true) ~= nil, desk:picture())
    desk:type("+Notes", notes.body .. "why b?")
    desk:ctl("+Notes", 'key Comment {"here":false,"asking":false,"words":false}')
    desk:heard("act", function(said): boolean return said.how == "back" end)
    desk:ctl("+Notes", "noted")
    assert(notes.status == "" and notes.state!.rendered, desk:picture())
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
    desk:line("home.md", "win plumb proj/plan.md-3-old")
    desk:text("+Errors", "proj/plan.md-3-old: there is no such file")
  end, { files = { ["proj/plan.md"] = "# Bring\n- tickets\n- a map\n- snacks\n", ["proj/b:4:c.txt"] = "one\nx map\n", ["proj/plan.md-2-z.md"] = "one\nz map\n" } })
end

local function test_a_fault_that_an_app_prints_leads_to_its_line()
  Desk.run(function(desk)
    desk:line("home.md", "cd proj; Bad")
    local out = desk:text("proj/+Bad", "main.tl:2").body
    desk:ctl("proj/+Bad", "look " .. tostring(assert(out:find("main.tl:2", 1, true)) - 1))
    desk:window("apps/Bad/main.tl")
    desk:selected("apps/Bad/main.tl", 'local x: integer = "a"')
  end, { files = { ["proj/a.txt"] = "", ["apps/Bad/main.tl"] = 'local y = 1\nlocal x: integer = "a"\nprint(x, y)\n' } })
end

local function test_the_plumber_is_a_program_that_a_person_can_change()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb apps/plumb/main.tl")
    local mine = desk:text("apps/plumb/main.tl", "  local number =").body
    desk:type("apps/plumb/main.tl", (mine:gsub("  local number =", '  if text == "win" then return "run echo my own plumber" end\n  local number =', 1)))
    desk:press("apps/plumb/main.tl", "Put")
    desk:line("home.md", "win plumb win")
    desk:text("+echo", "my own plumber")
    -- One that does not compile is told, and the original goes on.
    desk:type("apps/plumb/main.tl", "local x = = 1\n")
    desk:press("apps/plumb/main.tl", "Put")
    desk:line("home.md", "win plumb s.md:2")
    desk:selected("s.md", "two")
    desk:text("+Errors", "instead of yours")
  end, { files = { ["s.md"] = "one\ntwo\n" } })
end

local function test_back_goes_to_where_the_person_was()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb s.md")
    desk:window("s.md")
    local from, to = desk:window("home.md").id, desk:window("s.md").id
    desk:write("page/ctl", 'jumped {"n":0,"from":{"id":"' .. from .. '","top":120},"to":{"id":"' .. to .. '","top":0}}')
    local before = #desk.said
    desk:write("page/ctl", "go 0")
    desk:heard("place", function(said): boolean
      return said.id == from
    end, before)
  end, { files = { ["s.md"] = "one\ntwo\n" } })
end
