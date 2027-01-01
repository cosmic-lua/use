--- Blocks in a text that a view draws: forms, meters and charts, and the values of a form.

local Chart = require("views.chart")
local Desk = require("tests.desk")
local Diff = require("views.diff")
local Fs = require("cosmic.fs")
local Host = require("lib.host")
local Parts = require("lib.parts")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local FORM <const> = "# Run\n\n```form\ntask: fix flakes\nmodel: (x) opus ( ) haiku\nkeep: [ ]\n```\n\n```meter\ntests 3/4\n```\n\n```chart\na 1\nb 3\n```\n\n```text\nplain\n```\n\n[Go](<!echo \"$task/$model/$keep\">)\n"

local SLOW <const> = 'local Clock = require("cosmic.clock")\nlocal Form = require("views.form")\nlocal Parts = require("lib.parts")\nreturn function(text: string): Parts.Node\n  local _, _ = Clock.sleep(Clock.ms(400))\n  return Form(text)\nend\n'
--- The same form, but it waits until the test opens it with the file `open`.
local GATED <const> = 'local Clock = require("cosmic.clock")\nlocal Env = require("cosmic.env")\nlocal Form = require("views.form")\nlocal Fs = require("cosmic.fs")\nlocal Parts = require("lib.parts")\nreturn function(text: string): Parts.Node\n  while Fs.stat(assert(Env.get("HOME")) .. "/open") == nil do\n    local _, _ = Clock.sleep(Clock.ms(5))\n  end\n  return Form(text)\nend\n'

--- Changes a part of a block, as a person who uses the form does. `name` is the name of the part.
local function fill(desk: Desk, window: string, block: integer, from: integer, was: string, now: string, name: string)
  desk:ctl(window, string.format('change {"block":%d,"from":%d,"was":%q,"now":%q,"name":%q}', block, from, was, now, name))
end

