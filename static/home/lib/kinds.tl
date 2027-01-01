--- Reads the person's file `kinds.tl`, which sets how a window shows each kind of file.

local Data = require("lib.data")
local Shape = require("cosmic.shape")
local String = require("cosmic.string")

local record Kinds
  --- One end of a file name, how to show such a file, and the line in the file.
  record Kind
    ending: string
    how: string
    line: integer
  end
  --- The result of reading the file.
  record Read
    kinds: {Kind}
    --- The errors, each with its line.
    faults: {string}
  end
end

--- Reads the kinds from `text`. With `came`, the text of the original file, an error is that `text` lacks a kind of it.
function Kinds.read(text: string, came?: string): Kinds.Read
  local file = Data.file("kinds.tl", text, Shape.map(Shape.string))
  if came ~= nil and #file.faults == 0 then
    file:complete(Data.file("kinds.tl", came, Shape.map(Shape.string)).values, "original.kinds")
  end
  local out: mut {Kinds.Kind} = {}
  for _, ending in ipairs(file:names()) do
    local how = file.values[ending]
    if how is string then
      out[#out + 1] = { ending = ending:lower(), how = how, line = file.lines[ending] or 1 }
    end
  end
  return { kinds = out, faults = file:sorted() }
end

--- Returns how to show the file `name`, or "" for its source. The longest end has priority, and then the last line.
function Kinds.of(all: {Kinds.Kind}, name: string): string
  local best, how = 0, ""
  for _, one in ipairs(all) do
    if #one.ending >= best and String.ends_with(name:lower(), one.ending) then
      best, how = #one.ending, one.how
    end
  end
  return how
end

return Kinds
