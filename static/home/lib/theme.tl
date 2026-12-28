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
--- The sizes that can be 0.
local FROM_ZERO <const>: {string: boolean} = { pad = true, round = true }

--- Returns `came` with each value of `mine` in its place. The lists of `mine` replace those of `came`.
local function over(came: Json.Value?, mine: Json.Value): Json.Value
  local old, new = Json.object_of(came), Json.object_of(mine)
  if old == nil or new == nil then return mine end
  local out: mut {string: Json.Value} = {}
  for name, value in pairs(old) do
    out[name] = value
  end
  for name, value in pairs(new) do
    out[name] = over(old[name], value)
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

--- Reads the theme from `text`. `came` is the file that came with cosmic, and gives each value that `text` does not.
function Theme.read(came: string, text: string): Theme.Read
  local base, mine = Data.read(came).value, Data.read(text)
  local value = mine.value
  if value == nil then return { faults = { "theme.tl:" .. (mine.fault or "") } } end
  local faults: mut {string} = {}
  local function fault(path: string, why: string)
    -- A value that is missing has no line, so the error names that of the table that should have it.
    local line, near = mine.lines[path], path
    while line == nil and near:find(".", 1, true) ~= nil do
      near = near:gsub("%.[^.]*$", "")
      line = mine.lines[near]
    end
    faults[#faults + 1] = "theme.tl:" .. tostring(line or 1) .. ": " .. (if path == "" then "" else path .. ": " end) .. why
  end

  local all: mut {string: Json.Value} = {}
  for name, one in pairs(Json.object_of(over(base, value)) or {}) do
    all[name] = one
  end
  if all["night"] ~= nil then all["night"] = over(all["colors"], all["night"]!) end
  for _, name in ipairs({ "colors", "night" }) do
    local full: mut {string: Json.Value} = {}
    for key, one in pairs(Json.object_of(all[name]) or {}) do
      full[key] = one
      if one is string then
        local its = color(one)
        full[key] = its or one
        if its == nil then fault(name .. "." .. key, "write a color such as #0059b3") end
      end
    end
    if next(full) ~= nil then all[name] = full end
  end
  for key, one in pairs(Json.object_of(all["sizes"]) or {}) do
    local least = if FROM_ZERO[key] == true then 0 else 0.5 end
    if one is number and not (one >= least and one < math.huge) then
      fault("sizes." .. key, string.format("write a number of %g or more", least))
    end
  end
  for _, miss in ipairs(MISSES(all)) do
    fault(table.concat(miss.steps, "."), miss.message)
  end
  local theme = THEME:into(all)
  if theme == nil or #faults > 0 then
    table.sort(faults, function(a: string, b: string): boolean
      local one, other = tonumber(a:match(":(%d+):")) or 0, tonumber(b:match(":(%d+):")) or 0
      return if one ~= other then one < other else a < b end
    end)
    return { faults = faults }
  end
  for name, fonts in pairs({ sans = theme.sans, mono = theme.mono }) do
    if #fonts == 0 then fault(name, "write the name of a font") end
  end
  if #faults > 0 then return { faults = faults } end
  -- Without `both`, the night is not used.
  return { theme = { scheme = theme.scheme, colors = theme.colors, night = if theme.scheme == "both" then theme.night else nil end, sans = theme.sans, mono = theme.mono, sizes = theme.sizes, tags = theme.tags }, faults = {} }
end

return Theme
