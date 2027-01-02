--- Arranges the columns and the windows by a layout that a program read before.

local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Model = require("apps.windows.model")

local type Part = Model.Part
local parts <const> = Model.parts
local columns <const> = Model.columns
local going <const> = Model.going

local record Arranging end

--- A part and its share in a layout.
local record Row
  --- Nil for a column that is gone.
  part?: Part
  --- The name of a column that is gone.
  name?: string
  --- Whether the page showed the column.
  seen?: boolean
  --- The number of windows that a column shows, if it has one of its own.
  rows?: integer
  size: number
  windows: {Row}
end

--- Arranges the columns and windows according to `text`, a layout that a program read before:
--- - A window that is gone is left out. A column that is gone comes back if one of its windows is still there.
--- - A window that came since then stays in its column. If that is not a column of the layout, the window moves to the last one, and its column closes.
function Arranging.lay(text: string): (true) | (nil, Failure)
  local rows, why = Json.decode_array(text)
  if rows == nil then return nil, why end
  local seen: mut {string: boolean} = {}
  --- Returns the part of a row and its share. The part is `false` if it is gone.
  local function read(row: Json.Value, column: boolean): (Part | false, number) | (nil, Failure)
    local one = Json.object_of(row) or {}
    local id, size = Json.string_of(one["id"]) or "", Json.number_of(one["size"]) or 0
    local part = parts[id]
    local gone = part == nil or part.waits ~= nil
    if (not gone and (part!.windows ~= nil) ~= column) or seen[id] == true or not (size > 0) then
      return nil, Failure.new("layout: " .. id .. " occurs twice, has no size, or is no " .. (if column then "column" else "window" end))
    end
    seen[id] = true
    if gone then return false, size end
    return part!, size
  end
  local all: mut {Row} = {}
  for _, row in ipairs(rows) do
    local column, size = read(row, true)
    if column == nil then return nil, size end
    local windows: mut {Row} = {}
    local its = Json.object_of(row) or {}
    for _, one in ipairs(Json.array_of(its["windows"]) or {}) do
      local window, share = read(one, false)
      if window == nil then return nil, share end
      if window ~= false then
        windows[#windows + 1] = { part = window, size = share, windows = {}, seen = (Json.object_of(one) or {})["seen"] == true }
      end
    end
    local own = Json.integer_of(its["rows"])
    if own ~= nil and own < 1 then own = nil end
    if column ~= false then
      all[#all + 1] = { part = column, size = size, windows = windows, seen = its["seen"] == true, rows = own }
    elseif #windows > 0 then
      all[#all + 1] = { name = Json.string_of(its["name"]), size = size, windows = windows, seen = its["seen"] == true, rows = own }
    end
  end
  --- The windows that the layout does not name, and their columns.
  local others: mut {{Part}} = {}
  for _, column in ipairs(columns) do
    for _, window in ipairs(column.windows or {}) do
      if seen[window.id] ~= true then others[#others + 1] = { window, column } end
    end
  end
  if #all == 0 then
    return nil, Failure.new("layout: none of its columns and windows is on the page now")
  end
  local before = { table.unpack(columns) }
  local back: mut {Part} = {}
  local first, widths: string, mut {number} = "", {}
  local tops: mut {string: string} = {}
  local rows_of: mut {string: integer} = {}
  while #columns > 0 do table.remove(columns) end
  for _, one in ipairs(all) do
    local column = one.part
    if column == nil then
      column = Layout.new_column(true)
      -- Another column can have the name by now.
      if one.name ~= nil and going.column(one.name!) == nil then column.name = one.name end
      back[#back + 1] = column
    end
    columns[#columns + 1] = column
    if one.rows ~= nil then rows_of[column.id] = one.rows! end
    if one.seen == true then
      widths[#widths + 1] = one.size
      if #widths == 1 then first = column.id end
    end
    local windows = assert(column.windows)
    while #windows > 0 do table.remove(windows) end
    local had, has = 0.0, 0.0
    for _, each in ipairs(one.windows) do
      had, has = had + assert(each.part).size, has + each.size
    end
    for _, each in ipairs(one.windows) do
      local window = assert(each.part)
      if math.abs((window.size / had) - (each.size / has)) > 0.001 then
        going.view.given[column.id] = nil
      end
      if each.seen == true and tops[column.id] == nil then tops[column.id] = window.id end
      window.size = each.size
      windows[#windows + 1] = window
    end
  end
  for _, one in ipairs(others) do
    Layout.put_in(if seen[one[2]!.id] == true then one[2]! else assert(columns[#columns]) end, one[1]!)
  end
  for _, column in ipairs(before) do
    if seen[column.id] ~= true then
      parts[column.id] = nil
      for _, one in pairs(parts) do
        if one.waits == column.id then one.waits = columns[#columns]!.id end
      end
    end
  end
  going.view.own = rows_of
  going.follow()
  going.view:take(first, widths)
  for column, id in pairs(tops) do
    going.view.tops[column] = id
  end
  Layout.laid()
  for _, column in ipairs(back) do
    Layout.told(column)
  end
  return true
end

return Arranging
