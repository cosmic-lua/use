--- Demonstrates the work with an agent, one step for each press on Next. It does everything through the files of the windows (`win`), as any other
--- program can.

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("lib.link")
local State = require("lib.state")
local String = require("cosmic.string")

local own = Link.own
local PLAN <const> = "demo/plan.md"
local TEXT <const> = [[# A trip in spring

We go by train, since it is much less trouble than a car would be for us.

## Days

- Friday: arrive, and eat near the station.
- Saturday: the museum, then the river.
- Sunday: home by noon.

## Open

Who feeds the cat?
]]

local function rest(ms: integer) assert(Clock.sleep(Clock.ms(ms))) end

--- Returns the id of the window `name`, or "".
local function window(name: string): string
  for line in String.lines(assert(Link.read(""))) do
    local id, called = line:match("^(%S+) (.*)$")
    if id ~= nil and called == name then return id end
  end
  return ""
end

--- Waits up to 10 seconds for a window to appear.
local function awaited(name: string): string
  for _ = 1, 100 do
    local id = window(name)
    if id ~= "" then return id end
    rest(100)
  end
  error("the window " .. name .. " did not appear")
end

--- The id of the window of the demo's own agent.
local agent = ""

--- Waits until the transcript contains `text` after byte `from`.
local function answered(text: string, from: integer)
  for _ = 1, 150 do
    if assert(Link.read(agent .. "/body")):find(text, from, true) ~= nil then return end
    rest(100)
  end
end

--- Types `words` into the tag of a window, letter by letter.
local function typed(id: string, words: string)
  for n = 1, #words do
    assert(Link.write(id .. "/ctl", "line " .. words:sub(1, n)))
    rest(45)
  end
  rest(500)
end

