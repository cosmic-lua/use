--- Reads the person's file `shortcuts.tl`, which has an action for each key, such as `Cmd+Shift+Z`.

local Data = require("lib.data")
local Json = require("cosmic.json")
local Shape = require("cosmic.shape")
local String = require("cosmic.string")

local record Shortcuts
  --- The result of reading the file.
  record Read
    --- The action for each key name. If there is an error, this is empty.
    does: {string: string}
    --- The errors, each with its line.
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

--- Reads the shortcuts from `text`. With `came`, the text of the original file, an error is that `text` lacks a key of it.
function Shortcuts.read(text: string, came?: string): Shortcuts.Read
  local file = Data.file("shortcuts.tl", text, Shape.map(Shape.string))
  local known: mut {string: string} = {}
  local there: mut {string: boolean} = {}
  for _, keys in ipairs(file:names()) do
    local name, does = named(keys), file.values[keys]
    if name ~= nil then there[name] = true end
    if name == nil then
      file:fault(keys, "write the keys, such as Cmd+S")
    elseif does == "" then
      -- This removes a key of the original.
      known[name] = nil
    elseif does is string then
      known[name] = does
    end
  end
  if came ~= nil and #file.faults == 0 then
    local lacks: mut {string: Json.Value} = {}
    for keys, does in pairs(Data.file("shortcuts.tl", came, Shape.map(Shape.string)).values) do
      if there[named(keys) or ""] ~= true then lacks[keys] = does end
    end
    file:complete(lacks, "original.shortcuts")
  end
  return { does = if #file.faults == 0 then known else {} end, faults = file:sorted() }
end

return Shortcuts
