--- Runs a part of the guide as a tour: the program shows an action in the windows of the page, the person does it too, and the tour goes on when it sees
--- that. lib/tour_windows.tl is a part. A new part needs only such a list of steps.
---
--- A tour has its own folder, ~/tour, and its own columns. At the end it closes both and restores the columns that were there.

local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("lib.link")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Signal = require("cosmic.signal")
local State = require("lib.state")
local String = require("cosmic.string")

local record Tour
  --- A step: its title, a text of one or two sentences, what the program shows, what the person does then, and whether they did it. The tour asks `done`
  --- again and again. `show` can run more than once, and in any order, so it also makes what the step needs.
  record Step
    title: string
    text: string
    show: function()
    now: string
    done: function(): boolean
  end
  --- `page` is the text to read after the steps, a file in ~/guide.
  record Part
    title: string
    page: string
    steps: {Step}
  end
  --- The file of the exercises, as a name for the functions below. Its window opens with `plan`.
  PLAN: string
  --- Shows the plan with its first text in the column of the exercises. Returns the id of its window.
  plan: function(): string
  --- Starts the app or the line `words` in the folder of the tour, in a new window in the column of the exercises. Returns the id of the window.
  start: function(words: string): string
  --- Brings the window `name` into view on a page that shows only one column, such as that of a phone. Does nothing on another page.
  look: function(name: string)
  --- Clicks the command `word` in the tag of the window `name`. The right side of the tag says so.
  press: function(name: string, word: string)
  --- Types `words` in the tag of the window `name`, and presses Enter.
  line: function(name: string, words: string)
  --- Presses Tab at the end of the tag of the window `name`.
  complete: function(name: string)
  --- Writes to a file of a window, such as `ID/ctl`. The person can have closed the window, so an error does not matter.
  write: function(path: string, data: string)
  --- Return the text and the tag of the window `name`, or "" if there is no such window.
  body: function(name: string): string
  tag: function(name: string): string
  --- Returns whether the window `name` shows rendered text.
  rendered: function(name: string): boolean
  --- Closes the windows with these names.
  close: function(names: {string})
  --- Gives the person time to see what happened.
  pause: function()
  --- Waits until `is` returns true, for at most ten seconds.
  wait: function(is: function(): boolean)
  --- Runs the parts from number `first` on, until the person stops.
  run: function(parts: {Part}, first: integer)
end

local own = Link.own
local FOLDER <const> = "~/tour/"
local SAVED <const> = Own.HOME .. "/tour/plan.md"
local TEXT <const> = [[# A weekend away

We leave on Friday and come home on Sunday.

## Bring

- tickets
- a map
- snacks
]]

Tour.PLAN = FOLDER .. "plan.md"

--- The column of the exercises.
local column = ""
--- Whether the page shows only one column.
local narrow = false

--- The length of a pause in milliseconds. The tests use a shorter one.
local PAUSE <const> = math.tointeger(tonumber(Env.get("TOUR_PAUSE") or "")) or 900

function Tour.pause() assert(Clock.sleep(Clock.ms(PAUSE))) end

function Tour.write(path: string, data: string)
  local _, _ = Link.write(path, data)
end

local function read(path: string): string
  local text, _ = Link.read(path)
  return text or ""
end

function Tour.body(name: string): string return read(name .. "/body") end

function Tour.tag(name: string): string return read(name .. "/tag") end

function Tour.rendered(name: string): boolean
  local state, _ = Json.decode_object(read(name .. "/ctl"))
  return state ~= nil and state["rendered"] == true
end

function Tour.close(names: {string})
  for _, name in ipairs(names) do
    Tour.write(name .. "/ctl", "del")
  end
end

function Tour.wait(is: function(): boolean)
  for _ = 1, 100 do
    if is() then return end
    assert(Clock.sleep(Clock.ms(100)))
  end
end

function Tour.plan(): string
  local id = assert(Link.write(own .. "/ctl", "new " .. Tour.PLAN))
  Tour.write(id .. "/ctl", "move " .. column)
  -- The file stays as it is. Only the window gets the first text back.
  if Tour.body(id) ~= TEXT then Tour.write(id .. "/body", TEXT) end
  Tour.write(id .. "/ctl", "view")
  return id
end

function Tour.start(words: string): string
  return assert(Link.write(Tour.plan() .. "/ctl", "start-in " .. column .. " " .. words))
end

function Tour.look(name: string)
  if not narrow then return end
  Tour.write(name .. "/ctl", "show")
  Tour.pause()
end

function Tour.press(name: string, word: string)
  Tour.look(name)
  Tour.write(name .. "/status", "*I click* `" .. word .. "`")
  Tour.pause()
  Tour.write(name .. "/ctl", "press " .. word)
  Tour.write(name .. "/status", "")
  Tour.pause()
end

function Tour.line(name: string, words: string)
  Tour.look(name)
  local _, _ = Link.type(name, words, true)
  Tour.pause()
  Tour.write(name .. "/ctl", "run " .. words)
  Tour.pause()
end