local function test_a_form_keeps_its_values_in_the_text()
  Desk.run(function(desk)
    desk:line("home.md", "plumb f.md")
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

--- Returns the texts in the chart of `text`, in order.
local function words(text: string): string
  local out: mut {string} = {}
  for word in Parts.html(Chart(text)):gmatch("<text[^>]*>([^<]*)</text>") do
    out[#out + 1] = word
  end
  return table.concat(out, "|")
end

local function test_what_a_chart_contains_decides_its_form()
  local function same(text: string, wanted: string)
    local is = words(text)
    assert(is == wanted, is)
  end
  same("Monday 12\nTuesday,30.5\n\n", "Monday|12|Tuesday|30.5")
  same("money\na -2\nb 0", "money|a|-2|b|0")
  -- The numbers of a spread are at the right, below what they mean.
  same("bus 24 41 55\nline 5 1 2 3", "half|95%|max|bus|24|41|55|line 5|1|2|3")
  same("bus 24 41 55\nb 3", "bus 24 41|55|b|3")
  -- What does not fit has no middle, and a long number is shorter.
  same("frame app.js Window.draw.other 1", "frame app.js W…ow.draw.other|1")
  same(("字"):rep(30) .. " 1", ("字"):rep(8) .. "…" .. ("字"):rep(7) .. "|1")
  same(("ab "):rep(40) .. "\na 1234.56789", ("ab "):rep(11) .. "a…" .. (" ab"):rep(11) .. "|a|1234.57")
  same("a\255b 1\n" .. ("9"):rep(400) .. " " .. ("9"):rep(400), ("9"):rep(34) .. "…" .. ("9"):rep(33) .. "|a?b|1")
  same("a 1784483611\nb 1234567.8\nc 12345678901234", "a|1784483611|b|1234568|c|1.23457e+13")
  same("1700-01-01T00:00:00Z 1\n2200-01-01T00:00:00Z 1", "0|0.5|1|1|1700-01-01|2200-01-01")
  -- The rows can be in any order. The last one has its number.
  same("ms\n2026-12-29T01:00:00Z 40\n2026-12-28T20:00:00Z 7", "ms|0|10|20|30|40|40|2026-12-28 20:00|2026-12-29 1:00")
  same("2026-12-28T20:00:00Z 7", "0|2|4|6|8|7|2026-12-28 20:00")
  same("2026-12-28T20:00:00Z 0\n2026-12-28T20:05:00Z 0", "0|1|0|2026-12-28 20:00|20:05")
  same("2026-12-28T20:00:00Z -5\n2027-01-20T20:05:00Z 5", "-5|0|5|5|2026-12-28|2027-01-20")
  same("", "")
  same("no numbers", "no numbers")
  assert(Parts.html(Chart("2026-12-28T20:00:00Z 7")):find('class="line"', 1, true) ~= nil)
end

local function test_a_chart_shows_the_time_of_the_person()
  Desk.run(function(desk)
    desk:line("home.md", "plumb c.md")
    desk:drawn("c.md", "2026-12-28 20:00")
    desk:write("page/room", '{"width":1000,"zone":"America/Los_Angeles","parts":[]}')
    desk:drawn("c.md", "2026-12-28 12:00")
  end, { files = { ["c.md"] = "```chart\n2026-12-28T20:00:00Z 7\n```\n" } })
end

local function test_quick_changes_in_a_form_all_find_their_places()
  Desk.run(function(desk)
    desk:line("home.md", "plumb f.md")
    desk:drawn("f.md", "<input")
    -- The view needs more time than the person, so the page still has the places of the first text.
    fill(desk, "f.md", 1, 7, "fix flakes", "fix flakes and more words", "task")
    fill(desk, "f.md", 1, #"task: fix flakes\nmodel: " + 1, "(x) opus ( ) haiku", "( ) opus (x) haiku", "model")
    fill(desk, "f.md", 1, #"task: fix flakes\nmodel: (x) opus ( ) haiku\nkeep: " + 1, "[ ]", "[x]", "keep")
    fill(desk, "f.md", 1, 7, "fix flakes and more words", "less", "task")
    desk:follow("f.md", "Go")
    desk:text("+echo", "less/haiku/true")
  end, { files = { ["f.md"] = FORM:gsub("form", "slow", 1), ["views/slow.tl"] = SLOW } })
end

local function test_a_quick_change_of_an_empty_field_finds_its_place()
  Desk.run(function(desk)
    desk:line("home.md", "plumb f.md")
    desk:drawn("f.md", "<input")
    fill(desk, "f.md", 1, 7, "a", "abcdef", "task")
    fill(desk, "f.md", 1, #"task: a\nnote: " + 1, "", "x", "note")
    desk:text("f.md", "task: abcdef\nnote: x")
  end, { files = { ["f.md"] = "```slow\ntask: a\nnote: \n```\n", ["views/slow.tl"] = SLOW } })
end

local function test_quick_changes_find_the_nearest_of_two_steps_with_one_name()
  Desk.run(function(desk)
    desk:line("home.md", "plumb f.md")
    desk:drawn("f.md", "<input")
    fill(desk, "f.md", 1, 4, "x", "longer", "t")
    fill(desk, "f.md", 1, #"t: x\ns: [ ]\ns: " + 1, "[ ]", "[x]", "s")
    desk:text("f.md", "t: longer\ns: [ ]\ns: [x]")
    fill(desk, "f.md", 1, #"t: x\ns: " + 1, "[ ]", "[x]", "s")
    desk:text("f.md", "t: longer\ns: [x]\ns: [x]")
  end, { files = { ["f.md"] = "```slow\nt: x\ns: [ ]\ns: [ ]\n```\n", ["views/slow.tl"] = SLOW } })
end

local function test_a_change_of_an_empty_field_after_that_of_a_program_changes_no_other_line()
  Desk.run(function(desk)
    desk:line("home.md", "plumb f.md")
    desk:put("open", "")
    desk:drawn("f.md", "<input")
    assert(Fs.remove(desk.home .. "/open"))
    desk:line("home.md", "printf '```slow\\nnew: yes\\na: x\\nb: \\n```\\n' > " .. desk:at("f.md") .. "/body")
    desk:text("f.md", "new: yes")
    fill(desk, "f.md", 1, #"a: x\nb: " + 1, "", "Q", "b")
    desk:put("open", "")
    desk:drawn("f.md", 'data-was="yes"')
    desk:text("f.md", "new: yes\na: x\nb: \n")
  end, { files = { ["f.md"] = "```slow\na: x\nb: \n```\n", ["views/slow.tl"] = GATED } })
end

local function test_a_fault_in_a_view_shows_in_its_block()
  Desk.run(function(desk)
    desk:line("home.md", "plumb g.md")
    local g = desk:drawn("g.md", 'class="fault"')
    desk:drawn("g.md", "<progress")
    assert(g.html:find("views/big.tl", 1, true) ~= nil, g.html)
    desk:put("views/big.tl", 'local Parts = require("lib.parts")\nreturn function(text: string): Parts.Node\n  return { kind = "text", text = text:upper() }\nend\n')
    desk:drawn("g.md", "HELLO")
  end, { files = { ["views/big.tl"] = 'local Parts = require("lib.parts")\nreturn function(text: string): Parts.Node\n  return { kind = "text", text = text + 1 }\nend\n', ["g.md"] = "```big\nhello\n```\n\n```meter\nx 1/2\n```\n" } })
end

--- A view also changes with a module that it requires.
local function test_a_view_draws_again_after_a_change_in_its_module()
  Desk.run(function(desk)
    desk:line("home.md", "plumb g.md")
    desk:drawn("g.md", "ONE")
    desk:put("lib/loud.tl", 'local record Loud\n  WORD: string\nend\nLoud.WORD = "TWO"\nreturn Loud\n')
    desk:drawn("g.md", "TWO")
  end, { files = { ["lib/loud.tl"] = 'local record Loud\n  WORD: string\nend\nLoud.WORD = "ONE"\nreturn Loud\n', ["views/loud.tl"] = 'local Parts = require("lib.parts")\nlocal Loud = require("lib.loud")\nreturn function(_: string): Parts.Node\n  return { kind = "text", text = Loud.WORD }\nend\n', ["g.md"] = "```loud\nx\n```\n" } })
end

--- The page updates the time in a block too.
local function test_the_times_in_a_block_change()
  Desk.run(function(desk)
    desk:line("home.md", "plumb g.md")
    desk:drawn("g.md", "<time")
    desk:ctl("g.md", "whole 2026-12-31T19:29:37Z")
    desk:heard("times", function(said): boolean
      return said.times!["2026-12-31T19:29:37Z"] ~= nil
    end)
  end, { files = { ["views/at.tl"] = 'local Parts = require("lib.parts")\nreturn function(text: string): Parts.Node\n  return { kind = "words", text = text:match("%S+") or "" }\nend\n', ["g.md"] = "```at\n2026-12-31T19:29:37Z\n```\n" } })
end

local function test_the_last_text_of_a_fast_program_shows()
  Desk.run(function(desk)
    desk:starts("sh fast.sh")
    desk:text("+sh", "n 9/9")
    desk:wait("the full meter", function(): true?
      return if desk:window("+sh").html:find('value="1"', 1, true) ~= nil then true else nil end
    end)
  end, { files = { ["fast.sh"] = "echo view > /mnt/acme/$winid/ctl\nfor i in 1 2 3 4 5 6 7 8 9; do printf '```meter\\nn %s/9\\n```\\n' $i > /mnt/acme/$winid/body; done\n" } })
end

local function test_the_clock_shows_the_time_as_its_form_says()
  Desk.run(function(desk)
    desk:starts("Clock")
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
    desk:line("home.md", "plumb a.tl")
    local id = desk:window("a.tl").id
    local said = desk:heard("colors", function(said): boolean return said.id == id end)
    -- The positions count UTF-16 units, each from the one before.
    local strings, comments = table.concat(said.colors!["string"]!, ","), table.concat(said.colors!["comment"]!, ",")
    assert(strings == "10,7" and comments == "18,11", strings .. " " .. comments)
    local before = #desk.said
    desk:line("home.md", "plumb b.txt")
    desk:window("b.txt")
    desk:line("home.md", "plumb m.md")
    desk:drawn("m.md", '<span class="c-keyword">local</span>')
    for i = before + 1, #desk.said do
      assert(desk.said[i]!.kind ~= "colors", "a text without a language has colors")
    end
  end, { files = { ["a.tl"] = 'local x = "a€😀b" -- é😀 note\n', ["b.txt"] = "local\n", ["m.md"] = "# T\n\n```tl\nlocal a = 1\n```\n" } })
end

--- The start of a long text shows first. A window that opens at a place gets the whole text before it.
local function test_the_start_of_a_long_text_comes_first()
  local all: mut {string} = {}
  for n = 1, 3000 do
    all[n] = "Paragraph " .. tostring(n) .. " of a long text."
  end
  Desk.run(function(desk)
    desk:line("home.md", "plumb long.md")
    local id = desk:drawn("long.md", "Paragraph 3000 of").id
    local sizes: mut {integer} = {}
    for _, said in ipairs(desk.said) do
      if said.kind == "html" and said.id == id and #(said.blocks or {}) > 0 then
        sizes[#sizes + 1] = #said.blocks!
      end
    end
    assert(#sizes >= 3 and sizes[1]! < 700, "the first part is not small: " .. tostring(sizes[1]) .. " of " .. tostring(#sizes))
    local sum = 0
    for _, size in ipairs(sizes) do
      sum = sum + size
    end
    assert(sum == 3000, "the blocks came more than once: " .. tostring(sum))
    desk:line("home.md", "plumb other.md:2990")
    local other = desk:window("other.md").id
    desk:heard("show", function(said): boolean return said.id == other end)
    local had = 0
    for _, said in ipairs(desk.said) do
      if said.kind == "show" and said.id == other then break end
      if said.kind == "html" and said.id == other then had = had + #(said.blocks or {}) end
    end
    assert(had == 1500, "the page does not have the whole text before it shows the place: " .. tostring(had))
  end, { files = { ["long.md"] = table.concat(all, "\n\n") .. "\n", ["other.md"] = table.concat(all, "\n\n", 1, 1500) .. "\n" } })
end

--- Returns the blocks of each message `html` of the window `id` after the first `after` messages.
local function parts_of(desk: Desk, id: string, after?: integer): {{Host.Block}}
  local out: mut {{Host.Block}} = {}
  for i = (after or 0) + 1, #desk.said do
    local said = desk.said[i]!
    if said.kind == "html" and said.id == id and #(said.blocks or {}) > 0 then
      out[#out + 1] = said.blocks!
    end
  end
  return out
end

--- A file that opens at an earlier position, a form after the first part, and a view on the border of the first part.
local function test_the_rest_of_a_long_text()
  local all: mut {string} = {}
  for n = 1, 3000 do
    all[n] = "Paragraph " .. tostring(n) .. " of a long text."
  end
  local text = table.concat(all, "\n\n")
  local start = text:sub(1, 16280):match("^.*\n\n") or ""
  Desk.run(function(desk)
    -- `plumb` can end before the window is there.
    desk:line("home.md", "plumb long.md; until grep -q 'name\":\"long.md' /mnt/acme/index; do sleep 0.01; done; cat /mnt/acme/$(grep 'name\":\"long.md' /mnt/acme/index | sed 's/.*\"id\":\"\\([^\"]*\\)\".*/\\1/')/values")
    desk:text("+plumb", "hello")
    local id = desk:window("long.md").id
    desk:write(id .. "/where", '{"top":9000}')
    desk:line("long.md", "Del")
    desk:line("home.md", "plumb long.md")
    id = desk:drawn("long.md", 'value="hello"').id
    assert(#parts_of(desk, id) == 1, "the place is not in the first part")
    desk:line("home.md", "plumb view.md")
    id = desk:drawn("view.md", "Paragraph 3000 of").id
    local seen = 0
    for _, blocks in ipairs(parts_of(desk, id)) do
      for _, one in ipairs(blocks) do
        if one.html:find("ONE", 1, true) ~= nil then
          seen = seen + 1
          assert(one.html:find("TWO", 1, true) ~= nil, "the view got a part of its block")
        end
      end
    end
    assert(seen == 1, tostring(seen))
  end, { files = {
    ["views/big.tl"] = 'local Parts = require("lib.parts")\nreturn function(text: string): Parts.Node\n  return { kind = "text", text = text:upper() }\nend\n',
    ["long.md"] = text .. "\n\n```form\ntask: hello\n```\n",
    ["view.md"] = "```sh\nls\n```\n\n" .. start .. "```big\none\n\n" .. ("x"):rep(200) .. "\n\ntwo\n```\n\n" .. text .. "\n",
  } })
end

--- The host keeps the colors of the source while the window shows the rendered text, so they come again only after a change.
local function test_the_rendered_text_keeps_the_colors()
  Desk.run(function(desk)
    desk:line("home.md", "plumb g.md")
    local id = desk:drawn("g.md", "one").id
    local function colored(of: string, after?: integer)
      desk:heard("colors", function(said): boolean return said.id == of end, after)
    end
    desk:press("g.md", "Source")
    colored(id)
    desk:press("g.md", "View")
    local before = #desk.said
    desk:press("g.md", "Source")
    -- The colors of a window that opens later come after those of this one.
    desk:line("home.md", "plumb a.tl")
    colored(desk:window("a.tl").id)
    for i = before + 1, #desk.said do
      assert(desk.said[i]!.kind ~= "colors" or desk.said[i]!.id ~= id, "the same colors came again")
    end
    before = #desk.said
    desk:line("home.md", ("echo '# two' > /mnt/acme/%s/body"):format(id))
    colored(id, before)
    -- The page moves its colors with a change, so the first text needs them again.
    before = #desk.said
    desk:line("home.md", ("echo '# one' > /mnt/acme/%s/body"):format(id))
    colored(id, before)
    -- The person cuts the text and puts it back, faster than the program colors it.
    before = #desk.said
    desk:write(id .. "/body", "")
    desk:write(id .. "/body", "# one\n")
    colored(id, before)
  end, { files = { ["g.md"] = "# one\n", ["a.tl"] = "local a = 1\n" } })
end

--- The host keeps the rendered text while the window shows the source. Then it gets only what changed, also if a view is gone.
local function test_the_source_keeps_the_rendered_text()
  Desk.run(function(desk)
    desk:line("home.md", "plumb g.md")
    local id = desk:drawn("g.md", "HELLO").id
    local function sent(from: integer): string
      local out: mut {string} = {}
      for i = from, #desk.said do
        local said = desk.said[i]!
        if said.kind == "html" and said.id == id then
          for _, one in ipairs(said.blocks or {}) do
            out[#out + 1] = one.html
          end
        end
      end
      return table.concat(out, "|")
    end
    desk:press("g.md", "Source")
    desk:text("g.md", "```big")
    local before = #desk.said + 1
    desk:line("home.md", "printf '```big\\nhello\\n```\\n\\none\\n\\nthree\\n' > " .. desk:at("g.md") .. "/body")
    desk:press("g.md", "View")
    desk:drawn("g.md", "three")
    assert(sent(before) == "<p>three</p>\n", sent(before))
    desk:press("g.md", "Source")
    desk:line("home.md", "plumb h.md")
    desk:drawn("h.md", "HI")
    desk:line("home.md", "rm ~/views/big.tl")
    desk:drawn("h.md", 'class="language-big"')
    desk:press("g.md", "View")
    desk:drawn("g.md", 'class="language-big"')
  end, { files = { ["views/big.tl"] = 'local Parts = require("lib.parts")\nreturn function(text: string): Parts.Node\n  return { kind = "text", text = text:upper() }\nend\n', ["g.md"] = "```big\nhello\n```\n\none\n\ntwo\n", ["h.md"] = "```big\nhi\n```\n" } })
end

--- Returns what a diff shows: each heading, and the lines with `{COLOR:` before those of a color and `}` after them.
local function seen(text: string): string
  return (Parts.html(Diff(text)):gsub("<@[%d,]+>", ""):gsub("</?div[^>]*>", ""):gsub('<span class="c%-(%l+)">', "{%1:"):gsub("</span>", "}"):gsub("</?pre>", ""):gsub("</?code>", ""):gsub("</?small>", ""))
end

local function test_a_diff_has_a_heading_for_each_file()
  local function same(text: string, wanted: string)
    local is = seen(text)
    assert(is == wanted, is)
  end
  -- In a hunk, `--- x` is a removed line.
  same("diff --git a/lib/a.tl b/lib/a.tl\nindex 1..2 100644\n--- a/lib/a.tl\n+++ b/lib/a.tl\n@@ -1,3 +1,3 @@ f\n one\n--- two\n+++ 2\n+<3>\n-x\n",
    "<h3>lib/a.tl +2 −2</h3>{comment:@@ -1,3 +1,3 @@ f\n} one\n{removed:--- two\n}{added:+++ 2\n+&lt;3&gt;\n}{removed:-x\n}")
  same("diff --git a/a b/b\nsimilarity index 100%\nrename from a\nrename to b\ndiff --git a/c b/c\nnew file mode 100644\nindex 0..1\n--- /dev/null\n+++ b/c\n@@ -0,0 +1 @@\n+c\n\\ No newline at end of file\n",
    "<h3>b was a</h3>similarity index 100%\nrename from a\nrename to b\n<h3>c new +1</h3>{comment:@@ -0,0 +1 @@\n}{added:+c\n}{comment:\\ No newline at end of file\n}")
  -- Without git, and with a message before it and a signature after it.
  same("Fix it\n---\n\n--- a.txt\t2027-01-01\n+++ b.txt\t2027-01-02\n@@ -1 +1 @@\n-a\n+b\n-- \n2.4\n",
    "Fix it\n---\n\n<h3>b.txt +1 −1</h3>{comment:@@ -1 +1 @@\n}{removed:-a\n}{added:+b\n}-- \n2.4\n")
  -- The message of a second commit, a mode with changed lines, and a copy.
  same("@@@ not\ndiff --git a/s.sh b/s.sh\nold mode 100644\nnew mode 100755\nindex 1..2\n--- a/s.sh\n+++ b/s.sh\n@@ -1 +1,2 @@\n a\n+b\nFrom 2\n\nSay\ndiff --git a/c/a b/c/b\ncopy from c/a\ncopy to c/b\n",
    "@@@ not\n<h3>s.sh mode 100755 +1</h3>{comment:@@ -1 +1,2 @@\n} a\n{added:+b\n}From 2\n\nSay\n<h3>c/b copy of c/a</h3>copy from c/a\ncopy to c/b\n")
  -- The number of lines in a hunk is too small, and a hunk has none.
  same("--- a/x\n+++ b/x\n@@ -1,1 +1,1 @@\n-a\n+b\n\n@@ -5 +7 @@\n-e\n+f\n",
    "<h3>x +2 −2</h3>{comment:@@ -1,1 +1,1 @@\n}{removed:-a\n}{added:+b\n}\n{comment:@@ -5 +7 @@\n}{removed:-e\n}{added:+f\n}")
  same("--- a/x\n+++ b/x\n@@\n-a\n--- b\n@@ f\n+c\n--- a/y\n+++ b/y\n@@\n+d\n",
    "<h3>x +1 −2</h3>{comment:@@\n}{removed:-a\n--- b\n}{comment:@@ f\n}{added:+c\n}<h3>y +1</h3>{comment:@@\n}{added:+d\n}")
  -- The message after a file without changed lines is not about that file.
  same("diff --git a/a b/b\nrename from a\nrename to b\n-- \n2.4\n\nFrom 2\nnew file format\nrename to be clear\n",
    "<h3>b was a</h3>rename from a\nrename to b\n-- \n2.4\n\nFrom 2\nnew file format\nrename to be clear\n")
  same("diff --git a/a b/b\nrename from a\nrename to b\n\nSee:\n@@ -1 +1 @@\n-a\n", "<h3>b was a</h3>rename from a\nrename to b\n\nSee:\n@@ -1 +1 @@\n-a\n")
  -- The place of a name is that of the name alone.
  assert(Parts.html(Diff("--- a/x\n+++ /dev/null\n@@ -1 +0,0 @@\n-a\n")):find("<@7,", 1, true) ~= nil)
  -- A merge has a sign for each old text.
  same("diff --cc l.md\nindex 1,2..3\n--- a/l.md\n+++ b/l.md\n@@@ -1,2 -1,2 +1,2 @@@\n  one\n--- item\n++two\n",
    "<h3>l.md +1 −1</h3>{comment:@@@ -1,2 -1,2 +1,2 @@@\n}  one\n{removed:--- item\n}{added:++two\n}")
  -- Names in quotes, without the folders of git, with a space, and with the ends of lines of Windows.
  same('diff --git "a/\\303\\251 x" "b/\\303\\251 x"\nBinary files differ\ndiff --git c/a.c c/a.c\nBinary files differ\ndiff --git a/q b/r.png b/q b/r.png\nBinary files differ\n',
    "<h3>é x</h3>Binary files differ\n<h3>c/a.c</h3>Binary files differ\n<h3>q b/r.png</h3>Binary files differ\n")
  same("diff --git a/x b/x\r\ndeleted file mode 100644\r\n--- a/x\r\n+++ /dev/null\r\n@@ -1 +0,0 @@\r\n-x\r\n",
    "<h3>x deleted −1</h3>{comment:@@ -1 +0,0 @@\r\n}{removed:-x\r\n}")
  same(" a\n-b\n+c", " a\n{removed:-b\n}{added:+c}")
  same("", "<span>There is no change.}")
end

--- A file `.diff` and a block `diff` show in this way, and `Source` shows the source.
local function test_a_diff_shows_its_colors()
  local patch = "--- a/x\n+++ b/x\n@@ -1 +1 @@\n-one\n+two\n"
  Desk.run(function(desk)
    desk:line("home.md", "plumb x.diff")
    desk:drawn("x.diff", '<span class="c-added">+two')
    desk:press("x.diff", "Source")
    desk:text("x.diff", "+++ b/x")
    desk:line("home.md", "plumb d.md")
    desk:drawn("d.md", '<span class="c-removed">-one')
  end, { files = { ["x.diff"] = patch, ["d.md"] = "```diff\n-one\n+two\n```\n" } })
end
