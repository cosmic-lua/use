--- Reads the person's file `shortcuts.txt`. Each line has keys, such as `Cmd+Shift+Z`, and an action.

local String = require("cosmic.string")

local record Shortcuts
  --- The result of reading the file.
  record Read
    --- The action for each key name.
    does: {string: string}
    --- The error for each invalid line, with its line number.
    faults: {string}
  end
end

--- The order of the modifier keys in a key name.
local HELD <const>: {string} = { "cmd", "ctrl", "alt", "shift" }
local ALSO <const>: {string: string} = { option = "alt", opt = "alt", command = "cmd", control = "ctrl", up = "arrowup", down = "arrowdown", left = "arrowleft", right = "arrowright", esc = "escape", space = " " }

--- Converts `keys` to the form that the page uses, such as `cmd+shift+z`. Returns nil if they are not valid.
local function named(keys: string): string?
  local held: mut {string: boolean} = {}
  local last = ""
  -- The last key can be the plus sign itself.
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

--- Reads the shortcuts from `text`.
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
        faults[#faults + 1] = "shortcuts.txt:" .. tostring(n) .. ": write the keys, such as Cmd+S, a space, and the action"
      end
    end
  end
  return { does = known, faults = faults }
end

return Shortcuts
