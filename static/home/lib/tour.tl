--- Runs a part of the guide as a tour: the program shows an action in the windows of the page, the person does it too, and the tour goes on when it sees
--- that. lib/tour_windows.tl is a part. A new part needs only such a list of steps.
---
--- A tour has its own columns and its own folder, ~/tour, or ~/tour2 if the person has a folder of that name. So everything in that folder is from the
--- tour. At the end it closes all of it and restores the columns that were there. The file ~/.tour.json says what there is to restore. It also helps the next tour
--- if this one ended without that, as when the machine starts again.

local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Signal = require("cosmic.signal")
local State = require("lib.state")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Win = require("lib.win")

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
  --- `page` is the text to read after the steps, a file in /use/guide.
  record Part
    title: string
    page: string
    steps: {Step}
  end
  --- The functions below take the id of a window, or the name of one in the folder of the tour, such as `+date`. The person can close and change
  --- each window at any time, so no function fails if a window is gone.
  ---
  --- Shows the file `plan.md` with its first text in the column of the exercises. Afterwards `plan.md` names its window, even if the person changed the
  --- name in its tag. Returns the id of the window.
  plan: function(): string
  --- Runs `words` in the folder of the tour, in a window in the column of the exercises. Returns the id of the window.
  start: function(words: string): string
  --- Brings a window into view on a page that shows only one column, such as that of a phone. Does nothing on another page.
  look: function(name: string)
  --- Clicks the command `word` in the tag of a window. The right side of the tag says so.
  press: function(name: string, word: string)
  --- Types `words` after the bar of the tag of a window, letter by letter.
  type: function(name: string, words: string)
  --- Types `words` in the same way, and presses Enter.
  line: function(name: string, words: string)
  --- Presses Tab at the end of the tag of a window.
  complete: function(name: string)
  --- Writes to the file `file` of a window, such as `ctl`.
  write: function(name: string, file: string, data: string)
  --- Return the text and the tag of a window, or "" if there is no such window. The text of an output, such as `+grep`, is that of all its windows,
  --- also of `+grep2`: a person who runs a command soon after the tour gets a second one.
  body: function(name: string): string
  tag: function(name: string): string
  --- Returns whether a window shows rendered text.
  rendered: function(name: string): boolean
  --- Makes the folder `name` in the home folder if it is not there.
  folder: function(name: string)
  --- Closes the windows with these names.
  close: function(names: {string})
  --- Gives the person time to see what happened.
  pause: function()
  --- Waits until `is` returns true, for at most `seconds`. Returns whether it did.
  wait: function(is: function(): boolean, seconds: integer): boolean
  --- Runs the parts from number `first` on, until the person stops.
  run: function(parts: {Part}, first: integer)
end

--- What a tour leaves to restore, as in ~/.tour.json.
local record Left
  --- The process of the tour.
  pid: integer
  --- The name of its folder.
  folder: string
  --- The layout of the page before the tour.
  layout: string
  --- The windows that do not need to have a name in the folder.
  windows: mut {string}
end

local own = Win.own
local RECORD <const> = Own.HOME .. "/.tour.json"
local TEXT <const> = [[# A weekend away

We leave on Friday and come home on Sunday.

## Bring

- tickets
- a map
- snacks
]]
--- The length of a pause in milliseconds. The tests use a shorter one.
local PAUSE <const> = math.tointeger(tonumber(Env.get("TOUR_PAUSE") or "")) or 900

--- The name of the folder, the column of the exercises and the id of the plan's window.
local folder, column, plan = "tour", "", ""
--- Whether the page shows only one column.
local narrow = false
local left: Left? = nil
--- Whether the tour ends, and the number of its writes that have no answer yet.
local ended, writes = false, 0

--- Calls `does`, a change of the windows. The steps stop here when the tour ends, so that they open nothing after `restore`.
local function changes(does: function())
  while ended do assert(Clock.sleep(Clock.seconds(60))) end
  writes = writes + 1
  does()
  writes = writes - 1
end

--- Writes to a file of the windows (lib/win.tl).
local function write(path: string, data: string)
  changes(function() local _, _ = Win.write(path, data) end)
