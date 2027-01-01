--- Sections of Markdown that a person collapses at their headings (lib/sections.tl).

local Desk = require("tests.desk")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Sections = require("lib.sections")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/touch", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local TEXT <const> = "# Plan\n\nBegin.\n\n## One\n\nfirst words\n\n### Deep\n\ndeep words\n\n## Two\n\nsecond\n\n## Three\n\nlast words\n"

--- Returns `text` without what the closed ones of `sections` hide. The texts here have only one byte for each letter.
local function shown(text: string, sections: {Host.Section}): string
  local out, past = "", 0
  for _, one in ipairs(sections) do
    if one.closed and one.at >= past then
      out, past = out .. text:sub(past + 1, one.from), one.to
    end
  end
  return out .. text:sub(past + 1)
end

--- Returns the first byte of `words` in `text`.
local function at(text: string, words: string): integer
  return (assert(text:find(words, 1, true)))
end

--- Collapses the heading `title` of `text`, changes the text to `now`, and checks what then shows.
local function after(text: string, title: string, now: string, wanted: string)
  local its = Sections.new(text, {})
  its:turn(at(text, title), false)
  its:follow(now)
  local got = shown(now, its:for_page())
  assert(got == wanted, now .. "\nshows: " .. got .. "\nwanted: " .. wanted)
end

local function test_a_closed_section_follows_its_heading()
  local A <const> = "# A\n\n## B\n\nbee\n\n## C\n\nsea\n"
  after(A, "## B", A, "# A\n\n## B\n## C\n\nsea\n")
  after(A, "## B", "new\n\n" .. A, "new\n\n# A\n\n## B\n## C\n\nsea\n")
  after(A, "## B", (A:gsub("## B", "### B b")), "# A\n\n### B b\n## C\n\nsea\n")
  after(A, "## B", (A:gsub("bee", "bee and bee")), "# A\n\n## B\n## C\n\nsea\n")
  -- A new section before the heading, and after it, has the same `##`.
  after(A, "## B", (A:gsub("## B", "## New\n\nwords\n\n## B")), "# A\n\n## New\n\nwords\n\n## B\n## C\n\nsea\n")
  after(A, "## B", (A:gsub("## C", "## New\n\nwords\n\n## C")), "# A\n\n## B\n## New\n\nwords\n\n## C\n\nsea\n")
  after("## X\n\nx\n\n" .. A, "## B", A, "# A\n\n## B\n## C\n\nsea\n")
  after(A, "## B", (A:gsub("## B", "B")), (A:gsub("## B", "B")))
  -- The last section, with and without a line break after it.
  after(A, "## C", A, "# A\n\n## B\n\nbee\n\n## C\n")
  after("# A\nz\n## B\nlast", "## B", "# A\nz\n## B\nlast", "# A\nz\n## B")
  -- A heading under a line, and `#` in code, which is none.
  after("B\n---\nbee\n\n```\n## no\n```\n\nC\n---\nsea\n", "B", "B\n---\nbee\n\n```\n## no\n```\n\nC\n---\nsea\n", "B\n---\nC\n---\nsea\n")
end

