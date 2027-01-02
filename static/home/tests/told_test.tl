--- The text of a window from the log of a conversation (lib/told.tl).

local Json = require("cosmic.json")
local Told = require("lib.told")

--- Adds lines to `told`, each `{ second, kind, fields }`, and checks the text.
local function takes(told: Told.Told, lines: {{Json.Value}})
  for _, one in ipairs(lines) do
    local fields: mut {string: Json.Value} = { at = ("2026-12-31T19:29:%02d.100Z"):format(Json.integer_of(one[1])!), kind = one[2]! }
    for name, value in pairs(Json.object_of(one[3]) or {}) do
      fields[name] = value
    end
    told:take(assert(Json.encode(fields)))
  end
end

local function shows(told: Told.Told, want: string)
  assert(told:text() == want, told:text())
end

local function call(id: string, title: string): Json.Value
  return { id = id, name = "run", input = { title = title, code = "x" } }
end
local function result(id: string, text: string, is_error?: boolean): Json.Value
  return { id = id, text = text, is_error = is_error == true }
end

local function test_actions_are_one_line_that_opens()
  local told = Told.new()
  takes(told, { { 0, "ask", { text = "What is\nhere?" } }, { 1, "reply", { text = "Let me " } }, { 1, "reply", { text = "look." } } })
  shows(told, "> What is\n> here?\n\nLet me look.")
  local top = "> What is\n> here?\n\nLet me look.\n\n```steps\n"
  takes(told, { { 1, "call", call("c1", "Survey the\nparts") } })
  shows(told, top .. "· Survey the parts\n```")
  takes(told, { { 3, "result", result("c1", "two\nfiles") } })
  shows(told, top .. "▸ Survey the parts · 2s\n  [✓](<!output c1>) `two`\n```")
  -- Words that are only space do not part two actions.
  takes(told, { { 3, "reply", { text = "\n" } }, { 3, "call", call("c2", "Read the settings") }, { 4, "result", result("c2", "out\nError: there is no field `exists`\nmore", true) } })
  shows(told, top .. "▸ 2 actions, 1 failed · Read the settings\n  [✓](<!output c1>) Survey the parts · 2s\n  [✗](<!output c2>) Read the settings · 1s\n    `there is no field 'exists'`\n```")
  takes(told, { { 4, "call", call("c3", "Read it") } })
  assert(told:text():find("▸ 3 actions, 1 failed · Read it\n", 1, true) ~= nil, told:text())
  takes(told, { { 4, "result", result("c3", "") }, { 5, "reply", { text = "Done." } }, { 39, "end" } })
  local all = told:text()
  assert(all:sub(-60) == "Read it\n```\n\nDone.\n\n```quiet\n2026-12-31T19:29:39Z · 39s\n```", all)
  takes(told, { { 40, "ask", { text = "Again" } }, { 40, "end", { why = "stopped" } } })
  shows(told, all .. "\n\n> Again\n\n```quiet\n2026-12-31T19:29:40Z · stopped\n```")
  assert(not told.works and told.why == "stopped")
end

--- A call without a title shows what it is about, and not its JSON.
local function test_a_call_without_a_title()
  local told = Told.new()
  takes(told, { { 0, "ask", { text = "Go" } }, { 0, "call", { id = "a", name = "Bash", input = { command = "ls\n  -l" } } }, { 0, "call", { id = "b", name = "Odd", input = { n = 2 } } } })
  local shown = told:text()
  assert(shown:find("Bash ls -l", 1, true) ~= nil and shown:find('"command"', 1, true) == nil, shown)
  assert(shown:find('Odd {"n":2}', 1, true) ~= nil, shown)
end

local function test_a_call_waits_for_a_yes()
  local told = Told.new()
  takes(told, { { 0, "ask", { text = "Go" } }, { 0, "call", { id = "c2", name = "run", input = "rm" } }, { 0, "question", { id = "c2", name = "run", input = "rm" } } })
  local before = '> Go\n\n```steps\n· `run "rm"`\n```'
  shows(told, before .. '\n\n**May the agent do this?** `` run "rm" ``\n\n[Allow](<!allow c2>) [Deny](<!deny c2>)')
  takes(told, { { 0, "decision", { id = "c2", allowed = false } } })
  shows(told, before)
end

