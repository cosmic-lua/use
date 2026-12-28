--- Reads the person's file `theme.tl`, which sets the colors, fonts and sizes ([`Host.Theme`]). The host applies them.

local Data = require("lib.data")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Shape = require("cosmic.shape")

local record Theme
  --- What a file sets. A file with an error sets nothing.
  record Read
    theme?: Host.Theme
    --- The errors, each with its line.
    faults: {string}
  end
end

local THEME <const> = Shape.record_of("lib.host.Theme"):strict()
local MISSES <const> = assert(THEME.spec.misses)

--- Returns `came` with each value of `mine` in its place. The lists of `mine` replace those of `came`.
local function over(came: {string: Json.Value}, mine: {string: Json.Value}): mut {string: Json.Value}
  local out: mut {string: Json.Value} = {}
  for name, value in pairs(came) do
    out[name] = value
  end
  for name, value in pairs(mine) do
    local old, new = Json.object_of(out[name]), Json.object_of(value)
    out[name] = if old ~= nil and new ~= nil then over(old, new) else value end
  end
  return out
end

--- Returns `text` as #rrggbb or #rrggbbaa, or nil if it is no color.
local function color(text: string): string?
  local digits = text:lower():match("^#(%x+)$")
  if digits == nil then return nil end
  if #digits == 3 or #digits == 4 then return "#" .. digits:gsub("%x", "%0%0") end
  return if #digits == 6 or #digits == 8 then "#" .. digits else nil end
end

--- Returns the values that `text` sets, and the errors in it.
local function values(text: string): ({string: Json.Value}, {string})
  local read = Data.read(text)
  local value = read.value
  if value == nil then return {}, { "theme.tl:" .. (read.fault or "") } end
  local faults: mut {string} = {}
  local wrong: mut {string: boolean} = {}
  --- Adds the error of a value, if it is the first one.
  local function fault(path: string, why: string)
    if wrong[path] == true then return end
    wrong[path] = true
    local line = read.lines[path] or 1
    faults[#faults + 1] = "theme.tl:" .. tostring(line) .. ": " .. (if path == "" then "" else path .. ": " end) .. why
  end

  for _, miss in ipairs(MISSES(value)) do
    fault(table.concat(miss.steps, "."), miss.message)
  end
  local mine = over(Json.object_of(value) or {}, {})
  for _, name in ipairs({ "colors", "night" }) do
    local full: mut {string: Json.Value} = {}
    for key, one in pairs(Json.object_of(mine[name]) or {}) do
      if one is string then
        local its = color(one)
        full[key] = its or one
        if its == nil then fault(name .. "." .. key, "write a color such as #0059b3") end
      end
    end
    mine[name] = full
  end
  for key, one in pairs(Json.object_of(mine["sizes"]) or {}) do
    if one is number and not (one >= 0 and one < math.huge) then
      fault("sizes." .. key, "write a number of 0 or more")
    end
  end
  for _, name in ipairs({ "sans", "mono" }) do
    local fonts = Json.object_of(mine[name])
    if fonts ~= nil and next(fonts) == nil then fault(name, "write the name of a font") end
  end
  table.sort(faults, function(a: string, b: string): boolean
    local one, other = tonumber(a:match(":(%d+):")) or 0, tonumber(b:match(":(%d+):")) or 0
    return if one ~= other then one < other else a < b end
  end)
  return mine, faults
end

--- Reads the theme from `text`. `came` is the file that came with cosmic, and gives each value that `text` does not.
function Theme.read(came: string, text: string): Theme.Read
  local mine, faults = values(text)
  if #faults > 0 then return { faults = faults } end
  local all = over((values(came)), mine)
  if all["scheme"] == "both" then
    all["night"] = over(Json.object_of(all["colors"]) or {}, Json.object_of(all["night"]) or {})
  else
    all["night"] = nil
  end
  return { theme = assert(THEME:into(all)), faults = {} }
end

return Theme
