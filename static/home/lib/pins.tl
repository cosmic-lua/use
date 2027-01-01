--- The marks on texts for a program: it reads and writes the files of /mnt/marks, whose `README` lists them. lib/pinned.tl keeps what it read.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Quote = require("lib.quote")
local Service = require("cosmic.service")
local Shape = require("cosmic.shape")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

local record Pins
  enum Kind
    "box"
    "arrow"
    "text"
    "pen"
  end
  enum State
    "open"
    "closed"
  end
  --- A text of a conversation: when it was written, and the name of the agent that wrote it. The person has none.
  record Said
    at: string
    by?: string
    text: string
  end
  --- One shape of a drawing. It has a point of its own, so it stays with its words if others move.
  record Shape
    kind: Kind
    on: Quote.Point
    --- The end of an arrow.
    to?: Quote.Point
    --- The corners of a box, the ends of an arrow, or the place of a text, on the screen where it was drawn. They belong to the `box` of the points.
    points?: {number}
    --- The lines of a pen, as in the attribute `d` of an SVG path.
    pen?: string
    --- The words of a text that is drawn.
    text?: string
    --- The words inside a box or a circle, and those that a line goes through or underlines, as the window showed them. Words that follow each other in a
    --- line of the text are one string.
    encloses?: {string}
    crosses?: {string}
  end
  --- A mark, as each line of JSON has it.
  record Mark
    id: string
    path: string
    state: State
    --- When it was made or drawn again. Its points are in the text of that time.
    at: string
    --- Who made it. The person has no name.
    by?: string
    on: Quote.Point
    --- The drawing. It is empty if nothing is drawn.
    shapes: {Shape}
    --- The conversation.
    said: {Said}
    --- The path of the text as it was at that time (lib/dumps.tl), if its disk keeps the earlier texts.
    dump?: string
    --- The words that the mark suggests for those that it is on. With "", it suggests to delete them.
    edit?: string
  end
  --- What makes a mark. `text` is the first text of its conversation.
  record New
    id?: string
    path: string
    by?: string
    on: Quote.Point
    shapes?: {Shape}
    text?: string
    edit?: string
  end
  --- The folder of the files.
  AT: string
end

Pins.AT = "/mnt/marks"

local MARK <const> = Shape.record_of("Pins.Mark")
--- The time that a program waits for the service, which starts after the windows.
local PATIENCE <const> = Clock.seconds(5)

--- Waits until the service answers. A mount connects again for a look at a file, but not for a write.
local function ready(): (true) | (nil, Failure)
  local ends = Clock.monotonic_ns() + PATIENCE
  while true do
    local there, why = Fs.stat(Pins.AT .. "/index")
    if there ~= nil then return true end
    if Clock.monotonic_ns() > ends or Clock.sleep(Clock.ms(50)) == nil then
      return nil, Failure.new("the service of the marks does not answer: " .. tostring(why))
    end
  end
end

--- Writes `text` to the file `path` of a mark.
local function put(path: string, text: string): (true) | (nil, Failure)
  local ok, why = ready()
  if ok == nil then return nil, why end
  return Fs.append(Pins.AT .. "/" .. path, text)
end