--- The list stays where it began. The actions and the words between them are below the step.
local function test_a_list_of_steps()
  local told = Told.new()
  takes(told, { { 0, "ask", { text = "Go" } }, { 0, "call", call("p", "Plan") }, { 0, "result", result("p", "") } })
  told:lists("[~] One\n[ ] Two")
  assert(told:share() == "0/2" and told:step() == "One")
  for i = 1, 4 do
    takes(told, { { i, "call", call("c" .. tostring(i), "Do " .. tostring(i)) }, { i, "result", result("c" .. tostring(i), "") } })
  end
  local top = "> Go\n\n```steps\n▸ Plan\n  [✓](<!output p>) no output\n```\n\n```steps\n"
  shows(told, top .. "▾ 0/2\n  ● One\n      · 1 before\n      [✓](<!output c2>) Do 2\n      [✓](<!output c3>) Do 3\n      [✓](<!output c4>) Do 4\n  ○ Two\n```")
  told:lists("[x] One\n[~] Two")
  takes(told, { { 5, "reply", { text = "Now two.\n\n```\nx\n```" } }, { 6, "call", call("c5", "Do 5") }, { 9, "result", result("c5", "") }, { 9, "reply", { text = "All done" } } })
  shows(told, top .. "▾ 1/2\n  ✓ One\n      ▸ 4 actions · 3s\n        [✓](<!output c1>) Do 1\n        [✓](<!output c2>) Do 2\n        [✓](<!output c3>) Do 3\n        [✓](<!output c4>) Do 4\n  ● Two\n      Now two.\n      x\n      [✓](<!output c5>) Do 5 · 3s\n```\n\nAll done")
  takes(told, { { 10, "end" } })
  assert(told:text():find("\n▸ stopped at 1/2\n", 1, true) ~= nil and told:text():find("\n  ○ Two\n", 1, true) ~= nil, told:text())
  takes(told, { { 11, "ask", { text = "More" } } })
  told:lists("[x] Three")
  takes(told, { { 12, "end" } })
  assert(told:text():find("\n▸ 1 step done\n", 1, true) ~= nil, told:text())
end

local function test_two_steps_with_one_text()
  local told = Told.new()
  takes(told, { { 0, "ask", { text = "Go" } } })
  told:lists("[~] Run the tests\n[ ] Run the tests")
  takes(told, { { 0, "call", call("a", "A") }, { 0, "result", result("a", "") } })
  told:lists("[x] Run the tests\n[~] Run the tests")
  takes(told, { { 0, "call", call("b", "B") }, { 0, "result", result("b", "") } })
  shows(told, "> Go\n\n```steps\n▾ 1/2\n  ✓ Run the tests\n      ▸ A\n        [✓](<!output a>) no output\n  ● Run the tests\n      [✓](<!output b>) B\n```")
end

--- A list that is known by the number of a line comes at the same place when the log is read again.
local function test_a_list_comes_after_its_line()
  local told = Told.new()
  told.written = { { line = 2, text = "[~] One" } }
  for i, kind in ipairs({ "ask", "call", "call" }) do
    told:take(assert(Json.encode({ line = i, kind = kind, id = "c" .. tostring(i), name = "run", text = "Go", input = { title = "A" .. tostring(i) } })))
  end
  shows(told, "> Go\n\n```steps\n· A2\n```\n\n```steps\n▾ 0/1\n  ● One\n      · A3\n```")
end

local function test_how_full_the_context_is()
  local told = Told.new()
  takes(told, { { 0, "ask", { text = "Go" } }, { 1, "usage", { model = "big", input = 1000, cache_read = 80000, output = 1000, context = 100000 } }, { 1, "usage", { model = "small", input = 5, output = 5, context = 100 } }, { 1, "end" } })
  assert(told:full() == "82% full", told:full())
  takes(told, { { 2, "ask", { text = "Go" } }, { 2, "call", call("a", "A") }, { 2, "usage", { model = "big", input = 60000, context = 100000 } }, { 2, "end" } })
  assert(told:full() == "~30%", told:full())
  takes(told, { { 2, "ask", { text = "Go" } }, { 2, "call", call("a", "A") }, { 2, "usage", { model = "big", input = 60000, context = 100000, held = 9000 } }, { 2, "end" } })
  assert(told:full() == "" and #told.spent == 3, told:full())
end

local function test_how_long_something_took()
  for want, seconds in pairs({ [""] = 0, ["59s"] = 59, ["2m"] = 120, ["2m 5s"] = 125, ["1h"] = 3600, ["1h 1m"] = 3660 }) do
    assert(Told.took(0, seconds * 1000000000 + 1) == want, want)
  end
end
