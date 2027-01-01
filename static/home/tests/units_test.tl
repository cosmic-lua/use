--- What clicks, drags and `More` select in a text, in code and in data.

local Desk = require("tests.desk")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

local TEXT <const> = "# One\n\nThe file all_of/it.x is here, e.g. for you (see the last part). A second one, with `two words`. Third.\n\n- first item. More of it.\n  - nested one\n- second\n\n```lua\nlocal x = f(a, 1)\nreturn x\n```\n\n## Two\n\nEnd here.\n"
local CODE <const> = "--- Adds one.\nlocal function add(a: integer): integer\n  local x = 1\n  if a > 1 then\n    x = Foo.bar(a, {1, 2})\n  end\n\n  return x\nend\n\nreturn add\n"
local DATA <const> = '{\n  "name": "a b",\n  "deps": {"x": [1, 2], "y": null}\n}\n'

--- Returns what `times` clicks at `at` select in the window `name`.
local function clicked(desk: Desk, name: string, at: string, times: integer): string
  desk:click(name, at, times)
  return desk:held(name)
end

--- Checks the selection after one, two and more clicks. `wanted` begins with that of two clicks.
local function clicks(desk: Desk, name: string, at: string, wanted: {string})
  for i, one in ipairs(wanted) do
    local is = clicked(desk, name, at, i + 1)
    assert(is == one, string.format("%d clicks at %q in %s select %q and not %q", i + 1, at, name, is, one))
  end
end

local function test_clicks_select_words_sentences_and_paragraphs()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.md")
    desk:window("a.md")
    clicks(desk, "a.md", "all_of", { "all_of/it.x", "The file all_of/it.x is here, e.g. for you (see the last part).", "The file all_of/it.x is here, e.g. for you (see the last part). A second one, with `two words`. Third." })
    assert(clicked(desk, "a.md", "all_of", 5):find("End here.", 1, true) ~= nil, desk:held("a.md"))
    clicks(desk, "a.md", "second one", { "second", "A second one, with `two words`." })
    clicks(desk, "a.md", "(see", { "see the last part" })
    clicks(desk, "a.md", "More of", { "More", "More of it.", "first item. More of it." })
    clicks(desk, "a.md", "x = f", { "x", "local x = f(a, 1)", "local x = f(a, 1)\nreturn x" })
  end, { files = { ["a.md"] = TEXT } })
end

local function test_more_and_less_change_the_selection()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.md")
    desk:click("a.md", "two words", 2)
    local seen: mut {string} = { desk:held("a.md") }
    for _, way in ipairs({ "more", "more", "more", "less", "less", "less" }) do
      local held = assert(desk:window("a.md").held)
      desk:ctl("a.md", if way == "less" then way else "more " .. tostring(held["start"]) .. " " .. tostring(held["end"]) end)
      seen[#seen + 1] = desk:held("a.md"):sub(1, 14)
    end
    local all = table.concat(seen, "|")
    assert(all == "two|two words|A second one, |The file all_o|A second one, |two words|two", all)
  end, { files = { ["a.md"] = TEXT } })
end

local function test_a_drag_after_two_clicks_takes_whole_words()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.md")
    desk:click("a.md", "second one", 2, "all_of")
    local held = desk:held("a.md")
    assert(held:sub(1, 11) == "all_of/it.x" and held:sub(-8) == "A second", held)
  end, { files = { ["a.md"] = TEXT } })
end

--- A list between two paragraphs, where some paragraphs have only one sentence.
local LIST <const> = "# Top\n\nBefore it. Also this.\n\n## Part\n\nThese help:\n\n- Aa one. Aa two.\n- Bb one.\n  - Cc in it.\n- Dd one.\n\nEe is one sentence.\n\nFf one. Ff two.\n"

