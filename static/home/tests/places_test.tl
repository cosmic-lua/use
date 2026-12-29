--- The places in the source of the words that a rendered text shows (lib/places.tl).

local Form = require("views.form")
local Lines = require("lib.lines")
local Meter = require("views.meter")
local Parts = require("lib.parts")
local Shown = require("lib.shown")
local Steps = require("views.steps")
local Test = require("cosmic.test")
local Todo = require("views.todo")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

local VIEWS <const>: {string: Parts.View} = { form = Form, meter = Meter, steps = Steps, todo = Todo }

local function same<T>(is: T, wanted: T)
  assert(is == wanted, tostring(is) .. " is not " .. tostring(wanted))
end

--- Returns the text of `html`, as a host shows it.
local function plain(html: string): string
  return (html:gsub("%b<>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&#39;", "'"):gsub("&amp;", "&"))
end

--- Returns the elements at the top of `html`.
local function elements(html: string): {string}
  local out: mut {string} = {}
  local depth, start, from = 0, 1, 1
  while true do
    local open, close, ends, name, last = html:find("<(/?)(%w+)[^<]-(/?)>", from)
    if open == nil or close == nil then break end
    if ends == "/" then
      depth = depth - 1
    else
      if depth == 0 then start = open end
      if last ~= "/" and name ~= "br" and name ~= "hr" and name ~= "img" and name ~= "input" then
        depth = depth + 1
      end
    end
    if depth == 0 then out[#out + 1] = html:sub(start, close) end
    from = close + 1
  end
  return out
end

--- Returns the part of `text` from the unit `from`, `long` units long.
local function part(text: string, from: integer, long: integer): string
  return text:sub(Lines.byte(text, from) + 1, Lines.byte(text, from + long))
end

--- Renders `text`, checks that each run has the same words in the source, and returns the words of the runs, each after its place, with `|` between them.
local function runs(text: string): string
  local page = Shown.page(text, function(name: string, its: string): string?
    local view = VIEWS[name]
    return if view ~= nil then '<form class="block">' .. Parts.html(view(its)) .. "</form>" else nil end
  end, function(address: string): string, string
    if address == "none.png" then return "", "" end
    return "/" .. address, "1"
  end)
  assert(page.html:find("<@", 1, true) == nil, page.html)
  local all, last = elements(page.html), 0
  same(#all, #page.places)
  local out: mut {string} = {}
  for i, its in ipairs(page.places) do
    local shown, here, there, rest = plain(all[i]!), 0, 0, ""
    for n = 1, #its, 3 do
      rest = rest .. part(shown, here, its[n]!)
      here, there = here + its[n]!, there + its[n + 1]!
      local long = its[n + 2]!
      assert(there >= last, "the runs rise")
      if long < 0 then
        out[#out + 1] = tostring(there) .. ":" .. part(text, there, -long)
        there = there - long
      else
        local words, source = part(shown, here, long), part(text, there, long)
        same((words:gsub("%s", " ")), (source:gsub("%s", " "):gsub("%z", "\u{FFFD}")))
        out[#out + 1] = tostring(there) .. ":" .. words
        here, there = here + long, there + long
      end
      last = there
    end
    rest = rest .. part(shown, here, #shown)
    -- Only a view and a link without words show other words than those of the source.
    assert(rest:find("[%w\128-\255]") == nil or text:find("](", 1, true) ~= nil or text:find("```", 1, true) ~= nil, rest .. " has no place in " .. text)
  end
  return table.concat(out, "|")
end

local function test_words_have_their_places()
  same(runs("# One *two*\n\nSome **bold** & a.md:3\nwords\n"), "2:One |7:two|13:Some |20:bold|26: & a.md:3\nwords")
  -- Words that Markdown changes, and those of a link.
  same(runs("a \\*b\\* `c  d` [e *f*](g.md)"), "0:a |3:*b|6:* |9:c  d|14: |16:e |19:f")
  -- An address that has a sign in it is one link.
  assert(Shown.page("see a\\_b.md:5 now").html:find('>a_b.md:5</a>', 1, true) ~= nil)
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
  same(runs("a ![b](c.png) d\n\n![e](none.png) `![b](c.png)` ![](<c.png>)"), "0:a |2:![b](c.png)|13: d|19:e|31: |33:![b](c.png)|45: |46:![](<c.png>)")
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

local function test_any_text_keeps_its_letters()
  local SIGNS <const> = { "a", "b1", " ", " ", "\n", "\n\n", "*", "**", "`", "```", "```todo\n", "- ", "1. ", "> ", "#", "# ", "|", "|-|\n", "\t", "    ", "\\", "[", "](", ")", "!", "&", "<", "é", "😀", "~~", "<details>\n", "<summary>", "</summary>", "</details>\n", "a.md:5", "2026-12-29T10:00:00Z", "\r\n", "\0" }
  local seed = 7
  for _ = 1, 3000 do
    local out: mut {string} = {}
    for i = 1, 24 do
      seed = (seed * 1103515245 + 12345) % 2147483648
      out[i] = SIGNS[(seed >> 16) % #SIGNS + 1]!
    end
    local _ = runs(table.concat(out))
  end
end
