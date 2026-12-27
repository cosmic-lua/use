--- Reads the file `shortcuts` of the person: a line for each, with keys such as `Cmd+Shift+Z`, and what they do.

local String = require("cosmic.string")

local record Shortcuts
  --- What a text says.
  record Read
    --- What the keys do, by their names.
    does: {string: string}
    --- The lines that say nothing, each with its place.
    faults: {string}
  end
end

--- The order in which the page names what is held down.
local HELD <const>: {string} = { "cmd", "ctrl", "alt", "shift" }
local ALSO <const>: {string: string} = { option = "alt", opt = "alt", command = "cmd", control = "ctrl", up = "arrowup", down = "arrowdown", left = "arrowleft", right = "arrowright", esc = "escape", space = " " }

--- `keys` as the page names them, such as `cmd+shift+z`, or nil where they are none.
local function named(keys: string): string?
  local held: mut {string: boolean} = {}
  local last = ""
  -- The plus sign is a key too, at the end.
  local rest = keys:lower()
  if String.ends_with(rest, "++") or rest == "+" then rest, last = rest:sub(1, -3), "+" end
  for one in rest:gmatch("[^+]+") do
    local name = ALSO[one] or one
    if name == "cmd" or name == "ctrl" or name == "alt" or name == "shift" then
      held[name] = true
    elseif last == "" then
      last = name
    else
      return nil
    end
  end
  if last == "" then return nil end
  local out: mut {string} = {}
  for _, one in ipairs(HELD) do
    if held[one] == true then out[#out + 1] = one end
  end
  out[#out + 1] = last
  return table.concat(out, "+")
end

--- What `text` says.
function Shortcuts.read(text: string): Shortcuts.Read
  local known: mut {string: string} = {}
  local faults: mut {string} = {}
  local n = 0
  for line in String.lines(text) do
    n = n + 1
    local bare = String.trim(line)
    if bare ~= "" and bare:sub(1, 1) ~= "#" then
      local keys, does = bare:match("^(%S+)%s+(.+)$")
      local name = if keys ~= nil then named(keys) else nil end
      if name ~= nil and does ~= nil then
        known[name] = does
      else
        faults[#faults + 1] = "shortcuts:" .. tostring(n) .. ": keys such as Cmd+S, a space, and what they do"
      end
    end
  end
  return { does = known, faults = faults }
end

return Shortcuts
