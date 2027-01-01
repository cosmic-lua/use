--- The ranges of the marked texts of a window (lib/marked.tl).

local Desk = require("tests.desk")
local Marked = require("lib.marked")
local Shown = require("lib.shown")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Returns the words of the ranges for `marks` in `body`, each after its place, with `|` between them.
local function of(marks: string, body: string, rendered?: boolean): string
  local out: mut {string} = {}
  for n, one in ipairs(Marked.places(marks, {}, body, if rendered == true then Shown.page(body).read else nil end)) do
    out[n] = tostring(one.from) .. ":" .. body:sub(one.from + 1, one.to)
  end
  return table.concat(out, "|")
end

local function same(is: string, wanted: string) assert(is == wanted, is .. " is not " .. wanted) end

local function test_a_mark_is_found()
  same(of("", "one"), "")
  same(of("\n\n", "one"), "")
  same(of("one\n\n\n#8,#11 one\n\nnone", "one two one"), "0:one|8:one")
  -- The words went to another place.
  same(of("#8,#11 one", "one, two, one"), "10:one")
  same(of("#1,#4 one", "one, two, one"), "0:one")
  same(of("#0,#99 one two", "one, two, one"), "0:one, two")
  -- Signs have no letters to look for, but can have a place.
  same(of("#3,#5 ++\n\n++", "one++"), "3:++|3:++")
  same(of("->\n", "a -> b"), "2:->")
  same(of("#3,#5 ++", "one, ++"), "5:++")
  same(of("#9,#11 ++", "++ .... ++ ............ ++"), "8:++")
  same(of("->", "[x](a->b) c -> d", true), "12:->")
end

local function test_a_mark_has_the_words_of_the_source_or_of_the_page()
  local text = "See **two** [cups](cups.md) of a.md:3\n\n- cups\n"
  same(of("two cups of", text), "")
  same(of("two cups of", text, true), "6:two** [cups](cups.md) of")
  same(of("two** [cups](cups.md)", text, true), "")
  same(of("#4,#27 two** [cups](cups.md)", text, true), "4:**two** [cups](cups.md)")
  -- An address that the page does not show has no mark.
  same(of("#0,#0 cups\n\n#19,#23 cups\n\n#60,#62 cups", text, true), "13:cups|13:cups|41:cups")
end

local function test_ranges_are_in_units()
  local its = Marked.places("two", { { from = 7, past = 8 }, { from = 1, past = 3 } }, "é😀two")
  assert(#its == 3 and its[1]!.from == 3 and its[1]!.to == 6 and its[3]!.from == 0 and its[3]!.to == 1)
end

local function test_a_raw_window_shows_more()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:drawn("s.md", "word")
    desk:write(desk:window("s.md").id .. "/marks", "x.md\n\nword")
    local function count(n: integer)
      desk:wait(tostring(n) .. " marks", function(): true?
        return if #desk:window("s.md").marked == n then true else nil end
      end)
    end
    count(1)
    desk:ctl("s.md", "source")
    count(2)
    -- A page that loads again gets them again.
    local before = #desk.said
    desk:write("page/again", "")
    desk:heard("marks", function(said): boolean return #(said.marked or {}) == 2 end, before)
  end, { files = { ["s.md"] = "a [b](x.md) c word" } })
end

local function test_a_mark_follows_its_words()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.txt")
    local id = desk:window("s.txt").id
    desk:write(id .. "/marks", "cups")
    local function at(from: integer)
      desk:wait("the mark at " .. tostring(from), function(): true?
        local its = desk:window("s.txt").marked[1]
        return if its ~= nil and its.from == from and its.to == from + 4 then true else nil end
      end)
    end
    at(4)
    desk:write(id .. "/body", "Now two cups")
    at(8)
    desk:write(id .. "/body", "none")
    desk:wait("no mark", function(): true?
      return if #desk:window("s.txt").marked == 0 then true else nil end
    end)
    desk:write(id .. "/body", "cups")
    at(0)
  end, { files = { ["s.txt"] = "two cups" } })
end
