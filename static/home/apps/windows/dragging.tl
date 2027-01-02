--- What a drag or a scroll of the person does to the columns and the windows: where a part goes, how the space is divided, and which window comes next. A
--- drag can also be tried, which shows the layout and changes nothing.

local Failure = require("cosmic.failure")
local Layout = require("apps.windows.layout")
local Model = require("apps.windows.model")
local View = require("lib.view")

local type Part = Model.Part
local going <const> = Model.going
local columns <const> = Model.columns
local parts <const> = Model.parts
local sizes <const> = Layout.sizes

--- This module has no names of its own: it fills the record `going` (parts.tl).
local record Dragging end

--- Puts `window` into `column` where the person dropped it, `y` points below the first window in view.
local function drop(window: Part, column: Part?, y: number): (true) | (nil, Failure)
  if column == nil or window.waits ~= nil then
    return nil, Failure.new("drop: write the id of a column and a height in it")
  end
  local from, view = Layout.column_of(window), going.view
  local all = assert(from.windows)
  if from == column and #all == 1 then return true end
  local left = going.measured(from)
  local into: mut {Part} = if from == column then left else going.measured(column) end
  for i, one in ipairs(left) do
    if one == window then
      table.remove(left, i)
      -- The window before it gets its space.
      local heir = left[math.max(i - 1, 1)]
      if heir ~= nil then heir.size = heir.size + window.size end
      break
    end
  end
  table.remove(all, Layout.index_of_part(all, window))
  local now: mut {number} = {}
  for i, one in ipairs(into) do
    now[i] = one.size
  end
  local first, start = left[1], into[1]
  local new = View.dropped(now, window.size, y, sizes.columns[column.id] or 800)
  local at = new.at
  table.insert(into, at, window)
  for i, one in ipairs(into) do
    one.size = new.sizes[i]!
  end
  local its = assert(column.windows)
  table.insert(its, if #into == 1 then #its + 1 elseif at == 1 then Layout.index_of_part(its, into[2]!) else Layout.index_of_part(its, into[at - 1]!) + 1 end, window)
  going.follow()
  -- Each column shows its windows from the same one on, and the view moves only as far as the window needs.
  if first ~= nil then view.tops[from.id] = first.id end
  if start ~= nil then view.tops[column.id] = start.id end
  local _ = view:reveal(column.id, window.id)
  view.given[from.id], view.given[column.id] = nil, nil
  return true
end

--- Gives the window before `part`, or the column before a column, the size `size`. Both keep their space.
local function divide(part: Part, size: number): (true) | (nil, Failure)
  if part.windows ~= nil then
    if going.view:divide(Layout.index_of_part(columns, part), size) then return true end
  elseif part.waits == nil then
    local column = Layout.column_of(part)
    local all = going.measured(column)
    for i, one in ipairs(all) do
      if one == part and i > 1 then
        local above = all[i - 1]!
        local both = above.size + one.size
        above.size = View.divided(both, size)
        one.size = both - above.size
        above.own, one.own = true, true
        going.view.given[column.id] = nil
        return true
      end
    end
  end
  return nil, Failure.new("divide: nothing is in view before that part")
end

--- Brings a window into view and gives it most of the space of its column.
local function raise(window: Part)
  -- On a phone, each window fills the page.
  if going.view.single or window.waits ~= nil then return end
  local column = Layout.column_of(window)
  local was = going.heights(column)
  local came = going.view:reveal(column.id, window.id)
  local now, n: mut {number}, integer = {}, 1
  for i, one in ipairs(Layout.seen_in(column)) do
    now[i] = was[one.id] or one.size
    if one == window then n = i end
  end
  local its = sizes.windows[window.id]
  local new = View.raised(now, n, came, if its ~= nil and its.most ~= nil then its.most! else math.huge end, sizes.columns[column.id] or 800)
  for i, one in ipairs(Layout.seen_in(column)) do
    one.size = new[i]!
  end
  going.view.given[column.id] = nil
end

--- Returns the window below (`by` is 1) or above (-1) the active one, if that is in `column`, or else the window there where the person was last.
local function next_in(column: Part, by: integer): Part?
  local last = parts[going.recently]
  for i, one in ipairs(column.windows or {}) do
    if one == last then return column.windows![i + by] end
  end
  return going.last_in(column)
end

--- Changes the layout as the line `act` of a drag says: `drop COLUMN Y` or `divide SIZE` for a window, `drop X` or `divide SIZE` for a column.
local function dragged(part: Part, act: string): (true) | (nil, Failure)
  local size = tonumber(act:match("^divide (%S+)$"))
  if size ~= nil then return divide(part, size) end
  if part.windows == nil then
    local into, y = act:match("^drop (%w+) (%S+)$")
    return drop(part, going.column(into or ""), tonumber(y) or 0)
  end
  local x = tonumber(act:match("^drop (%S+)$"))
  if x == nil then return nil, Failure.new("write a line such as drop 300 or divide 300") end
  going.rank(columns, part, going.view:place_at(x))
  going.follow()
  return true
end

going.drags = function(part: Part, act: string): (true) | (nil, Failure)
  local ok, why = dragged(part, act)
  -- The host waits for the layout, also if nothing changed.
  going.shows(part.id, part.windows ~= nil and act:find("^drop") ~= nil)
  if ok == nil then return nil, why end
  if act:find("^drop") ~= nil then Layout.listed() end
  return true
end

--- Makes `list` the same as `was`.
local function refill(list: mut {Part}, was: {Part})
  while #list > 0 do
    table.remove(list)
  end
  for _, one in ipairs(was) do
    list[#list + 1] = one
  end
end

going.tries = function(part: Part, act: string): (true) | (nil, Failure)
  local record Was
    column: Part
    windows: {Part}
    sizes: {number}
    own: {boolean}
  end
  local back, order = going.view:kept(), table.move(columns, 1, #columns, 1, {})
  local was: mut {Was} = {}
  for i, column in ipairs(columns) do
    local all = column.windows or {}
    local heights, own: mut {number}, mut {boolean} = {}, {}
    for n, one in ipairs(all) do
      heights[n], own[n] = one.size, one.own == true
    end
    was[i] = { column = column, windows = table.move(all, 1, #all, 1, {}), sizes = heights, own = own }
  end
  local ok, why: true?, Failure? = true, nil
  local id = part.id
  if part.windows ~= nil and (act == "next" or act == "previous") then
    local to = next_in(part, if act == "next" then 1 else -1 end)
    if to ~= nil then
      raise(to)
      id = to.id
    end
  elseif act ~= "" then
    ok, why = dragged(part, act)
  end
  Model.tell({ kind = "layout", id = id, tries = true, columns = going.layout() })
  refill(columns, order)
  for _, its in ipairs(was) do
    refill(its.column.windows!, its.windows)
    for n, one in ipairs(its.windows) do
      one.size, one.own = its.sizes[n]!, its.own[n]!
    end
  end
  back()
  if ok == nil then return nil, why or Failure.new("try: the layout has no place for that") end
  return true
end

--- Goes to the next (`by` is 1) or the previous (-1) window of a column.
going.scrolls = function(column: Part, by: integer)
  local to = next_in(column, by)
  if to == nil then
    -- The page waits for a layout.
    going.shows(column.id)
    return
  end
  going.chooses(to)
  raise(to)
  going.shows(to.id)
  going.named = to.id
  Model.tell({ kind = "active", id = to.id })
end

return Dragging