function Tour.complete(name: string)
  local tag = Tour.tag(name)
  Tour.write(name .. "/ctl", "complete " .. assert(Json.encode({ at = utf8.len(tag) or #tag, tag = tag, how = "next" })))
end

--- Replaces the text of the window of the tour. A link such as `[Skip](!next)` is a button, and a press on it comes back as an event.
local function show(text: string) Tour.write(own .. "/body", text .. "\n") end

--- Returns the ids of the windows whose name matches the pattern `like`, each with its name.
local function windows(like: string): {{id: string, name: string}}
  local out: mut {{id: string, name: string}} = {}
  for line in String.lines(read("")) do
    local id = line:match("^%S+")
    local name = if id ~= nil and id ~= own then Tour.tag(id):match("^%s*([^%s|]+)") else nil end
    if id ~= nil and name ~= nil and name:find(like) ~= nil then
      out[#out + 1] = { id = id, name = name }
    end
  end
  return out
end

--- Runs the tour. `before` is the layout to restore.
local function tour(parts: {Tour.Part}, first: integer, before: string)
  local guard = assert(Signal.guard())
  -- The person ends the tour with `Stop`, with `Del` or with its own button.
  local function ends()
    for _, one in ipairs(windows("^tour/%+")) do
      Tour.write(one.id .. "/ctl", "del")
    end
    Tour.close({ Tour.PLAN })
    if Fs.read(SAVED) == TEXT then
      local _, _ = Fs.remove(SAVED)
      local folder = Fs.dirname(SAVED)
      -- The person can have made files there.
      local left, _ = Fs.list(folder)
      if left ~= nil and #left == 0 then local _, _ = Fs.remove_tree(folder) end
    end
    Tour.write("page/layout", before)
    Tour.write(own .. "/ctl", "del")
    Proc.exit(0)
  end
  Poll.spawn(function()
    if guard:wait() ~= nil then ends() end
  end)
  local presses: Channel.Queue<string> = Channel.new({ capacity = 16, overflow = "drop_oldest" })
  local events = assert(Link.follow(own))
  Poll.spawn(function()
    for event in events do
      local text = Json.string_of(event["text"])
      if event["kind"] == "press" and text ~= nil then local _, _ = presses:try_send(text) end
    end
  end)

  local at, step = first, 1
  while true do
    local part = parts[at]!
    local one = part.steps[step]
    if one == nil then
      local after = parts[at + 1]
      show("# " .. part.title .. ": done\n\n[guide/" .. part.page .. "](~/guide/" .. part.page .. ") has the rest of this part.\n\n" .. (if after ~= nil then "[Next part: " .. after.title .. "](!next) " else "This is the last part that is a tour. [The list of all parts](~/home.md) has the others.\n\n" end) .. "[Back](!back) [Close](!stop)")
      State.done()
      -- The next press decides.
      while true do
        local press = presses:receive()
        if press == "stop" or press == nil or press == false then
          ends()
        elseif press == "next" and after ~= nil then
          at, step = at + 1, 1
          break
        elseif press == "back" then
          step = #part.steps
          break
        end
      end
      continue
    end
    local head = "# " .. part.title .. ", " .. tostring(step) .. " of " .. tostring(#part.steps) .. ": " .. one.title .. "\n\n" .. one.text .. "\n\n"
    show(head .. "*Watch.*")
    State.working(one.title)
    Tour.write(own .. "/ctl", "show")
    Tour.pause()
    Tour.pause()
    one.show()
    -- What the person pressed during the show was about the step before.
    while presses:len() > 0 do
      local _, _ = presses:receive()
    end
    if narrow then Tour.write(own .. "/ctl", "show") end
    show(head .. "**Now you.** " .. one.now .. (if narrow then " A press on its name, or a swipe, leads to the window." else "" end) .. "\n\n[Show me again](!again) " .. (if step > 1 then "[Back](!back) " else "" end) .. "[Skip](!next) [Stop](!stop)")
    State.blocked("your turn")
    while true do
      local press = presses:receive(Clock.ms(250))
      if press == "stop" or press == false then
        ends()
      elseif press == "again" then
        break
      elseif press == "back" and step > 1 then
        step = step - 1
        break
      elseif press == "next" or one.done() then
        if press ~= "next" then
          show(head .. "**Yes, that is it.**")
          Tour.pause()
        end
        step = step + 1
        break
      end
    end
  end
end

--- Ends another tour, because it uses the same windows.
local function alone()
  for _, one in ipairs(windows("%+Guide%d*$")) do
    Tour.write(one.id .. "/ctl", "del")
    Tour.wait(function(): boolean return Tour.tag(one.id) == "" and Tour.tag(Tour.PLAN) == "" end)
  end
end

function Tour.run(parts: {Tour.Part}, first: integer)
  alone()
  local before = assert(Link.read("page/layout"))
  if Fs.stat(SAVED) == nil then
    assert(Fs.mkdirs(Fs.dirname(SAVED)))
    assert(Fs.write(SAVED, TEXT))
  end
  local left = assert(Link.write("page/ctl", "newcol"))
  column = assert(Link.write("page/ctl", "newcol"))
  Tour.write(own .. "/ctl", "view\nmove " .. left)
  Tour.write(column .. "/ctl", "show")
  Tour.write(left .. "/ctl", "show")
  show("# The guide\n\nI do something in the windows here, and then you do it.")
  Tour.plan()
  Tour.pause()
  local layout, _ = Json.decode_array(read("page/layout"))
  local seen = 0
  for _, row in ipairs(layout or {}) do
    if (Json.object_of(row) or {})["seen"] == true then seen = seen + 1 end
  end
  narrow = seen == 1
  Poll.run(function() tour(parts, first, before) end)
end

return Tour
