--- The places in the source of the words that a rendered text shows (lib/places.tl).

local Form = require("views.form")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Meter = require("views.meter")
local Parts = require("lib.parts")
local Shown = require("lib.shown")
local Steps = require("views.steps")
local Test = require("cosmic.test")
local Todo = require("views.todo")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local VIEWS <const>: {string: Parts.View} = { form = Form, meter = Meter, steps = Steps, todo = Todo }

local function same<T>(is: T, wanted: T)
  assert(is == wanted, tostring(is) .. " is not " .. tostring(wanted))
end

--- Returns the text of `html`, as a host shows it.
local function plain(html: string): string
  return (html:gsub("<img[^>]*>", "\u{FFFC}"):gsub("%b<>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&#39;", "'"):gsub("&amp;", "&"))
end

--- Returns the part of `text` from the unit `from`, `long` units long.
local function part(text: string, from: integer, long: integer): string
  return text:sub(Lines.byte(text, from) + 1, Lines.byte(text, from + long))
end

--- Markup at the end of a text that grows is not complete yet. A block is, as soon as its last line is there.
local function test_the_end_of_a_growing_text()
  for text, wanted in pairs({ ["Look:\n\n```\nls\n```"] = "Look:\n\n```\nls\n```", ["Look:\n\n```lua\nx = 1"] = "Look:\n\n```lua\nx = 1", ["a\n\n#"] = "a\n\n", ["a `b"] = "a `b`", ["a `"] = "a " }) do
    same(Shown.settled(text), wanted)
  end
end

local WAYS <const>: Shown.Ways = {
  views = { form = true, meter = true, steps = true, todo = true },
  view = function(name: string, its: string): string
    return '<form class="block">' .. Parts.html(VIEWS[name]!(its)) .. "</form>"
  end,
  image = function(address: string): Shown.Image?
    return if address ~= "none.png" then { path = "/" .. address, stamp = "1" } else nil end
  end,
}

