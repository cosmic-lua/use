--- Shows how work with an agent goes, one step for each press on Next. It does by the files of the windows what a person does by hand.

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("link")
local String = require("cosmic.string")

local own = Link.own
local PLAN <const> = "demo.md"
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

--- The window called `name`, or "".
local function window(name: string): string
  for line in String.lines(assert(Link.read(""))) do
    local id, called = line:match("^(%S+) (.*)$")
    if id ~= nil and called == name then return id end
  end
  return ""
end

--- Waits until a window is there, 10 seconds at most.
local function awaited(name: string): string
  for _ = 1, 100 do
    local id = window(name)
    if id ~= "" then return id end
    rest(100)
  end
  error("no window " .. name)
end

--- The window of the agent of this demo, which has its own.
local agent = ""

--- Waits until the transcript holds `text` after the byte `from`.
local function answered(text: string, from: integer)
  for _ = 1, 150 do
    if assert(Link.read(agent .. "/body")):find(text, from, true) ~= nil then return end
    rest(100)
  end
end

--- Types `words` into the tag of a window, as a person does.
local function typed(id: string, words: string)
  for n = 1, #words do
    assert(Link.write(id .. "/ctl", "line " .. words:sub(1, n)))
    rest(45)
  end
  rest(500)
end

--- Selects `text` in a window, types `words`, and does `what` with both: `ask` or `note`.
local function point(id: string, text: string, words: string, what: string)
  assert(Link.write(id .. "/marks", text))
  rest(900)
  typed(id, words)
  local line = 0
  for n, one in ipairs(String.split(assert(Link.read(id .. "/body")), "\n")) do
    if line == 0 and one:find(text, 1, true) ~= nil then line = n end
  end
  assert(Link.write(id .. "/ctl", "line\n" .. what .. " " .. assert(Json.encode({ words = words, text = text, line = line }))))
  if what == "note" then assert(Link.write(id .. "/marks", "")) end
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

--- Puts the windows `moved` in the last columns, by their ids, and gives those columns nearly all of the room.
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

local before = assert(Link.read("page/layout"))
local fresh: mut {string} = {}
local events = assert(Link.follow(own))
local place = (Env.get("HOME") or "/home") .. "/" .. PLAN

--- Each step: what the window says while it goes, and what it does.
local record Step
  title: string
  text: string
  run: function()
end

local steps <const>: {Step} = {
  {
    title = "Point, then talk",
    text = "You **select** words in a window and **type**. What you type goes into the tag of that window. **Enter** sends it, with the place.\n\nThe agent answers in `+demo-agent`.",
    run = function()
      assert(Fs.write(place, TEXT))
      assert(Link.write(own .. "/ctl", "open " .. PLAN))
      rest(900)
      point(awaited(PLAN), "it is much less trouble than a car would be for us", "say this shorter", "ask")
      answered("<!add ", 1)
    end,
  },
  {
    title = "The agent uses windows too",
    text = "It **read** `demo.md`, **marked** your words there, and **opened** `demo.outline.md`. Each has a line with a link in the transcript.\n\nIt also offers a **change**. I press `Add the note` now. You could press `Undo` after that.",
    run = function()
      rest(2500)
      local last = ""
      for n in assert(Link.read(agent .. "/body")):gmatch("<!add (%d+)>") do
        last = n
      end
      if last ~= "" then assert(Link.write(agent .. "/ctl", "run add " .. last)) end
    end,
  },
  {
    title = "Notes that wait",
    text = "**Shift and Enter**, or `Note` in the tag, makes a **note** in place of asking.\n\nI make two in `demo.md` and one in the **transcript**. They collect in `+Notes`, which is only text. Each begins with its **address**, such as `demo.md:10`. A press on it shows the place.",
    run = function()
      local file, outline = awaited(PLAN), window("demo.outline.md")
      -- One that was open before stays.
      if outline ~= "" and before:find('"' .. outline .. '"', 1, true) == nil then
        assert(Link.write(outline .. "/ctl", "del"))
      end
      point(file, "the museum, then the river", "swap these if it rains", "note")
      rest(900)
      point(file, "Who feeds the cat?", "ask Sam", "note")
      rest(900)
      point(agent, "A real agent would answer here", "when does that come?", "note")
    end,
  },
  {
    title = "Any agent can read them",
    text = "In the tag of an agent I type `read +Notes`. It reads the notes and **empties** the window, in one step.\n\nNo agent owns the notes. Any program can do the same, with `win take +Notes/body`.",
    run = function()
      local from = #assert(Link.read(agent .. "/body"))
      typed(agent, "read +Notes")
      assert(Link.write(agent .. "/ctl", "run read +Notes"))
      answered("work through them here.", from)
    end,
  },
}

--- Puts the page as it was. This ends the demo too.
local function finish()
  -- What was there before goes back to where it was, and the two columns of the demo go with what is in them.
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
  local newest = 0
  for _, column in ipairs(columns()) do
    newest = math.max(newest, math.tointeger(tonumber(column.id)) or 0)
  end
  fresh[#fresh + 1] = tostring(newest)
end
local moved: {string: string} = { [own] = assert(fresh[1]) }
lay(fresh, moved)
assert(Link.write(own .. "/tag", "+demo | "))
assert(Link.write(assert(fresh[2]) .. "/ctl", "run cosmic /use/agent.tl"))
for _, column in ipairs(columns()) do
  if column.id == fresh[2] then agent = assert(column.windows[1]) end
end
assert(Link.write(agent .. "/tag", "+demo-agent | "))
assert(Link.write(own .. "/ctl", "view\nline"))
local total = tostring(#steps)
show("# Work with an agent\n\nI show you " .. total .. " steps, with the windows here. Press Next for each.\n\nThe agent is a script for now, with fixed answers.", "[Next](!next) [Close](!close)")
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
    step.run()
    if at < #steps then
      show(said, "[Next](!next) [Close](!close)")
    else
      show(said .. "\n\n**Now you.** Select something in `demo.md`, type, and press Enter.", "[Close the demo](!close)")
    end
  end
end
