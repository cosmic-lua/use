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

--- Returns `text` as #rrggbb or #rrggbbaa, or nil if it is no color.
local function color(text: string): string?
  local digits = text:lower():match("^#(%x+)$")
  if digits == nil then return nil end
  if #digits == 3 or #digits == 4 then return "#" .. digits:gsub("%x", "%0%0") end
  return if #digits == 6 or #digits == 8 then "#" .. digits else nil end
end

--- Returns the values in `text`, and the errors in it. It must have each value that `came` has.
local function values(text: string, came: {string: Json.Value}): ({string: Json.Value}, {string})
  local file = Data.file("theme.tl", text, THEME.spec)
  local mine = Data.over(file.values, {})
  for _, name in ipairs({ "colors", "night" }) do
    local full: mut {string: Json.Value} = {}
    for key, one in pairs(Json.object_of(mine[name]) or {}) do
      if one is string then
        local its = color(one)
        full[key] = its or one
        if its == nil then file:fault(name .. "." .. key, "write a color such as #0059b3") end
      end
    end
    mine[name] = full
  end
  for _, name in ipairs({ "sizes", "rendered" }) do
    for key, one in pairs(Json.object_of(mine[name]) or {}) do
      if one is number and not (one >= 0 and one < math.huge) then
        file:fault(name .. "." .. key, "write a number of 0 or more")
      end
    end
  end
  for _, name in ipairs({ "sans", "mono" }) do
    local fonts = Json.object_of(mine[name])
    if fonts ~= nil and next(fonts) == nil then file:fault(name, "write the name of a font") end
  end
  if #file.faults == 0 then file:complete(came, "original.theme") end
  return mine, file:sorted()
end

--- Reads the theme from `text`. `came` is the original file. An error is that `text` lacks a value that `came` has.
function Theme.read(came: string, text: string): Theme.Read
  local mine, faults = values(text, Data.file("theme.tl", came, THEME.spec).values)
  if #faults > 0 then return { faults = faults } end
  local all = Data.over(mine, {})
  if all["scheme"] == "both" then
    all["night"] = Data.over(Json.object_of(all["colors"]) or {}, Json.object_of(all["night"]) or {})
  else
    all["night"] = nil
  end
  return { theme = assert(THEME:into(all)), faults = {} }
end

return Theme
