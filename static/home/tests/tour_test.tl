--- The tours of the guide (lib/tour.tl): each step shows its action, sees that the person did it, and leaves the page as it was.

local Desk = require("tests.desk")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Waits until the tour asks the person for the step `title`.
local function asks(desk: Desk, title: string)
  desk:wait("the step " .. title, function(): true?
    local window = desk:has("+Guide") or desk:has("+Guide2")
    return if window ~= nil and window.body:find(title .. "\n", 1, true) ~= nil and window.body:find("Now you", 1, true) ~= nil then true else nil end
  end)
end

local function gone(desk: Desk, name: string)
  desk:wait("the end of " .. name, function(): true?
    return if desk:has(name) == nil then true else nil end
  end)
end

--- Returns the windows of each column.
local function columns(desk: Desk): string
  local out: mut {string} = {}
  for _, ids in ipairs(desk.columns) do
    out[#out + 1] = table.concat(ids, " ")
  end
  return table.concat(out, " | ")
end

local QUICK <const> = { TOUR_PAUSE = "50" }
local PLAN <const> = "tour/plan.md"

local function test_the_tour_of_the_windows()
  Desk.run(function(desk)
    desk:line("home.md", "echo mine")
    desk:text("+echo", "mine")
    local before = columns(desk)
    desk:line("home.md", "Guide 1")
    asks(desk, "click a command")
    desk:press(PLAN, "View")
    asks(desk, "type a command")
    desk:line(PLAN, "date")
    asks(desk, "close a window")
    assert(desk:has("tour/+echo") == nil, desk:picture())
    desk:press("tour/+date", "Del")
    asks(desk, "let Tab write")
    desk:write(desk:window(PLAN).id .. "/tag", (desk:window(PLAN).tag:gsub("|.*", "| date ")))
    asks(desk, "undo")
    desk:press(PLAN, "Undo")
    asks(desk, "make a command")
    desk:write(desk:window(PLAN).id .. "/tag", (desk:window(PLAN).tag:gsub(" |", " date |")))
    desk:press(PLAN, "date")
    desk:text("+Guide", "Windows: done")
    desk:follow("+Guide", "Close")
    gone(desk, "+Guide")
    assert(columns(desk) == before, desk:picture())
    assert(desk:file(PLAN) == nil, "the file of the tour is gone")
  end, { env = QUICK })
end

local function test_the_tour_of_the_commands()
  Desk.run(function(desk)
    desk:line("home.md", "Guide 2")
    asks(desk, "a shell")
    desk:types("tour/+win", "cat plan.md\n")
    asks(desk, "folders")
    desk:types("practice/+win", "cd ~/tour\n")
    asks(desk, "stop a command")
    desk:press("tour/+win", "Stop")
    asks(desk, "no shell needed")
    desk:line(PLAN, "grep -n snacks *")
    asks(desk, "a button in a text")
    desk:follow(PLAN, "Say hello")
    desk:text("+Guide", "Commands: done")
    desk:follow("+Guide", "Close")
    gone(desk, "+Guide")
    assert(desk:has("tour/+win") == nil and desk:has(PLAN) == nil and #desk.columns == 1, desk:picture())
  end, { env = QUICK })
end

--- A person who runs a command while the tour's own output is not at its end gets a window with a number, and the tour sees that too.
local function test_an_output_with_a_number()
  Desk.run(function(desk)
    desk:line("home.md", "Guide 2")
    asks(desk, "a shell")
    for _, title in ipairs({ "folders", "stop a command", "no shell needed" }) do
      desk:follow("+Guide", "Skip")
      asks(desk, title)
    end
    desk:line(PLAN, "echo snacks")
    desk:text("tour/+echo", "snacks")
    desk:write(desk:id_of("tour/+echo") .. "/tag", "tour/+grep2 Del | ")
    asks(desk, "a button in a text")
  end, { env = QUICK })
end

--- Waits until no tour is there and the page has as many columns as before.
local function over(desk: Desk, count: integer)
  desk:wait("the end of the tour", function(): true?
    return if desk:file(".tour.json") == nil and desk:has("+Guide") == nil and #desk.columns == count then true else nil end
  end)
  for _, name in ipairs(desk:names()) do
    assert(name:find("^tour") == nil and name:find("+win", 1, true) == nil, desk:picture())
  end
end

--- The person skips, goes back, and starts another tour in the middle. Their own files and texts in ~/tour stay.
local function test_the_person_leaves_the_tour()
  Desk.run(function(desk)
    desk:line("home.md", PLAN)
    desk:text(PLAN, "my own")
    desk:type(PLAN, "my own, not saved")
    desk:line("home.md", "Guide")
    asks(desk, "click a command")
    desk:text("+Guide", "tour2/plan.md")
    desk:follow("+Guide", "Skip")
    asks(desk, "type a command")
    desk:follow("+Guide", "Back")
    asks(desk, "click a command")
    desk:line("home.md", "Guide 2")
    asks(desk, "a shell")
    assert(#desk.columns == 3, desk:picture())
    desk:follow(if desk:has("+Guide") ~= nil then "+Guide" else "+Guide2" end, "Stop")
    desk:wait("the end of the tour", function(): true?
      return if desk:file(".tour.json") == nil and #desk.columns == 1 then true else nil end
    end)
    assert(desk:window(PLAN).body == "my own, not saved" and desk:file(PLAN) == "my own", desk:picture())
    desk:line("home.md", "Guide 30")
    desk:text("+Guide", "from 1 to 2")
  end, { files = { [PLAN] = "my own" }, env = QUICK })
end

--- `Show me again` works while the command of the step still runs, and `Stop` closes a shell that is in another folder.
local function test_show_me_again()
  Desk.run(function(desk)
    desk:line("home.md", "Guide 2")
    asks(desk, "a shell")
    desk:follow("+Guide", "Skip")
    asks(desk, "folders")
    desk:follow("+Guide", "Skip")
    asks(desk, "stop a command")
    desk:follow("+Guide", "Show me again")
    desk:text("+Guide", "Watch")
    asks(desk, "stop a command")
    desk:press("tour/+win", "Stop")
    asks(desk, "no shell needed")
    desk:follow("+Guide", "Back")
    asks(desk, "stop a command")
    desk:follow("+Guide", "Back")
    asks(desk, "folders")
    desk:window("practice/+win")
    desk:follow("+Guide", "Stop")
    over(desk, 1)
  end, { env = QUICK })
end

--- The person closes windows, changes a tag, and closes the tour in the middle of a show.
local function test_the_person_changes_the_windows()
  Desk.run(function(desk)
    desk:line("home.md", "Guide")
    asks(desk, "click a command")
    desk:press(PLAN, "Del")
    gone(desk, PLAN)
    desk:follow("+Guide", "Skip")
    asks(desk, "type a command")
    desk:write(desk:window(PLAN).id .. "/tag", "date")
    desk:follow("+Guide", "Show me again")
    desk:text("+Guide", "Watch")
    asks(desk, "type a command")
    desk:line(PLAN, "date")
    asks(desk, "close a window")
    desk:press("tour/+date", "Del")
    desk:wait("the show", function(): true?
      local window = desk:has("+Guide")
      return if window ~= nil and window.body:find("Watch", 1, true) ~= nil then true else nil end
    end)
    desk:press("+Guide", "Del")
    over(desk, 1)
    -- Before the first step.
    desk:line("home.md", "Guide")
    desk:text("+Guide", "I do something")
    desk:press("+Guide", "Del")
    over(desk, 1)
  end, { env = QUICK })
end

--- A plan that the person gave another name and another text is theirs, and another tour can take the window of this one.
local function test_the_person_keeps_the_plan()
  Desk.run(function(desk)
    desk:line("home.md", "Guide")
    asks(desk, "click a command")
    local id = desk:window(PLAN).id
    desk:write(id .. "/tag", (desk:window(PLAN).tag:gsub("tour/plan.md", "mine.md")))
    desk:type(id, "my text")
    desk:line("+Guide", "Guide 2")
    asks(desk, "a shell")
    assert(desk:window(id).body == "my text", desk:picture())
    desk:follow("+Guide", "Skip")
    asks(desk, "folders")
    desk:follow("+Guide", "Stop")
    desk:wait("the end of the tour", function(): true?
      return if desk:file(".tour.json") == nil and #desk.columns == 1 then true else nil end
    end)
    assert(desk:window(id).body == "my text", desk:picture())
  end, { env = QUICK })
end

--- A tour that ended with the machine is cleaned up by the next one.
local function test_a_new_machine_in_a_tour()
  Desk.run(function(desk)
    desk:line("home.md", "Guide")
    asks(desk, "click a command")
    local again = Desk.again(desk)
    assert(#again.columns == 3, again:picture())
    again:line("home.md", "Guide")
    asks(again, "click a command")
    assert(#again.columns == 3, again:picture())
    again:follow("+Guide", "Stop")
    over(again, 1)
    again:close()
  end, { env = QUICK })
end