local function decoded(text: string): ({Pins.Mark}) | (nil, Failure)
  local out: mut {Pins.Mark} = {}
  for line in text:gmatch("[^\n]+") do
    local mark, why = MARK:decode_into(line)
    if mark == nil then return nil, why end
    out[#out + 1] = mark
  end
  return out
end

--- Returns `path` as the service has it: without `.`, `..` and empty names.
function Pins.path(path: string): string
  local out: mut {string} = {}
  for part in path:gmatch("[^/]+") do
    if part == ".." then
      table.remove(out)
    elseif part ~= "." then
      out[#out + 1] = part
    end
  end
  return "/" .. table.concat(out, "/")
end

--- Returns the open marks, or the closed ones, the oldest first.
function Pins.all(state: Pins.State): ({Pins.Mark}) | (nil, Failure)
  local ok, late = ready()
  if ok == nil then return nil, late end
  local text, why = Fs.read(Pins.AT .. (if state == "closed" then "/archive/index" else "/index" end))
  if text == nil then return nil, why end
  return decoded(text)
end

--- Returns the mark `id`.
function Pins.one(id: string): (Pins.Mark) | (nil, Failure)
  local ok, late = ready()
  if ok == nil then return nil, late end
  local text, why = Fs.read(Pins.AT .. "/" .. id .. "/mark")
  if text == nil then return nil, why end
  local all, wrong = decoded(text)
  if all == nil then return nil, wrong end
  local mark = all[1]
  if mark == nil then return nil, Failure.new("the mark " .. id .. " is empty") end
  return mark
end

--- Makes a mark, and returns its id.
function Pins.make(mark: Pins.New): (string) | (nil, Failure)
  local data, wrong = Json.encode_any(mark)
  if data == nil then return nil, wrong end
  local ok, late = ready()
  if ok == nil then return nil, late end
  local fd, why, errno = sys.open(Pins.AT .. "/new", sys.O_RDWR)
  if fd == nil then return nil, Failure.of_errno(errno, why) end
  local sent, unsent, code = sys.write(fd, data)
  local id, refused, reason = sys.read(fd, 64)
  local _, _ = sys.close(fd)
  if sent == nil then return nil, Failure.of_errno(code, unsent) end
  if id == nil then return nil, Failure.of_errno(reason, refused) end
  return String.trim(id)
end

--- Gives the mark `id` another point and another drawing.
function Pins.draw(id: string, on: Quote.Point, shapes: {Pins.Shape}): (true) | (nil, Failure)
  local data, wrong = Json.encode_any({ on = on, shapes = Json.array(shapes) })
  if data == nil then return nil, wrong end
  return put(id .. "/mark", data)
end

--- Returns the address of the text of `mark` as it was when the mark was made or drawn, or nil if it was not kept.
function Pins.old(mark: Pins.Mark): string?
  local dump = mark.dump
  if dump == nil then return nil end
  return dump .. (if mark.on.line ~= nil then ":" .. tostring(mark.on.line) else "" end)
end

--- Adds `text` to the conversation of the mark `id`, and opens the mark. Without `by`, the person says it.
function Pins.say(id: string, text: string, by?: string): (true) | (nil, Failure)
  return put(id .. (if by ~= nil then "/as/" .. by else "/said" end), text)
end

--- Closes the mark `id`, or opens it.
function Pins.set(id: string, state: Pins.State): (true) | (nil, Failure)
  return put(id .. "/ctl", "state " .. state .. "\n")
end

--- Deletes the mark `id` with its conversation.
function Pins.delete(id: string): (true) | (nil, Failure)
  local up, late = ready()
  if up == nil then return nil, late end
  local done, why, errno = sys.rmdir(Pins.AT .. "/" .. id)
  if not done then return nil, Failure.of_errno(errno, why) end
  return true
end

--- Calls `told` with the id and the `op` of each change, until this task is cancelled. At the start, and after the service was away, calls it without them:
--- then all marks can be other ones.
function Pins.follow(told: function(id?: string, op?: string))
  repeat
    -- Before the service listens, each try to connect would be an error in the console of a browser.
    local socket = Service.socket("marks")
    local file = if Own.mounts(Pins.AT) or (socket ~= nil and Fs.stat(socket) ~= nil) then Stream.open(Pins.AT .. "/event") else nil end
    if file ~= nil then
      told()
      for line in Stream.lines(file):each() do
        local event, _ = Json.decode_object(line)
        if event ~= nil then told(Json.string_of(event["id"]), Json.string_of(event["op"])) end
      end
      local _, _ = file:close()
    end
  until Clock.sleep(Clock.ms(300)) == nil
end

return Pins
