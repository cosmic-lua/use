--- The windows that a program prints to, and those with a console, where the text that the person types goes to the program (lib/cons.tl).
--- If another change moves the text, `Texts.console_moved` (texts.tl) moves the start of the typed text.

local Cons = require("lib.cons")
local Fs = require("cosmic.fs")
local Model = require("apps.windows.model")
local String = require("cosmic.string")
local Texts = require("apps.windows.texts")
local Updates = require("lib.updates")

local type Part = Model.Part
local going <const> = Model.going
local MOST <const> = Model.MOST

local record Consoles end

--- Changes the text of a console: `now` replaces `was` at the byte `at`. `sent` is whether it is a text for the program, and not one from it. The page
--- does not get the change yet.
function Consoles.puts(window: Part, at: integer, was: string, now: string, sent?: boolean)
  if was == now then return end
  local its: Updates.Change = { at = at, was = was, now = now }
  window.body = window.body:sub(1, at - 1) .. now .. window.body:sub(at + #was)
  if sent ~= true then
    window.console = assert(window.console) + #now - #was
    for _, one in ipairs(assert(window.cons).sent) do
      one.at = one.at + #now - #was
    end
  end
  assert(window.updates):took(window.body, its)
  if not (Updates.shifted(window.steps or {}, its, false) and Updates.shifted(window.undone or {}, its, true)) then
    window.steps, window.undone = nil, nil
    Model.offer(window)
  end
  going.unkept = true
end

--- Adds output to a console, before the text that the person types.
local function console_adds(window: Part, said: string)
  local start, updates = assert(window.console), window.updates or Updates.new()
  window.updates = updates
  said = (if window.returned == true then "\r" else "" end) .. said
  -- A `\r` at the end can be the first half of a line break.
  window.returned = String.ends_with(said, "\r")
  said = said:gsub("\r+$", ""):gsub("\r+\n", "\n")
  -- The command `clear` prints this.
  local cleared = said:match("^.*\27%[2J(.*)$")
  said = cleared or said
  -- The first byte that goes, and the number of bytes from there.
  local from, count = 1, if cleared ~= nil then start else 0 end
  if cleared == nil and said:find("^[^\n]*\r") ~= nil then
    from = #(window.body:sub(1, start):match("^.*\n") or "") + 1
    count = start - from + 1
  end
  said = said:gsub("[^\n]*\r", "")
  if #said > MOST.body // 2 then said = String.as_utf8(said:sub(-MOST.body // 2)) end
  Consoles.puts(window, from, window.body:sub(from, from + count - 1), "")
  start = assert(window.console)
  if start + #said > MOST.body then
    local kept = window.body:sub(1, start):sub(-MOST.body // 2):gsub("^[\x80-\xBF]+", "")
    Consoles.puts(window, 1, window.body:sub(1, start - #kept), "")
    start = assert(window.console)
    count = 1
  end
  Consoles.puts(window, start + 1, "", said)
  if count > 0 or assert(window.console) < #window.body then
    Texts.sent_body(window)
  elseif said ~= "" then
    Texts.sent_body(window, said)
  end
end

--- Returns the console of a window that has a field for messages.
function Consoles.field(window: Part): Cons
  if window.cons == nil or not window.cons!.field then
    if window.cons ~= nil then window.cons!:close() end
    window.cons, window.console = Cons.new(false, window.rendered, window.early or {}), nil
    window.early = nil
  end
  return window.cons!
end

--- Returns what was sent to the program of a window. If no program reads there yet, the window becomes a console, with the output point at the end of
--- its text.
function Consoles.of(window: Part): Cons
  if window.input == true then return Consoles.field(window) end
  if window.cons == nil then
    local file = window.running == nil and Fs.basename(window.holds or "+"):sub(1, 1) ~= "+"
    window.cons, window.console = Cons.new(file, window.rendered), #window.body
    window.updates = window.updates or Updates.new()
    window.old, window.rendered, window.early = nil, false, nil
    Texts.stated(window)
    Model.offer(window)
  end
  return window.cons!
end

--- Makes a window that shows a file that again, if no program uses its console now.
function Consoles.rests(window: Part, cons: Cons)
  if cons.readers > 0 or cons.hold or cons.field or not cons.guest or window.cons ~= cons then
    return
  end
  window.cons, window.console, window.rendered = nil, nil, cons.rendered
  cons:close()
  Texts.stated(window)
  Model.offer(window)
  Texts.sent_body(window)
end

--- Ends the console or the field of a program, whose window is a plain text again. With `stays`, the window keeps it, and what the program has not read
--- waits for its next start.
function Consoles.ends(window: Part, stays: boolean)
  window.early = nil
  local cons = window.cons
  if stays then
    window.cons = if cons ~= nil then cons:again() else nil end
  else
    window.input, window.cons, window.console = nil, nil, nil
    if cons ~= nil then cons:close() end
  end
end

--- Starts the program of a console again if it has ended.
function Consoles.wakes(window: Part)
  local its = window.resumes
  window.wakes = true
  if window.running == nil and its ~= nil then going.starts(window, its) end
end

--- Sends a text to the program that reads `cons`. It goes in before the draft of the person.
function Consoles.sends(window: Part, text: string)
  if text == "" then return end
  local cons, said = assert(window.cons), String.as_utf8(text):gsub("\r\n?", "\n")
  -- The answer, and the next text, start on a line of their own.
  if not String.ends_with(said, "\n") then said = said .. "\n" end
  local at = cons:draft(assert(window.console))
  Consoles.puts(window, at + 1, "", said, true)
  cons:send(at + #said, cons.hold)
  if at + #said == #window.body then Texts.sent_body(window, said) else Texts.sent_body(window) end
  Consoles.wakes(window)
end

function Consoles.add_output(window: Part, text: string)
  if window.old == true then
    Texts.set_body(window, String.as_utf8(text), true)
    return
  end
  local first = window.body == ""
  local said = String.as_utf8(text)
  if window.console ~= nil then
    console_adds(window, said)
    return
  end
  if #window.body + #said > MOST.body then
    Texts.set_body(window, String.as_utf8((window.body .. said):sub(-MOST.body // 2)))
  else
    window.body = window.body .. said
    going.unkept = true
    Texts.sent_body(window, said)
    -- Fast output is drawn only a few times each second.
    if first then
      Texts.drawn(window)
    elseif window.rendered then
      Texts.caught_up(window, true)
    elseif Texts.outline_shows(window) then
      Texts.colored(window)
    end
  end
end

return Consoles
