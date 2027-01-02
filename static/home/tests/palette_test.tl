--- What a few letters find in the list below `Go` and `Do`.

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Lines = require("lib.lines")
local Palette = require("lib.palette")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local ECHO <const> = [[
local State = require("lib.state")
local Win = require("lib.win")
assert(Win.write(Win.own .. "/consctl", "fieldon"))
assert(Win.write(Win.own .. "/ctl", "view"))
Win.resumes()
State.idle()
for text in Win.texts() do print("heard " .. text:sub(1, -2)) end
]]

--- Returns the texts of the best of `names`, with spaces between them.
local function best(query: string, names: {string}): string
  local items: mut {Palette.Item} = {}
  for n, name in ipairs(names) do
    items[n] = { text = name, does = name }
  end
  local out: mut {string} = {}
  for n, one in ipairs(Palette.best(query, items, 3)) do
    out[n] = one.text
  end
  return table.concat(out, " ")
end

local function test_the_start_of_a_name_comes_first()
  assert(best("pl", { "guide/apple.md", "lib/plan.tl", "x/my-plan.md" }) == "lib/plan.tl x/my-plan.md guide/apple.md")
  assert(best("PLAN", { "a/plan", "plane" }) == "a/plan plane")
end

local function test_letters_in_order_are_enough()
  assert(best("gcol", { "guide/05-columns.md", "lib/colors.tl" }) == "guide/05-columns.md")
  assert(best("xyz", { "lib/colors.tl" }) == "")
end

local function test_all_words_must_fit_and_equal_ones_keep_their_order()
  assert(best("guide md", { "guide/a.md", "guide/b.md", "lib/c.md" }) == "guide/a.md guide/b.md")
  assert(best("", { "z", "a", "m", "b" }) == "z a m")
end

--- Returns the list that the page shows now, with a `>` before the chosen line, and "" without a list.
local function listed(desk: Desk): string
  local out: mut {string} = {}
  for i = #desk.said, 1, -1 do
    local one = desk.said[i]!
    if one.kind == "choices" then
      if one.at == 0 then return "nothing fits" end
      for n, choice in ipairs(one.choices or {}) do
        out[n] = (if n == one.at then ">" else "" end) .. choice.text
      end
      break
    end
  end
  return table.concat(out, " ")
end

--- Types `line` after the bar of `id`.
local function types(desk: Desk, id: string, line: string)
  local tag = (if id == "page" then desk.page_tag else desk.parts[id]!.tag end):match("^[^|]*")! .. "| " .. line
  if id == "page" then desk.page_tag = tag else desk.parts[id]!.tag = tag end
  desk:write(id .. "/tag", tag)
end

--- The list opens in the window where the person is. There, Enter chooses, also if the program of the window takes lines.
local function test_the_key_opens_the_list_in_a_window_that_takes_lines()
  Desk.run(function(desk)
    desk:line("home.md", "win")
    desk:text("+win", "$ ")
    local id = desk:id_of("+win")
    desk:ctl(id, "run Go")
    desk:heard("does", function(said): boolean return said.id == id and said.how == "Go" end)
    desk:ctl(id, "lists")
    types(desk, id, "Go zet")
    assert(String.starts_with(listed(desk), ">sub/zeta.txt"), listed(desk))
    desk:enter("+win")
    desk:window("sub/zeta.txt")
    assert(listed(desk) == "" and desk:window("+win").body == "$ ", desk:picture())
  end, { files = { ["sub/zeta.txt"] = "z\n" } })
end