local function test_a_drag_adds_text_only_on_its_side()
  Desk.run(function(desk)
    desk:line("home.md", "plumb l.md")
    desk:window("l.md")
    local from = desk:place("l.md", "Aa one")
    --- Drags from `from` to `to` after `times` clicks, and checks the selection.
    local function drags(to: integer, times: integer, wanted: string)
      desk:ctl("l.md", "select " .. tostring(from) .. " " .. tostring(times) .. " " .. tostring(to))
      assert(desk:held("l.md") == wanted, tostring(times) .. " clicks to " .. tostring(to) .. ": " .. desk:held("l.md"))
    end
    local item, whole = "Aa one. Aa two.", "Aa one. Aa two.\n- Bb one.\n  - Cc in it.\n- Dd one."
    drags(desk:place("l.md", "Bb one"), 4, item .. "\n- Bb one.")
    drags(desk:place("l.md", "Cc in"), 4, item .. "\n- Bb one.\n  - Cc in it.")
    drags(desk:place("l.md", "Dd one"), 4, whole)
    -- The empty line after the list belongs to no paragraph.
    drags(desk:place("l.md", "\n\nEe is") + 1, 4, whole)
    drags(desk:place("l.md", "Ee is"), 4, whole .. "\n\nEe is one sentence.")
    drags(desk:place("l.md", "Ff two"), 4, whole .. "\n\nEe is one sentence.\n\nFf one. Ff two.")
    drags(desk:place("l.md", "Ff two"), 3, "Aa one." .. whole:sub(8) .. "\n\nEe is one sentence.\n\nFf one. Ff two.")
    drags(desk:place("l.md", "Ff two"), 2, whole .. "\n\nEe is one sentence.\n\nFf one. Ff")
    -- The drag turns back, and goes on above its start.
    drags(desk:place("l.md", "Bb one"), 4, item .. "\n- Bb one.")
    drags(from, 4, item)
    drags(desk:place("l.md", "help"), 4, "These help:\n\n- " .. item)
    drags(desk:place("l.md", "help"), 3, "These help:\n\n- Aa one.")
    drags(desk:place("l.md", "help"), 2, "help:\n\n- Aa")
    drags(desk:place("l.md", "\n\n## Part") + 1, 4, "## Part\n\nThese help:\n\n- " .. item)
    drags(desk:place("l.md", "Also"), 4, "Before it. Also this.\n\n## Part\n\nThese help:\n\n- " .. item)
    -- With Option, one click selects a paragraph, also one of a single sentence. Four clicks go on to the section there.
    desk:ctl("l.md", "select " .. tostring(desk:place("l.md", "Ee is")) .. " 4 only")
    assert(desk:held("l.md") == "Ee is one sentence.", desk:held("l.md"))
    desk:click("l.md", "Ee is", 4)
    assert(desk:held("l.md"):sub(1, 7) == "## Part", desk:held("l.md"))
    -- A click with Shift follows the same rule.
    desk:click("l.md", "Aa one", 4)
    desk:ctl("l.md", "reach " .. tostring(desk:place("l.md", "Dd one")))
    assert(desk:held("l.md") == whole, desk:held("l.md"))
  end, { files = { ["l.md"] = LIST } })
end

local function test_taps_on_the_selection_select_more()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    --- Taps at `at`, and checks the selection.
    local function tap(at: string, wanted: string)
      desk:ctl("s.md", "tap " .. tostring(desk:place("s.md", at)))
      assert(desk:held("s.md") == wanted, at .. ": " .. desk:held("s.md"))
    end
    desk:select("s.md", "")
    tap("Two", "Two")
    tap("Two", "Two (or b).")
    tap("One", "One")
    tap("One", "One a.")
    tap("a.", "One a. Two (or b). Three c.")
    tap("Three", "One a. Two (or b). Three c.\n\nFive e. Six f.")
    tap("Three", "")
    -- A selection by the handles need not be a unit.
    desk:select("s.md", "wo (o")
    tap("wo", "Two (or b).")
    desk:select("s.md", "or")
    tap("or", "Two (or b).")
  end, { files = { ["s.md"] = "One a. Two (or b). Three c.\n\nFive e. Six f.\n" } })
end

local function test_a_click_with_shift_takes_whole_units()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    --- Clicks with Shift at `at`, and checks the selection.
    local function reach(at: string, wanted: string)
      desk:ctl("s.md", "reach " .. tostring(desk:place("s.md", at)))
      assert(desk:held("s.md") == wanted, at .. ": " .. desk:held("s.md"))
    end
    desk:click("s.md", "Two", 3)
    reach("Four", "Two b. Three c. Four d.")
    reach("Three", "Two b. Three c.")
    reach("One", "One a. Two b.")
    reach("Six", "Two b. Three c. Four d.\n\nFive e. Six f.")
    desk:click("s.md", "Two", 2)
    reach("Three", "Two b. Three")
  end, { files = { ["s.md"] = "One a. Two b. Three c. Four d.\n\nFive e. Six f.\n" } })
end

local function test_clicks_select_parts_of_code_and_data()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.tl")
    desk:window("a.tl")
    clicks(desk, "a.tl", "bar", { "bar", "x = Foo.bar(a, {1, 2})", "if a > 1 then\n    x = Foo.bar(a, {1, 2})\n  end" })
    assert(clicked(desk, "a.tl", "function", 4) == CODE:sub(CODE:find("local f", 1, true) or 0, (CODE:find("\n\nreturn add", 1, true) or 0) - 1), desk:held("a.tl"))
    clicks(desk, "a.tl", "{1", { "1, 2" })
    desk:line("home.md", "plumb a.json")
    desk:window("a.json")
    clicks(desk, "a.json", "a b", { "a", '"name": "a b"' })
    clicks(desk, "a.json", "[1", { "1, 2" })
    assert(clicked(desk, "a.json", "null", 3) == '"y": null', desk:held("a.json"))
  end, { files = { ["a.tl"] = CODE, ["a.json"] = DATA } })
end