--- Checks that each run of `page` has the same words in its source `text`, and returns the words of the runs, each after its place, with `|` between them.
local function runs_of(page: Shown.Page, text: string): string
  local change = assert(Shown.change(page))
  local out: mut {string} = {}
  local start, last = change.ahead, 0
  for _, block in ipairs(change.blocks) do
    assert(block.html:find("<@", 1, true) == nil, block.html)
    local its, shown, here, there, rest = block.places, plain(block.html), 0, start, ""
    for n = 1, #its, 4 do
      rest = rest .. part(shown, here, its[n]!)
      here, there = here + its[n]!, there + its[n + 1]!
      local long, whole = its[n + 2]!, its[n + 3]!
      assert(there >= last and long > 0, "the runs rise")
      local words = part(shown, here, long)
      if whole > 0 then
        out[#out + 1] = tostring(there) .. "=" .. part(text, there, whole)
        there = there + whole
      else
        same((words:gsub("%s", " ")), (part(text, there, long):gsub("%s", " "):gsub("%z", "\u{FFFD}")))
        out[#out + 1] = tostring(there) .. ":" .. words
        there = there + long
      end
      here, last = here + long, there
    end
    rest = rest .. part(shown, here, #shown)
    start = start + block.size
    assert(last <= start, "the places are in the block")
    -- Only a view and a link without words show other words than those of the source.
    assert(rest:find("[%w\128-\255]") == nil or text:find("](", 1, true) ~= nil or text:find("```", 1, true) ~= nil, rest .. " has no place in " .. text)
  end
  if #change.blocks > 0 then same(start, Lines.units(text, #text)) end
  return table.concat(out, "|")
end

local function runs(text: string): string return runs_of(Shown.page(text, WAYS), text) end

local function test_words_have_their_places()
  same(runs("# One *two*\n\nSome **bold** & a.md:3\nwords\n"), "2:One |7:two|13:Some |20:bold|26: & a.md:3\nwords")
  -- Words that Markdown changes, and those of a link.
  same(runs("a \\*b\\* `c  d` [e *f*](g.md)"), "0:a |3:*b|6:* |9:c  d|14: |16:e |19:f")
  -- An address that has a sign in it is one link.
  assert(Shown.html("see a\\_b.md:5 now"):find('>a_b.md:5</a>', 1, true) ~= nil)
  same(runs("see a\\_b.md:5 now"), "0:see a|6:_b.md:5 now")
end

local function test_the_same_words_twice_have_two_places()
  -- The address of a link has the words that follow it.
  same(runs("[one](two.md) two\n\ntwo\n"), "1:one|13: two|19:two")
  same(runs("x\n\n- a\n- a\n  - a\n\n> a\n> a\n"), "0:x|5:a|9:a|15:a|20:a\n|24:a")
end

local function test_a_time_and_other_letters()
  same(runs("Ä😀 **é** 2026-12-29T10:00:00Z x"), "0:Ä😀 |6:é|9: 2026-12-29T10:00:00Z x")
end

local function test_code_has_its_places()
  same(runs("```lua\nlocal a = 1 -- a\nlocal a = \"<\"\n```\n"), '7:local a = 1 -- a\nlocal a = "<"\n')
  same(runs("a\n\n    b\n    b\n"), "0:a|7:b\n|13:b")
  same(runs("> ```\n> b\n> b\n> ```\n"), "8:b\n|12:b\n")
end

local function test_a_table_has_its_places()
  same(runs("| a | b |\n| :- | - |\n| b | `a\\|a` |\n| | b |\n"), "2:a|6:b|23:b|28:a|30:|a|40:b")
end

local function test_an_image_has_its_place()
  same(runs("a ![b](c.png) d\n\n![e](none.png) `![b](c.png)` ![](<c.png>)"), "0:a |2=![b](c.png)|13: d|19:e|31: |33:![b](c.png)|45: |46=![](<c.png>)")
end

local function test_views_give_places()
  same(runs("go\n\n```form\ngo: go\n on: [ ]\nway: (x) go ( ) way\nway\n```\n\ngo"), "0:go|12:go|20:on|28:way|37:go|44:way|48:way|57:go")
  same(runs("```meter\nup 1/4\nup 40%\nup\n```"), "9:up|12:1/4|16:up|19:40%|23:up")
  same(runs("```todo\n[x] a **b**\n- a\n```"), "12:a |16:b|22:a")
  same(runs("```steps\n\nread `a`\n```"), "10:read |16:a")
  -- The line of several steps is not from the source, but each step is.
  same(runs("```steps\nread a\nread b\n```"), "9:read a|16:read b")
  same(runs("> ```form\n> a: b\n> ```"), "12:a")
end

local function test_letters_that_stand_for_others()
  same(runs("<details>\n<summary>a &lt; b</summary>\n\n`c`\n</details>"), "19:a |21=&lt;|25: b|40:c")
end

local function test_a_view_of_a_whole_text()
  local text = "go: go\n"
  local page = Shown.entire("<form>" .. Parts.html(Form(text)) .. "</form>", text)
  same(runs_of(page, text), "0:go")
  -- A page of the same text without the view has nothing of it.
  same(assert(Shown.change(Shown.page(text, nil, page), page)).blocks[1]!.html, "<p>go: go</p>\n")
end

--- Returns the change as `FROM-GONE: HTML|...`, or "nothing".
local function change(text: string, before: string): string
  local its = Shown.change(Shown.page(text, WAYS, Shown.page(before, WAYS)), Shown.page(before, WAYS))
  if its == nil then return "nothing" end
  local out: mut {string} = {}
  for i, block in ipairs(its.blocks) do
    out[i] = plain(block.html):gsub("%s+$", "")
  end
  return tostring(its.from) .. "-" .. tostring(its.gone) .. ": " .. table.concat(out, "|")
end

local function test_only_changed_blocks_are_sent()
  same(change("a\n\nb\n\nc", "a\n\nb\n\nc"), "nothing")
  same(change("a\n\nbb\n\nc", "a\n\nb\n\nc"), "2-1: bb")
  same(change("a\n\nb\n\nc\n\nd", "a\n\nb\n\nc"), "3-1: c|d")
  same(change("a\n\nc", "a\n\nb\n\nc"), "2-1: ")
  -- The first block has the same source, but another place.
  same(change("\na\n\nb", "a\n\nb"), "3-0: ")
  -- A block with an image or a view is drawn again, and sent only if it looks different.
  same(change("![a](b.png)\n\n```meter\nup 1/4\n```\n\nd", "![a](b.png)\n\n```meter\nup 1/4\n```\n\nc"), "3-1: d")
  same(change("", "a"), "1-1: ")
end

local function test_any_text_keeps_its_letters()
  local SIGNS <const> = { "a", "b1", " ", " ", "\n", "\n\n", "*", "**", "`", "```", "```todo\n", "- ", "1. ", "> ", "#", "# ", "|", "|-|\n", "\t", "    ", "\\", "[", "](", ")", "!", "&", "<", "é", "😀", "~~", "<details>\n", "<summary>", "</summary>", "</details>\n", "a.md:5", "2026-12-29T10:00:00Z", "\r\n", "\0" }
  local seed = 7
  local shows: mut {Host.Block} = {}
  local page: Shown.Page?
  for _ = 1, 3000 do
    local out: mut {string} = {}
    for i = 1, 24 do
      seed = (seed * 1103515245 + 12345) % 2147483648
      out[i] = SIGNS[(seed >> 16) % #SIGNS + 1]!
    end
    local text = table.concat(out)
    local _ = runs(text)
    -- What a host has after the changes is the page.
    local now = Shown.page(text, WAYS, page)
    local its = Shown.change(now, page)
    if its ~= nil then
      local after: mut {Host.Block} = {}
      for n = 1, its.from - 1 do
        after[n] = shows[n]!
      end
      for _, block in ipairs(its.blocks) do
        after[#after + 1] = block
      end
      for n = its.from + (its.gone or #shows), #shows do
        after[#after + 1] = shows[n]!
      end
      shows = after
    end
    page = now
    same(assert(Json.encode_any(Json.array(shows))), assert(Json.encode_any(Json.array(assert(Shown.change(now)).blocks))))
  end
end