--- The list in the window of a program that takes messages, such as an agent. The program gets nothing of it.
local function test_the_list_in_a_window_that_takes_messages()
  Desk.run(function(desk)
    desk:line("page", "Echo")
    desk:status("+Echo", "idle")
    local id = desk:id_of("+Echo")
    local function opens(words: string)
      desk:ctl(id, "lists")
      types(desk, id, words)
    end
    opens("Go zet")
    assert(String.starts_with(listed(desk), ">sub/zeta.txt"), listed(desk))
    desk:enter("+Echo")
    desk:window("sub/zeta.txt")
    opens("Do hello")
    desk:ctl(id, "pick 1")
    desk:wait("the app runs", function(): true?
      for _, one in pairs(desk.parts) do
        if one.body:find("it is the app", 1, true) ~= nil then return true end
      end
      return nil
    end)
    opens("Go --help")
    desk:enter("+Echo")
    desk:text("+Go", "Finds a ")
    -- The person deletes the word. A later line that begins like that is a message again.
    opens("Do zzz")
    types(desk, id, "")
    types(desk, id, "Do all tests")
    assert(listed(desk) == "", listed(desk))
    desk:enter("+Echo")
    desk:text("+Echo", "heard Do all tests")
    local _, count = desk:window("+Echo").body:gsub("heard", "")
    assert(count == 1, desk:window("+Echo").body)
  end, { files = { ["sub/zeta.txt"] = "z\n", ["apps/Hello/main.tl"] = 'print("it is the app")\n', ["apps/Echo/main.tl"] = ECHO } })
end

