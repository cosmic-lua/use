--- Reads the person's file `kinds.txt`, which sets how a window shows each kind of file.

local String = require("cosmic.string")

local record Kinds
  --- One end of a file name, how to show such a file, and the line in the file.
  record Kind
    ending: string
    how: string
    line: integer
  end
end

--- Reads `text`: each line has the ends of file names, then how to show such a file.
function Kinds.read(text: string): {Kinds.Kind}
  local out: mut {Kinds.Kind} = {}
  local n = 0
  for line in String.lines(text) do
    n = n + 1
    local words, how = String.trim((line:gsub("#.*$", ""))):match("^(.-)%s+(%S+)$")
    for ending in (words or ""):gmatch("%S+") do
      out[#out + 1] = { ending = ending:lower(), how = how or "", line = n }
    end
  end
  return out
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