local function test_positions_are_in_units_of_utf_16()
  local its = Sections.new("é 😀\n\n# ü\n\nü\n\n# b\nx", {})
  local got = its:for_page()
  assert(#got == 2 and got[1]!.at == 6 and got[1]!.from == 9 and got[1]!.to == 13 and got[2]!.at == 14 and got[2]!.from == 17 and got[2]!.to == 19, tostring(#got) .. " sections")
end

--- Waits until the window `name` shows `wanted`.
local function shows(desk: Desk, name: string, wanted: string)
  desk:wait(name .. " shows " .. wanted, function(): true?
    local part = desk:window(name)
    return if shown(part.body, part.sections) == wanted then true else nil end
  end)
end

--- Clicks on the sign of the heading `title`, with Option if `all`.
local function click(desk: Desk, name: string, title: string, all?: boolean)
  local body = desk:text(name, title).body
  desk:ctl(name, "fold " .. tostring(at(body, title) - 1) .. (if all == true then " all" else "" end))
end

local function test_sections_collapse()
  Desk.run(function(desk)
    desk:line("home.md", "plumb p.md")
    desk:drawn("p.md", "<h2>Three")
    click(desk, "p.md", "## One")
    local SHORT <const> = "# Plan\n\nBegin.\n\n## One\n## Two\n\nsecond\n\n## Three\n\nlast words\n"
    shows(desk, "p.md", SHORT)
    -- It stays so after a change of the text, in the source, and after a start.
    desk:line("home.md", "printf '%s\\n' 'edit ,s/Begin/Starting/' > " .. desk:at("p.md") .. "/ctl")
    shows(desk, "p.md", (SHORT:gsub("Begin", "Starting")))
    desk:press("p.md", "Put")
    desk:press("p.md", "Source")
    shows(desk, "p.md", (SHORT:gsub("Begin", "Starting")))
    local again = Desk.again(desk)
    shows(again, "p.md", (SHORT:gsub("Begin", "Starting")))
    -- Also if the window closes and opens again.
    again:press("p.md", "Del")
    again:line("home.md", "plumb p.md")
    shows(again, "p.md", (SHORT:gsub("Begin", "Starting")))
    -- With Option, all sections of the level.
    click(again, "p.md", "## Two", true)
    shows(again, "p.md", "# Plan\n\nStarting.\n\n## One\n## Two\n## Three\n")
    click(again, "p.md", "## Two", true)
    shows(again, "p.md", (TEXT:gsub("Begin", "Starting")))
    -- What a search or an address shows opens its section.
    click(again, "p.md", "# Plan")
    shows(again, "p.md", "# Plan\n")
    again:line("home.md", "plumb p.md:11")
    again:selected("p.md", "deep words")
    shows(again, "p.md", (TEXT:gsub("Begin", "Starting")))
    -- So does `Back` to a selection there.
    click(again, "p.md", "## One")
    local start = at(again:window("p.md").body, "deep words") - 1
    local from: {string: Json.Value} = { id = again:window("p.md").id, name = "p.md", held = { text = "deep", start = start, ["end"] = start + 4 }, top = 0 }
    again:ctl("page", "jumped " .. assert(Json.encode({ from = from, to = { id = again:window("home.md").id, name = "home.md", top = 0 } })))
    again:ctl("page", "back")
    shows(again, "p.md", (TEXT:gsub("Begin", "Starting")))
    click(again, "p.md", "## One")
    again:ctl("p.md", "reveal " .. tostring(at(again:window("p.md").body, "deep words")))
    shows(again, "p.md", (TEXT:gsub("Begin", "Starting")))
    again:close()
  end, { files = { ["p.md"] = TEXT } })
end

--- The cursor is never in a closed section: Enter at the end of its heading opens it, and other words in the heading do not.
local function test_typing_at_a_closed_section()
  Desk.run(function(desk)
    desk:line("home.md", "plumb p.md")
    desk:press("p.md", "Source")
    click(desk, "p.md", "## Two")
    local function typed(text: string, cursor: integer)
      desk:type("p.md", text, nil, nil, cursor)
    end
    local more = TEXT:gsub("## Two", "## Two more")
    typed(more, at(more, " more") + 4)
    shows(desk, "p.md", (more:gsub("\nsecond\n\n", "", 1):gsub("## Two more\n\n", "## Two more\n")))
    local broken = more:gsub("## Two more", "## Two more\n")
    typed(broken, at(broken, "## Two more") + 11)
    shows(desk, "p.md", broken)
    -- Without its `##`, the heading after a closed section is a part of it.
    click(desk, "p.md", "## Two more")
    local joined = broken:gsub("## Three", "x## Three")
    typed(joined, at(joined, "x## Three"))
    shows(desk, "p.md", joined)
    -- Delete at the end of a closed heading takes a line break of the section, so that opens too.
    click(desk, "p.md", "## One")
    local fewer = joined:gsub("deep words\n\n", "deep words\n")
    typed(fewer, at(fewer, "## Two") - 1)
    shows(desk, "p.md", fewer)
    -- What a program adds at the end belongs to the last section, which opens to show it.
    click(desk, "p.md", "## Two more")
    desk:line("home.md", "printf 'more\\n\\n## Four\\n\\nz\\n' >> " .. desk:at("p.md") .. "/body")
    shows(desk, "p.md", fewer .. "more\n\n## Four\n\nz\n")
    -- Another file in the same window has its own sections.
    click(desk, "p.md", "# Plan")
    desk:line("p.md", "")
    desk:put("q.md", TEXT)
    desk:line("home.md", "cd " .. desk:at("p.md") .. "; echo name q.md > ctl; echo press Get > ctl")
    desk:drawn("q.md", "<h2>Three")
    shows(desk, "q.md", TEXT)
  end, { files = { ["p.md"] = TEXT } })
end