local function test_go_finds_windows_and_files()
  Desk.run(function(desk)
    desk:line("home.md", "New sub/plan.md")
    local plan = desk:window("sub/plan.md").id
    local home = desk:window("home.md").id
    desk:ctl(home, "held {}")
    -- The page writes the word itself, for the key and for a program.
    desk:ctl(home, "run Go")
    assert(desk.said[#desk.said - 1]!.how == "Go" or desk.said[#desk.said]!.how == "Go")
    types(desk, "page", "Go ")
    -- Enter goes to the window where the person was before.
    assert(String.starts_with(listed(desk), ">sub/plan.md home.md "), listed(desk))
    types(desk, "page", "Go zet")
    assert(String.starts_with(listed(desk), ">sub/zeta.txt"), listed(desk))
    desk:ctl("page", "pick 1")
    local zeta = desk:window("sub/zeta.txt").id
    assert(listed(desk) == "" and String.ends_with(desk.page_tag, " | "), desk.page_tag)
    -- A typed line does the same, also in the tag of a window. Tab keeps the choice, and the number of the line.
    types(desk, plan, "Go sub/pla:1")
    assert(listed(desk) == ">sub/plan.md sub/plane.md", listed(desk))
    desk:ctl(plan, "pick down")
    desk:ctl("page", "pick down")
    desk:ctl(plan, "pick write")
    assert(String.ends_with(desk.parts[plan]!.tag, "| Go sub/plane.md:1") and listed(desk) == ">sub/plane.md", listed(desk))
    desk.focused = ""
    desk:line(plan, "Go zeta")
    assert(desk.focused == zeta and listed(desk) == "")
    -- A window that closed in the meantime opens again.
    types(desk, "page", "Go zeta")
    desk:press(zeta, "Del")
    desk:ctl("page", "pick 1")
    desk:text("sub/zeta.txt", "zeta")
  end, { files = { ["sub/plan.md"] = "", ["sub/plane.md"] = "", ["sub/zeta.txt"] = "zeta" } })
end

local function test_the_words_as_typed_come_first()
  assert(best("show 1 w", { "Show 1 Column", "Show 1 Window" }) == "Show 1 Window Show 1 Column")
end

local function test_a_place_has_the_letter_of_the_window()
  for n, letter in ipairs({ "a", "b" }) do
    assert(Lines.letter(n) == letter)
  end
  for _, n in ipairs({ 26, 27, 52, 53, 702 }) do
    assert(Lines.place(Lines.letter(n)) == n)
  end
end

local function test_the_whole_name_comes_first()
  assert(best("plan.md", { "sub/plan.md", "plan.md" }) == "plan.md sub/plan.md")
end

local function test_do_runs_a_command_and_the_line_of_the_page_comes_back()
  Desk.run(function(desk)
    local function line(wanted: string)
      assert(listed(desk) == "" and String.ends_with(desk.page_tag, "| " .. wanted), desk.page_tag)
    end
    types(desk, "page", "echo hi")
    types(desk, "page", "Do ")
    types(desk, "page", "Do")
    desk:ctl("page", "leaves")
    line("echo hi")
    types(desk, "page", "Do newc")
    assert(listed(desk) == ">Newcol", listed(desk))
    desk:ctl("page", "escape")
    line("echo hi")
    local columns = #desk.columns
    types(desk, "page", "Do newc")
    desk:ctl("page", "pick 1")
    assert(#desk.columns == columns + 1)
    line("echo hi")
    -- Also if nothing fits, and if the cursor goes elsewhere.
    types(desk, "page", "Do zzqq")
    assert(listed(desk) == "nothing fits", listed(desk))
    desk:ctl("page", "leaves")
    line("echo hi")
    -- A line that the person has deleted does not come back.
    for _, one in ipairs({ "Go ", "foo", "", "D", "Do", "Do ", "Do ma" }) do
      types(desk, "page", one)
    end
    desk:ctl("page", "escape")
    line("")
  end)
end

local function test_do_begins_with_the_commands_of_the_tag()
  Desk.run(function(desk)
    local home = desk:window("home.md").id
    types(desk, home, "Do ")
    assert(String.starts_with(listed(desk), ">Source Get Del Left "), listed(desk))
    types(desk, home, "")
    -- In the page, the commands of the window where the person was are first, and they are for that window.
    desk:line("home.md", "New plan.md")
    local plan = desk:window("plan.md").id
    desk:write(plan .. "/tag", (desk.parts[plan]!.tag:gsub(" |", " date |")))
    desk:ctl(plan, "held {}")
    types(desk, "page", "Do ")
    assert(listed(desk):find("Del .*date Back Newcol Tidy Map Draw") ~= nil and listed(desk):find("Undo", 1, true) == nil, listed(desk))
    types(desk, "page", "Do del")
    assert(listed(desk) == ">Del Delcol", listed(desk))
    desk:ctl("page", "pick 1")
    assert(desk:has("plan.md") == nil and desk:has("home.md") ~= nil, desk:picture())
  end)
end

--- The words of a window whose program takes lines are presses, and no message for the program.
local function test_do_closes_the_window_of_a_program_that_takes_lines()
  Desk.run(function(desk)
    desk:line("home.md", "Hears")
    desk:text("+Hears", "ready")
    local id = desk:window("+Hears").id
    desk:write(id .. "/tag", (desk.parts[id]!.tag:gsub(" |", " Allow |")))
    desk:ctl(id, "held {}")
    types(desk, "page", "Do allow")
    desk:ctl("page", "pick 1")
    desk:text("+Hears", "press Allow")
    types(desk, "page", "Do del")
    desk:ctl("page", "pick 1")
    desk:wait("the end of the window", function(): true?
      return if desk:has("+Hears") == nil then true else nil end
    end)
  end, { files = { ["apps/Hears/main.tl"] = [[
local Win = require("lib.win")
local events = Win.events()
assert(Win.write(Win.own .. "/consctl", "fieldon"))
print("ready")
for event in events do
  print(tostring(event["kind"]) .. " " .. tostring(event["text"]))
end
]] } })
end

--- `Do` hides the commands of the tag, so it does not stay there when the person goes elsewhere.
local function test_the_word_leaves_the_tag_with_its_list()
  Desk.run(function(desk)
    local home = desk:window("home.md").id
    types(desk, home, "Do zzqq")
    desk:ctl(home, "leaves")
    assert(String.ends_with(desk.parts[home]!.tag, " | ") and listed(desk) == "", desk.parts[home]!.tag)
  end)
end

--- `Go` over a typed line in the tag of a window gives the line back when its list ends.
local function test_a_line_returns_to_the_tag_of_a_window()
  Desk.run(function(desk)
    local home = desk:window("home.md").id
    for _, how in ipairs({ "escape", "leaves" }) do
      types(desk, home, "echo one")
      types(desk, home, "Go ")
      assert(listed(desk) ~= "", "a list")
      desk:ctl(home, how)
      assert(String.ends_with(desk.parts[home]!.tag, " | echo one") and listed(desk) == "", desk.parts[home]!.tag)
      types(desk, home, "")
    end
  end)
end

--- So does the line of the page, also after a restart.
local function test_a_line_of_the_page_returns_after_a_restart()
  Desk.run(function(desk)
    types(desk, "page", "half a line")
    local again = Desk.again(desk)
    types(again, "page", "Go ")
    again:ctl("page", "escape")
    assert(String.ends_with(again.page_tag, " | half a line"), again.page_tag)
    again:close()
  end)
end

--- The program offers only what the host can do.
local function test_no_word_that_the_host_lacks()
  local env: mut {string: string} = { ABLE = "Lock" }
  Desk.run(function(desk)
    local function tag(desk_: Desk, wanted: string)
      assert(desk_.page_tag:match("^(.-) *|") == wanted, desk_.page_tag)
    end
    tag(desk, "Back Newcol Tidy Map")
    types(desk, "page", "Do Dra")
    assert(listed(desk):find("Draw", 1, true) == nil, listed(desk))
    types(desk, "page", "Do Tailn")
    assert(listed(desk):find("Tailnet", 1, true) == nil, listed(desk))
    types(desk, "page", "Do Loc")
    assert(String.starts_with(listed(desk), ">Do Lock") or String.starts_with(listed(desk), ">Lock"), listed(desk))
    desk:ctl("page", "leaves")
    desk:ctl("page", "draw")
    assert((desk.refused or ""):find("Draw: this app cannot do that yet", 1, true) ~= nil, desk.refused)
    desk:ctl("home.md", "draw")
    assert((desk.refused or ""):find("Draw: this app cannot do that yet", 1, true) ~= nil, desk.refused)
    -- A program can still begin a drawing in a window, and end it.
    for _, line in ipairs({ "draw pen", "draw" }) do
      desk:ctl("home.md", line)
      assert(desk.refused == nil, desk.refused)
    end
    -- An app of the person with such a name is one like any other.
    desk:put("apps/Draw/main.tl", "print('mine')\n")
    types(desk, "page", "Do Dra")
    assert(String.starts_with(listed(desk), ">Draw"), listed(desk))
    desk:ctl("page", "leaves")
    assert(Fs.remove(desk.home .. "/apps/Draw/main.tl"))
    desk:ctl("page", "lock")
    desk:heard("lock", function(): boolean return true end)
    desk:ctl("page", "word Lock new")
    desk:heard("lock", function(said): boolean return said.name == "new" end)
    desk:ctl("page", "lock now")
    assert(desk.refused ~= nil and tostring(desk.refused):find("no other word than new", 1, true) ~= nil, tostring(desk.refused))
    -- A later version of the host can draw.
    env["ABLE"] = "Draw Lock"
    local again = Desk.again(desk)
    tag(again, "Back Newcol Tidy Map Draw")
    env["ABLE"] = "Draw Lock Tailnet"
    local last = Desk.again(again)
    tag(last, "Back Newcol Tidy Map Draw")
    types(last, "page", "Do Tailn")
    assert(listed(last):find("Tailnet", 1, true) ~= nil, listed(last))
    last:close()
  end, { env = env })
end

local function test_help_of_a_word_with_a_list_ends_the_list()
  for _, place in ipairs({ "page", "home.md" }) do
    Desk.run(function(desk)
      local id = if place == "page" then place else desk:window(place).id end
      for word, line in pairs({ Do = "Do --help", Go = "Go  --help" }) do
        types(desk, id, line)
        desk:wait("the list", function(): true?
          return if listed(desk) == "nothing fits" then true else nil end
        end)
        desk:enter(id)
        desk:text("+" .. word, "Finds a ")
        desk:wait("the end of the list", function(): true?
          return if listed(desk) == "" then true else nil end
        end)
      end
    end)
  end
end