end

--- Brings a window or a column into view.
local function bring(id: string)
  changes(function() local _, _ = Win.act(id, "show") end)
end

local function read(path: string): string
  local text, _ = Win.read(path)
  return text or ""
end

--- Returns what names a window in a path.
local function at(name: string): string
  if name == "plan.md" then return plan end
  if name:sub(1, 1) ~= "+" then return name end
  local its = Win.find("~/" .. folder .. "/" .. name)
  return if its ~= nil then its.id else "none" end
end

--- Returns the ids of the windows whose name matches the pattern `like`.
local function windows(like: string): {string}
  local out: mut {string} = {}
  local all, _ = Win.all()
  for _, one in ipairs(all or {}) do
    if one.id ~= own and one.name:find(like) ~= nil then out[#out + 1] = one.id end
  end
  return out
end

--- Returns the ids of the windows with the output `name`. A command that runs while its earlier output is not at its end gets one with a number, such
--- as `+grep2`.
local function outputs(name: string): {string}
  return windows("^" .. folder .. "/%" .. name .. "%d*$")
end

--- Replaces the tag of a window.
local function retag(id: string, tag: string)
  write(id .. "/ctl", "tag " .. tag)
end

--- Notes that the window `id` belongs to the tour.
local function mine(id: string)
  local all = assert(left)
  all.windows[#all.windows + 1] = id
  assert(Fs.write(RECORD, assert(Json.encode_any(all))))
end

function Tour.folder(name: string)
  local _, _ = Fs.mkdirs(Own.HOME .. "/" .. name)
end

function Tour.pause() assert(Clock.sleep(Clock.ms(PAUSE))) end

function Tour.wait(is: function(): boolean, seconds: integer): boolean
  for _ = 1, seconds * 10 do
    if is() then return true end
    assert(Clock.sleep(Clock.ms(100)))
  end
  return is()
end

function Tour.write(name: string, file: string, data: string)
  write(at(name) .. "/" .. file, data)
end

function Tour.body(name: string): string
  if name:sub(1, 1) ~= "+" then return read(at(name) .. "/body") end
  local out: mut {string} = {}
  for _, id in ipairs(outputs(name)) do
    out[#out + 1] = read(id .. "/body")
  end
  return table.concat(out)
end

function Tour.tag(name: string): string return read(at(name) .. "/tag") end

function Tour.rendered(name: string): boolean
  local its = Win.find(at(name))
  return its ~= nil and its.rendered
end

function Tour.close(names: {string})
  for _, name in ipairs(names) do
    for _, id in ipairs(if name:sub(1, 1) == "+" then outputs(name) else { at(name) } end) do
      write(id .. "/ctl", "delete")
    end
  end
end

function Tour.look(name: string)
  if not narrow then return end
  bring(at(name))
  Tour.pause()
end

function Tour.plan(): string
  local name = folder .. "/plan.md"
  local tag = Tour.tag(plan)
  local called, bar = tag:match("^%s*([^%s|]*)[^|]*(|?)")
  -- With another name and another text, the window is the person's now.
  if tag == "" or (called ~= name and Tour.body(plan) ~= TEXT) then
    Tour.folder(folder)
    write(own .. "/ctl", "new ~/" .. name)
    local its = Win.find("~/" .. name)
    if its ~= nil then
      plan = its.id
      mine(plan)
    end
  elseif called ~= name or bar == "" then
    retag(plan, name .. " Get Del | ")
  end
  local path = Own.HOME .. "/" .. name
  if Fs.read(path) ~= TEXT then
    local _, _ = Fs.write(path, TEXT)
  end
  write(plan .. "/ctl", "move " .. column .. "\nline")
  if Tour.body(plan) ~= TEXT then write(plan .. "/ctl", "get") end
  write(plan .. "/ctl", "view")
  return plan
end

function Tour.start(words: string): string
  local id = ""
  local from = Tour.plan()
  changes(function()
    local its, _ = Win.start(words, from, column)
    id = its or ""
  end)
  if id ~= "" then mine(id) end
  return id
end

function Tour.press(name: string, word: string)
  Tour.look(name)
  Tour.write(name, "status", "*I click* `" .. word .. "`")
  Tour.pause()
  Tour.write(name, "ctl", "press " .. word)
  Tour.write(name, "status", "")
  Tour.pause()
end

function Tour.type(name: string, words: string)
  Tour.look(name)
  local _, _ = Win.type(at(name), words, true)
  Tour.pause()
end

function Tour.line(name: string, words: string)
  Tour.type(name, words)
  -- The bar is empty after a line, as it is for the person.
  Tour.write(name, "ctl", "start-in " .. column .. " " .. words .. "\nline")
  Tour.pause()
end

function Tour.complete(name: string)
  local tag = Tour.tag(name)
  Tour.write(name, "ctl", "complete " .. assert(Json.encode({ at = utf8.len(tag) or #tag, tag = tag, how = "next" })))
  Tour.pause()
end

--- Replaces the text of the window of the tour. A link such as `[Skip](!next)` is a button, and a press on it comes back as an event.
local function show(text: string) write(own .. "/body", text .. "\n") end

--- Closes what a tour made, and restores the layout. A window or a file that became the person's stays. The record goes last, because the next tour
--- waits for that.
local function restore(all: Left)
  local function closes(id: string)
    local _, _ = Win.write(id .. "/ctl", "delete")
  end
  for _, id in ipairs(all.windows) do
    local name = read(id .. "/tag"):match("^%s*([^%s|]*)") or ""
    -- The shell can be in another folder.
    if String.starts_with(name, all.folder .. "/") or Fs.basename(name):sub(1, 1) == "+" or read(id .. "/body") == TEXT then
      closes(id)
    end
  end
  for _, id in ipairs(windows("^" .. all.folder .. "/%+")) do
    closes(id)
  end
  local path = Own.HOME .. "/" .. all.folder
  local _, _ = Fs.remove(path .. "/plan.md")
  local names, _ = Fs.list(path)
  if names ~= nil and #names == 0 then local _, _ = Fs.remove_tree(path) end
  local _, _ = Win.write("columns/layout", all.layout)
  local _, _ = Fs.remove(RECORD)
end

--- Ends the tour before this one, because two would show their steps at the same time.
local function alone()
  for _, id in ipairs(windows("%+Guide%d*$")) do
    write(id .. "/ctl", "delete")
  end
  local text, _ = Fs.read(RECORD)
  local old, _ = Json.decode_object(text or "")
  if old == nil then return end
  local pid = Json.integer_of(old["pid"]) or 0
  -- The tour can still be at work on this.
  Tour.wait(function(): boolean
    -- A new machine gives the same numbers again.
    if pid <= 0 or pid == sys.getpid() then return true end
    local runs, _ = sys.kill(pid, 0)
    return runs == false or Fs.stat(RECORD) == nil
  end, 10)
  if Fs.stat(RECORD) == nil then return end
  local ids: mut {string} = {}
  for _, id in ipairs(Json.array_of(old["windows"]) or {}) do
    ids[#ids + 1] = Json.string_of(id) or ""
  end
  restore({ pid = pid, folder = Json.string_of(old["folder"]) or "tour", layout = Json.string_of(old["layout"]) or "", windows = ids })
end

--- Makes the folder and the columns of the tour.
local function begin()
  alone()
  local count = 1
  while Fs.lstat(Own.HOME .. "/" .. folder) ~= nil or #windows("^" .. folder .. "/") > 0 do
    count = count + 1
    folder = "tour" .. tostring(count)
  end
  left = { pid = assert(sys.getpid()), folder = folder, layout = assert(Win.read("columns/layout")), windows = {} }
  assert(Fs.write(RECORD, assert(Json.encode_any(left!))))
  -- An old column of a tour can still have the name of the folder.
  local first = Win.column(folder)
  column = Win.column(folder)
  write(own .. "/ctl", "view\nmove " .. first)
  show("# The guide\n\nI do something in the windows here, and then you do it.")
  bring(column)
  bring(first)
  Tour.plan()
  Tour.pause()
  local layout, _ = Json.decode_array(read("columns/layout"))
  local seen = 0
  for _, row in ipairs(layout or {}) do
    if (Json.object_of(row) or {})["seen"] == true then seen = seen + 1 end
  end
  narrow = seen == 1
end

--- Shows the steps, one after the other. `press` waits for the name of a button, for at most the time that it gets.
local function steps(parts: {Tour.Part}, first: integer, press: function(timeout?: integer): string)
  local number, step = first, 1
  while true do
    local part = parts[number]!
    local one = part.steps[step]
    if one == nil then
      bring(own)
      local after = parts[number + 1]
      show("# " .. part.title .. ": done\n\nTo read more about this, open [guide/" .. part.page .. "](/use/guide/" .. part.page .. ").\n\n" .. (if after ~= nil then "[Next part: " .. after.title .. "](!next) " else "The next parts of the guide are texts: see [the list](~/home.md).\n\n" end) .. "[Back](!back) [Close](!stop)")
      State.done()
      local pressed = ""
      while pressed ~= "back" and (pressed ~= "next" or after == nil) do pressed = press() end
      if pressed == "next" then
        number, step = number + 1, 1
        for _, id in ipairs(windows("^" .. folder .. "/%+")) do
          write(id .. "/ctl", "delete")
        end
      else
        step = #part.steps
      end
      continue
    end
    --- Shows the step with `more`. The texts say `tour/` for the folder.
    local function says(more: string)
      show("# " .. part.title .. ", " .. tostring(step) .. " of " .. tostring(#part.steps) .. ": " .. one.title .. "\n\n" .. ((one.text .. "\n\n" .. more):gsub("tour/", folder .. "/")))
    end
    says("*Watch.* [Stop](!stop)")
    State.working(one.title)
    bring(own)
    Tour.pause()
    Tour.pause()
    one.show()
    -- What the person pressed during the show was about the step before.
    while press(0) ~= "" do end
    if narrow then bring(own) end
    says("**Now you.** " .. one.now .. (if narrow then " A press on its name, or a swipe, leads to the window." else "" end) .. "\n\n[Show me again](!again) " .. (if step > 1 then "[Back](!back) " else "" end) .. "[Skip](!next) [Stop](!stop)")
    State.blocked("your turn")
    while true do
      local pressed = press(Clock.ms(250))
      if pressed == "again" then
        break
      elseif pressed == "back" and step > 1 then
        step = step - 1
        break
      elseif pressed == "next" then
        step = step + 1
        break
      elseif one.done() then
        says("**Yes, that is it.**")
        Tour.pause()
        step = step + 1
        break
      end
    end
  end
end

function Tour.run(parts: {Tour.Part}, first: integer)
  Poll.run(function()
    local guard = assert(Signal.guard())
    --- Ends the tour. `by_button` is false for `Stop` and `Del` in the tag, and if another line runs in the window of the tour: the window then stays, or
    --- is gone already.
    local function ends(by_button: boolean)
      if ended then return end
      ended = true
      for _ = 1, 100 do
        if writes == 0 then break end
        assert(Clock.sleep(Clock.ms(20)))
      end
      -- If the program of the windows has ended, the next tour restores the page.
      if left ~= nil and Win.read("index") ~= nil then restore(left!) end
      if by_button then
        local _, _ = Win.write(own .. "/ctl", "delete")
      else
        local _, _ = Win.write(own .. "/body", "The guide has ended.\n")
      end
      Proc.exit(0)
    end
    Poll.spawn(function()
      if guard:wait() ~= nil then ends(false) end
    end)
    local presses: Channel.Queue<string> = Channel.new({ capacity = 16, overflow = "drop_oldest" })
    local events = Win.events()
    Poll.spawn(function()
      for event in events do
        local text = Json.string_of(event["text"])
        if event["kind"] == "press" and text ~= nil then
          if text == "stop" then ends(true) end
          local _, _ = presses:try_send(text)
        end
      end
      -- The window is closed, or the program of the windows has ended.
      ends(false)
    end)
    begin()
    steps(parts, first, function(timeout?: integer): string
      local got, _ = presses:receive(timeout)
      return if got == nil or got == false then "" else got end
    end)
  end)
end

return Tour
