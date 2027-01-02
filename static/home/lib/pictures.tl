--- Pictures of what the person sees, as files. The names are those of rio(4) in Plan 9: /dev/screen is a picture of the page, and /dev/window is one of the window of the
--- program that reads it. Each window has the file `window` too (lib/acme.tl). A picture is a PNG, with one pixel for each point of the page.
---
---     cp /dev/screen page.png
---
--- The program of the windows serves these files, because only its host draws. Each read asks the host for a new picture, by the message `screen` of
--- lib/host.tl ([`Asks`]).

local Able = require("lib.able")
local Asks = require("lib.asks")
local Codec = require("cosmic.codec")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")

local record Pictures
  --- The paths of the two files.
  SCREEN: string
  WINDOW: string

  --- What [`Pictures.serve`] returns.
  record Served
    --- Ends the files.
    close: function()
  end
end

Pictures.SCREEN, Pictures.WINDOW = "/dev/screen", "/dev/window"

--- Returns whether a window cannot show the file `path`, because it would wait for the host.
function Pictures.waits(path: string): boolean
  return path == Pictures.SCREEN or path == Pictures.WINDOW
end

--- Returns the window of the program with the number `pid`: that of the line that started it. `windows` has the window of each line, by its number.
local function window_of(pid: integer?, windows: function(pid: integer): string?): string?
  local now = pid
  -- A program that is its own ancestor cannot be, but the numbers are from different moments.
  for _ = 1, 100 do
    if now == nil or now <= 1 then return nil end
    local id = windows(now)
    if id ~= nil then return id end
    local text, _ = Fs.read("/prog/" .. tostring(now) .. "/status")
    local status, _ = Json.decode_object(text or "")
    now = Json.integer_of((status or {})["parent"])
  end
  return nil
end

--- Returns a picture of the window `id`, or of the page without an id, as PNG.
function Pictures.take(asks: Asks.Asks, id?: string): (string) | (nil, Failure)
  local can, lacks = Able.does("screen")
  if can == nil then return nil, lacks end
  local answer, why = asks:ask({ kind = "screen", id = id })
  if answer == nil then return nil, why end
  return Codec.unbase64(Json.string_of(answer["data"]) or "")
end

--- Serves both files, in a task of [`Poll.run`]. `windows` returns the window whose line is the program with that number.
function Pictures.serve(asks: Asks.Asks, windows: function(pid: integer): string?): (Pictures.Served) | (nil, Failure)
  local screen, unseen = Directory.serve(Pictures.SCREEN, function(path: string): Directory.File?
    return if path == "" then { read = function(): (string) | (nil, Failure) return Pictures.take(asks) end } else nil end
  end)
  if screen == nil then return nil, unseen end
  local window, unmade = Directory.serve(Pictures.WINDOW, function(path: string, user: string): Directory.File?
    if path ~= "" then return nil end
    return { read = function(): (string) | (nil, Failure)
      local id = window_of(math.tointeger(tonumber(user)), windows)
      if id == nil then
        return nil, Failure.new("this program has no window. /dev/screen is the whole page, and /mnt/acme/ID/window is another window")
      end
      return Pictures.take(asks, id)
    end }
  end)
  if window == nil then
    screen:close()
    return nil, unmade
  end
  return { close = function()
    screen:close()
    window:close()
  end }
end

return Pictures
