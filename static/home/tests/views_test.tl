--- Blocks in a text that a view draws: forms, meters and charts, and the values of a form.

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.txt", letters = "r" }, { path = "lib", letters = "r" }, { path = "settings.txt", letters = "r" }, { path = "shortcuts.txt", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "style.css", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.txt", letters = "r" } }, loopback = { "127.0.0.1" } }

local FORM <const> = "# Run\n\n```form\ntask: fix flakes\nmodel: (x) opus ( ) haiku\nkeep: [ ]\n```\n\n```meter\ntests 3/4\n```\n\n```chart\na 1\nb 3\n```\n\n```text\nplain\n```\n\n[Go](<!echo \"$task/$model/$keep\">)\n"

--- Changes a part of a block, as a person who uses the form does. `name` is the name of the part.
local function fill(desk: Desk, window: string, block: integer, from: integer, was: string, now: string, name: string)
  desk:ctl(window, string.format('change {"block":%d,"from":%d,"was":%q,"now":%q,"name":%q}', block, from, was, now, name))
end

local function test_a_form_keeps_its_values_in_the_text()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb f.md")
    local f = desk:drawn("f.md", "<input")
    desk:drawn("f.md", "<progress")
    desk:drawn("f.md", 'class="bar"')
    assert(f.html:find("<pre", 1, true) ~= nil, f.html)
    fill(desk, "f.md", 1, 7, "fix flakes", "more words!", "task")
    fill(desk, "f.md", 1, #"task: more words!\nmodel: " + 1, "(x) opus ( ) haiku", "( ) opus (x) haiku", "model")
    fill(desk, "f.md", 1, #"task: more words!\nmodel: ( ) opus (x) haiku\nkeep: " + 1, "[ ]", "[x]", "keep")
    desk:text("f.md", "task: more words!")
    desk:follow("f.md", "Go")
    desk:text("+echo", "more words!/haiku/true")
    for _ = 1, 3 do
      desk:press("f.md", "Undo")
    end
    desk:text("f.md", "task: fix flakes")
  end, { files = { ["f.md"] = FORM } })
end

local function test_a_choice_right_after_typing_keeps_its_place()
  -- This view never ends for a changed text. Until a view has drawn the new text, the page names the old places.
  local slow, count = assert(Fs.read("views/form.tl")):gsub("return function%(text: string%): Parts.Node\n", "%0  while text:find('0123456789', 1, true) ~= nil do end\n")
  assert(count == 1)
  local type Fill = {was: string, now: string, name: string, before: string}
  --- Fills in the form `form` before its view draws it again, and expects the text `after`.
  local function try(form: string, after: string, fills: {Fill})
    Desk.run(function(desk)
      desk:line("home.md", "win plumb f.md")
      desk:drawn("f.md", "<input")
      for _, one in ipairs(fills) do
        fill(desk, "f.md", 1, #one.before + 1, one.was, one.now, one.name)
      end
      desk:text("f.md", after)
    end, { files = { ["views/form.tl"] = slow, ["f.md"] = "```form\n" .. form .. "\n```\n" } })
  end
  try("t: x\nm: (x) a ( ) b\nk: [ ]", "t: x0123456789\nm: ( ) a (x) b\nk: [x]", {
    { before = "t: ", was = "x", now = "x0123456789", name = "t" },
    { before = "t: x\nm: ", was = "(x) a ( ) b", now = "( ) a (x) b", name = "m" },
    { before = "t: x\nm: (x) a ( ) b\nk: ", was = "[ ]", now = "[x]", name = "k" },
  })
  -- Two parts have one name.
  try("t: x\ns: [ ]\ns: [ ]", "t: x0123456789\ns: [x]\ns: [ ]", {
    { before = "t: ", was = "x", now = "x0123456789", name = "t" },
    { before = "t: x\ns: ", was = "[ ]", now = "[x]", name = "s" },
  })
  -- An empty text is at each place.
  try("a: x\nb: ", "a: x0123456789\nb: Q", {
    { before = "a: ", was = "x", now = "x0123456789", name = "a" },
    { before = "a: x\nb: ", was = "", now = "Q", name = "b" },
  })
  -- A program adds a line above the parts. Their places are not known until the view has drawn it, so nothing changes.
  Desk.run(function(desk)
    desk:line("home.md", "win plumb f.md")
    desk:drawn("f.md", "<input")
    desk:ctl("f.md", "edit 1s/$/\\nnew: 0123456789/")
    desk:text("f.md", "new: 0123456789")
    fill(desk, "f.md", 1, #"a: x\nb: " + 1, "", "Q", "b")
    desk:text("f.md", "```form\nnew: 0123456789\na: x\nb: \n```")
  end, { files = { ["views/form.tl"] = slow, ["f.md"] = "```form\na: x\nb: \n```\n" } })
end

local function test_a_fault_in_a_view_shows_in_its_block()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb g.md")
    local g = desk:drawn("g.md", 'class="fault"')
    desk:drawn("g.md", "<progress")
    assert(g.html:find("views/big.tl", 1, true) ~= nil, g.html)
    desk:put("views/big.tl", 'local Parts = require("lib.parts")\nreturn function(text: string): Parts.Node\n  return { kind = "text", text = text:upper() }\nend\n')
    desk:drawn("g.md", "HELLO")
  end, { files = { ["views/big.tl"] = 'local Parts = require("lib.parts")\nreturn function(text: string): Parts.Node\n  return { kind = "text", text = text + 1 }\nend\n', ["g.md"] = "```big\nhello\n```\n\n```meter\nx 1/2\n```\n" } })
end

local function test_the_last_text_of_a_fast_program_shows()
  Desk.run(function(desk)
    desk:line("home.md", "win run sh fast.sh")
    desk:text("+sh", "n 9/9")
    desk:wait("the full meter", function(): true?
      return if desk:window("+sh").html:find('value="1"', 1, true) ~= nil then true else nil end
    end)
  end, { files = { ["fast.sh"] = "win write ctl view\nfor i in 1 2 3 4 5 6 7 8 9; do printf '```meter\\nn %s/9\\n```\\n' $i | win write body; done\n" } })
end

local function test_the_clock_shows_the_time_as_its_form_says()
  Desk.run(function(desk)
    desk:line("home.md", "win run Clock")
    desk:wait("the time", function(): true?
      return if desk.page_status:find("%d:%d%d") ~= nil then true else nil end
    end)
    -- It has no window until a person asks for it.
    assert(desk:has("+Clock") == nil, desk:picture())
    desk:line("page", "List")
    desk:drawn("+List", "Clock")
    desk:follow("+List", "Show")
    local text = desk:drawn("+Clock", "<input").body
    local at = assert(text:find("[ ]", 1, true), text) - assert(text:find("zone:", 1, true), text) + 1
    fill(desk, "+Clock", 1, at, "[ ]", "[x]", "seconds")
    desk:wait("the time with seconds", function(): true?
      return if desk.page_status:find("%d:%d%d:%d%d") ~= nil then true else nil end
    end)
  end)
end

local function test_a_text_gets_the_colors_of_its_language()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb a.tl")
    local id = desk:window("a.tl").id
    local said = desk:heard("colors", function(said): boolean return said["colors"] == id end)
    -- The positions count UTF-16 units, each from the one before.
    local at = assert(Json.object_of(said["at"]))
    local strings, comments = assert(Json.encode(at["string"]!)), assert(Json.encode(at["comment"]!))
    assert(strings == "[10,7]" and comments == "[18,11]", strings .. " " .. comments)
    local before = #desk.said
    desk:line("home.md", "win plumb b.txt")
    desk:window("b.txt")
    desk:line("home.md", "win plumb m.md")
    desk:drawn("m.md", '<span class="c-keyword">local</span>')
    for i = before + 1, #desk.said do
      assert(desk.said[i]!["colors"] == nil, "a text without a language has colors")
    end
  end, { files = { ["a.tl"] = 'local x = "a€😀b" -- é😀 note\n', ["b.txt"] = "local\n", ["m.md"] = "# T\n\n```tl\nlocal a = 1\n```\n" } })
end