--- Selects `text` in a window, types `words`, and adds a note with both.
local function point(id: string, text: string, words: string)
  assert(Link.write(id .. "/marks", text))
  rest(900)
  typed(id, words)
  -- The demo text is ASCII, so a byte position equals the UTF-16 position that a note needs.
  local at = assert(Link.read(id .. "/body")):find(text, 1, true) or 1
  assert(Link.write(id .. "/ctl", "line\nnote " .. assert(Json.encode({ words = words, text = text, start = at - 1, ["end"] = at - 1 + #text }))))
  assert(Link.write(id .. "/marks", ""))
end

local function among(all: {string}, id: string): boolean
  for _, one in ipairs(all) do
    if one == id then return true end
  end
  return false
end

--- One column of a layout.
local record Column
  id: string
  size: number
  windows: {string}
end

local function columns(): {Column}
  local out: mut {Column} = {}
  for _, row in ipairs(assert(Json.decode_array(assert(Link.read("page/layout"))))) do
    local one = Json.object_of(row) or {}
    local ids: mut {string} = {}
    for _, each in ipairs(Json.array_of(one["windows"]) or {}) do
      local id = Json.string_of((Json.object_of(each) or {})["id"]) or ""
      ids[#ids + 1] = id
    end
    local column: Column = { id = Json.string_of(one["id"]) or "", size = Json.number_of(one["size"]) or 1, windows = ids }
    out[#out + 1] = column
  end
  return out
end

--- Moves the windows in `moved` to the new columns, by their ids, and gives those columns most of the width.
local function lay(fresh: {string}, moved: {string: string})
  local out: mut {Json.Value} = {}
  local all = columns()
  local function row(column: Column, size: number, ids: {string})
    local windows: mut {Json.Value} = {}
    for _, id in ipairs(ids) do
      windows[#windows + 1] = { id = id, size = 1 }
    end
    local one: Json.Value = { id = column.id, size = size, windows = Json.array(windows) }
    out[#out + 1] = one
  end
  for _, column in ipairs(all) do
    if not among(fresh, column.id) then
      local ids: mut {string} = {}
      for _, id in ipairs(column.windows) do
        if moved[id] == nil then ids[#ids + 1] = id end
      end
      row(column, 0.3 / #all, ids)
    end
  end
  for _, id in ipairs(fresh) do
    for _, column in ipairs(all) do
      if column.id == id then
        local ids: mut {string} = {}
        for one, to in pairs(moved) do
          if to == id then ids[#ids + 1] = one end
        end
        row(column, 1, ids)
      end
    end
  end
  assert(Link.write("page/layout", assert(Json.encode(Json.array(out)))))
end

local function show(text: string, button: string)
  assert(Link.write(own .. "/body", text .. "\n\n" .. button .. "\n"))
end

local fresh: mut {string} = {}
local events = assert(Link.follow(own))
-- This write gives the demo its window before the layout is changed.
assert(Link.write(own .. "/tag", "+demo | "))
local before = assert(Link.read("page/layout"))
local place = (Env.get("HOME") or "/home") .. "/" .. PLAN

--- A step: its title, the text that the window shows, and the action.
local record Step
  title: string
  text: string
  run: function()
end

local steps <const>: {Step} = {
  {
    title = "Select, then comment",
    text = "You **select** words in a window and **type**. The words that you type appear in the tag of that window. **Enter** adds them as a **note**.\n\nThe note goes to the window `+Notes` of the same folder. It is plain text: an address, your selection, and your words.",
    run = function()
      assert(Fs.mkdirs(Fs.dirname(place)))
      assert(Fs.write(place, TEXT))
      assert(Link.write(own .. "/ctl", "open " .. PLAN))
      rest(900)
      point(awaited(PLAN), "it is much less trouble than a car would be for us", "say this shorter")
    end,
  },
  {
    title = "Collect notes",
    text = "I add two more notes in `demo/plan.md`. A press on an **address** in `+Notes` shows the place, even if its lines have moved.",
    run = function()
      local file = awaited(PLAN)
      point(file, "the museum, then the river", "swap these if it rains")
      rest(900)
      point(file, "cat", "ask Sam")
    end,
  },
  {
    title = "Let an agent read them",
    text = "I type `read +Notes` in the tag of an agent. The agent reads the notes and **empties** the window, in one step.\n\nThe notes do not belong to one agent. Any program can take them with `win take +Notes/body`.",
    run = function()
      local from = #assert(Link.read(agent .. "/body"))
      typed(agent, "read +Notes")
      assert(Link.write(agent .. "/ctl", "run read +Notes"))
      answered("work through the notes here.", from)
    end,
  },
}

--- Restores the page, which also ends the demo.
local function finish()
  -- The original windows return to their places. The two columns of the demo close with their windows.
  local rows = assert(Json.decode_array(before))
  local all: mut {Json.Value} = {}
  for _, row in ipairs(rows) do
    all[#all + 1] = row
  end
  for _, column in ipairs(columns()) do
    if among(fresh, column.id) then
      local windows: mut {Json.Value} = {}
      for _, id in ipairs(column.windows) do
        if id ~= own then
          windows[#windows + 1] = { id = id, size = 1 }
        end
      end
      local one: Json.Value = { id = column.id, size = 1, windows = Json.array(windows) }
      all[#all + 1] = one
    end
  end
  local done = Link.write("page/layout", assert(Json.encode(Json.array(all))))
  for _, id in ipairs(fresh) do
    local _, _ = Link.write(id .. "/ctl", "delcol")
  end
  if done ~= nil then local _, _ = Link.write("page/layout", before) end
  local _, _ = Link.write(own .. "/ctl", "del")
end

for _ = 1, 2 do
  assert(Link.write("page/ctl", "newcol"))
  -- A new column is always the last one.
  local all = columns()
  fresh[#fresh + 1] = assert(all[#all]).id
end
local moved: {string: string} = { [own] = assert(fresh[1]) }
lay(fresh, moved)
assert(Link.write(assert(fresh[2]) .. "/ctl", "run Script"))
-- The agent gets its window with its first output.
for _ = 1, 100 do
  for _, column in ipairs(columns()) do
    if column.id == fresh[2] then agent = column.windows[1] or "" end
  end
  if agent ~= "" then break end
  rest(100)
end
assert(Link.write(agent .. "/tag", "demo/+Agent | "))
assert(Link.write(own .. "/ctl", "view\nline"))
local total = tostring(#steps)
show("# Work with an agent\n\nThis demo has " .. total .. " steps and uses the windows of this page. Press Next for each step.\n\nThe agent here is a script with fixed answers.", "[Next](!next) [Close](!close)")
State.blocked("Press Next")
local at = 0
for event in events do
  local text = Json.string_of(event["text"])
  if text == "close" then
    finish()
    break
  elseif text == "next" and at < #steps then
    at = at + 1
    local step = assert(steps[at])
    local said = "# " .. tostring(at) .. " of " .. total .. ": " .. step.title .. "\n\n" .. step.text
    show(said, "*Watch …*")
    State.working(step.title, ((at - 1) * 100) // #steps)
    step.run()
    if at < #steps then
      show(said, "[Next](!next) [Close](!close)")
      State.blocked("Press Next")
    else
      show(said .. "\n\n**Now you.** Select words in `demo/plan.md`, type a comment, and press Enter. To start an agent with a real model, run `Agent`.", "[Close the demo](!close)")
      State.done()
    end
  end
end
