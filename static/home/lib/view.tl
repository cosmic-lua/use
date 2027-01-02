--- The columns and windows that a host shows, and the widths of the columns. The program of the windows holds this for every host, and the host only
--- draws it (lib/host.tl).
---
--- The columns follow one another in the order of their numbers. The host shows as many as the person wants and as its width allows, and the others
--- wait at the left and the right. The widths belong to the places on the page, and not to the columns, so the columns in view always fill the page.
---
--- A column shows as many windows as the person wants, one after the other. The others wait above and below. Here a size of a window is its height in
--- points, and the caller keeps the sizes.

local Json = require("cosmic.json")

--- The minimum height of a window: its tag.
local LOWEST <const> = 34.0

--- Returns the remainder of `n / of`, which is never negative.
local function turned(n: integer, of: integer): integer
  return (n % of + of) % of
end

--- Returns the place of `id` in `all`, or nil.
local function place_of(all: {string}, id: string): integer?
  for i, one in ipairs(all) do
    if one == id then return i end
  end
  return nil
end

--- Returns the sum of `sizes`.
local function sum_of(sizes: {number}): number
  local sum = 0.0
  for _, one in ipairs(sizes) do
    sum = sum + one
  end
  return sum
end

--- Returns `sizes` as shares of their sum, with four digits.
local function shares_of(sizes: {number}): {number}
  local sum = sum_of(sizes)
  local out: mut {number} = {}
  for i, one in ipairs(sizes) do
    out[i] = math.floor((one / sum) * 10000 + 0.5) / 10000
  end
  return out
end

--- The place in `now` of the part at the place `at` of `before`, or of the next one that is left if it is gone, or else of the one before it.
local function heir_of(before: {string}, now: {string}, at: integer): integer?
  for i = at, #before do
    local n = place_of(now, before[i]!)
    if n ~= nil then return n end
  end
  for i = math.min(at, #before + 1) - 1, 1, -1 do
    local n = place_of(now, before[i]!)
    if n ~= nil then return n end
  end
  return nil
end

--- Returns the places of the first and the last window in view, of the windows `all`, if `top` is the first one and `rows` of them show.
local function range_of(all: {string}, top: string?, rows: integer): integer, integer
  local at = math.max(math.min(place_of(all, top or "") or 1, #all - rows + 1), 1)
  return at, math.min(at + rows - 1, #all)
end

--- Returns the place of the first window in view after the window `id` has come into view.
local function first_with(all: {string}, top: string?, rows: integer, id: string): integer
  local first, last = range_of(all, top, rows)
  local n = place_of(all, id) or first
  return if n < first then n elseif n > last then first + n - last else first end
end

--- Returns a copy of `all`.
local function copy<V>(all: {string: V}): mut {string: V}
  local out: mut {string: V} = {}
  for key, one in pairs(all) do
    out[key] = one
  end
  return out
end

--- What a click on the handle of a window did, for the next one.
local record Given
  id: string
  --- `all` if the window has all the space, `tag` if only its tag shows, or `share`.
  how: string
  --- Whether the next click shows only the tag: the window had all the space before it got its share.
  tag: boolean
  --- The sizes from before, by window.
  was: {string: number}
end

--- The sizes of the windows in view after a drop, and the place of the window among them.
local record Dropped
  sizes: {number}
  at: integer
end

local class View
  --- The number of columns that the person wants to see.
  mut count: integer
  --- The width of the host, or 0 until it reports one, and the minimum width of a column.
  mut width: number
  mut least: number
  --- Whether the host shows one column, however wide it is, and all the windows of it: a phone.
  mut single: boolean
  --- The ids of all columns, and of the first one in view.
  mut columns: {string}
  mut first: string
  --- The shares of the places, for each number of places that a person has divided.
  mut shares: mut {string: {number}}
  --- The number of windows that the person wants to see in each column, and in those that have a number of their own, by column.
  mut rows: integer
  mut own: mut {string: integer}
  --- The ids of the windows of each column, and of the first one in view, by column.
  mut windows: {string: {string}}
  mut tops: mut {string: string}
  mut given: mut {string: Given}

  --- Returns how many columns the host shows.
  function fits(self): integer
    local most = self.count
    if self.single then
      most = 1
    elseif self.width > 0 then
      most = math.min(most, math.floor((self.width + 1) / math.max(math.min(self.least, self.width), 1)))
    end
    return math.min(#self.columns, math.max(most, 1))
  end

  --- Returns the place of the first column in view. The columns in view always fill the page.
  function at(self): integer
    return math.max(math.min(place_of(self.columns, self.first) or 1, #self.columns - self:fits() + 1), 1)
  end

  --- Returns whether the column `n` is in view.
  function has(self, n: integer): boolean
    local at = self:at()
    return n >= at and n < at + self:fits()
  end

  --- Returns the share of each place that the person chose, or the first one that it has.
  function chosen(self): {number}
    local fits = self:fits()
    local shares = self.shares[tostring(fits)]
    if shares ~= nil then return shares end
    if fits == 2 then return { 0.6, 0.4 } end
    local all: mut {number} = {}
    for i = 1, fits do
      all[i] = 1 / fits
    end
    return all
  end

  --- Returns the share of each place as it shows: no column is narrower than the minimum.
  function widths(self): {number}
    local shares = self:chosen()
    if self.width <= 0 then return shares end
    local least = math.min(self.least / self.width, 1)
    local short, spare = 0.0, 0.0
    for _, one in ipairs(shares) do
      short, spare = short + math.max(least - one, 0), spare + math.max(one - least, 0)
    end
    if short == 0 or spare == 0 then return shares end
    local out: mut {number} = {}
    for i, one in ipairs(shares) do
      out[i] = if one < least then least else one - (one - least) * math.min(1, short / spare) end
    end
    return out
  end

  --- Returns the width of the column `n`. A column out of view has that of the place where it would be.
  function width_of(self, n: integer): number
    local widths = self:widths()
    return widths[turned(n - self:at(), #widths) + 1] or 1
  end

  --- Returns the number of the column that is at `x` points from the left side of the page. A column that is dropped there gets this number.
  function place_at(self, x: number): integer
    local widths, n, side = self:widths(), 1, 0.0
    while n < #widths and x >= side + widths[n]! * self.width do
      side, n = side + widths[n]! * self.width, n + 1
    end
    return self:at() + n - 1
  end

  --- Returns a function that makes the view again what it is now.
  function kept(self): function()
    local first, columns, windows, shares = self.first, self.columns, self.windows, copy(self.shares)
    local tops, own, given = copy(self.tops), copy(self.own), copy(self.given)
    return function()
      self.first, self.columns, self.windows, self.shares = first, columns, windows, shares
      self.tops, self.own, self.given = tops, own, given
    end
  end

  --- Returns how many windows `column` shows.
  function rows_of(self, column: string): integer return self.own[column] or self.rows end

  --- Returns whether the window at the place `n` of a column is in view.
  function shows(self, column: string, n: integer): boolean
    if self.single then return true end
    local first, last = range_of(self.windows[column] or {}, self.tops[column], self:rows_of(column))
    return n >= first and n <= last
  end

  --- Brings the window `id` of `column` into view. The view moves as little as possible. Returns whether it moved.
  function reveal(self, column: string, id: string): boolean
    local all = self.windows[column] or {}
    if self.single or place_of(all, id) == nil then return false end
    local first = first_with(all, self.tops[column], self:rows_of(column), id)
    if first == (range_of(all, self.tops[column], self:rows_of(column))) then return false end
    self.tops[column] = all[first]!
    self.given[column] = nil
    return true
  end

  --- Takes the ids of the windows by column after a change. As with the columns, the next window takes the place of one that is gone. `stays` is the window
  --- of the person, which others do not push out of view.
  function fill(self, columns: {string: {string}}, stays?: string)
    -- That window can also come from another column.
    local seen = false
    for column, ids in pairs(self.windows) do
      local n = place_of(ids, stays or "")
      if n ~= nil and self:shows(column, n) then seen = true end
    end
    local tops: mut {string: string} = {}
    local own: mut {string: integer} = {}
    for column, ids in pairs(columns) do
      if self.own[column] ~= nil then own[column] = self.own[column]! end
      local was, top = self.windows[column] or {}, self.tops[column]
      local first = (range_of(was, top, self:rows_of(column)))
      -- Without windows before, the id of the first one comes from the last run.
      if #was > 0 and table.concat(was, " ") ~= table.concat(ids, " ") then
        self.given[column] = nil
        top = ids[if #was == #ids then first else heir_of(was, ids, first) or 1 end]
        if seen and place_of(ids, stays or "") ~= nil then
          top = ids[first_with(ids, top, self:rows_of(column), stays!)]
        end
      end
      if not self.single then top = ids[(range_of(ids, top, self:rows_of(column)))] end
      if top ~= nil then tops[column] = top end
    end
    self.windows, self.tops, self.own = columns, tops, own
  end

  --- Gives the window `id` of `column` a size: `all` the space, only its `tag`, or the `share` that it had before. Without `how`, it is the next of
  --- these: from its share, a window first gets all the space, and after that only its tag. `sizes` has those of the windows in view, by id. Returns
  --- the new ones.
  function give(self, column: string, id: string, how: string?, sizes: {string: number}, room: number): {string: number}
    local given = self.given[column]
    local mine = if given ~= nil and given!.id == id then given else nil end
    local does = how or if mine == nil then "all" elseif mine!.how == "all" then "share" elseif mine!.how == "tag" or not mine!.tag then "all" else "tag" end
    local old = if given ~= nil and given!.how ~= "share" then given!.was else nil end
    local was = old or sizes
    local count, others = 0, 0.0
    for one, size in pairs(sizes) do
      count = count + 1
      if one ~= id then others = others + (was[one] or size) end
    end
    local out: mut {string: number} = {}
    for one, size in pairs(sizes) do
      if does == "share" then
        out[one] = if old ~= nil then old![one] or (room / count) else room / count end
      elseif (one == id) == (does == "all") then
        out[one] = if does == "all" then math.max(room - LOWEST * (count - 1), LOWEST) else math.max(((room - LOWEST) * (was[one] or size)) / others, LOWEST) end
      else
        out[one] = LOWEST
      end
    end
    if does ~= "share" then
      self.given[column] = { id = id, how = does, tag = false, was = was }
    elseif mine ~= nil and mine!.how == "all" then
      self.given[column] = { id = id, how = "share", tag = true, was = {} }
    else
      self.given[column] = nil
    end
    return out
  end

  --- Takes the columns after a change. If the first one in view is gone, the next one that is left takes its place, or else the one before it. If the
  --- columns only changed places, the same places stay in view.
  function lay(self, columns: {string})
    local before, at = self.columns, self:at()
    self.columns = columns
    local left = 0
    for _, id in ipairs(before) do
      if place_of(columns, id) ~= nil then left = left + 1 end
    end
    if #before == 0 then
      -- The id of the first one comes from the last run.
    elseif left == #before and #before == #columns then
      self.first = columns[at] or ""
    else
      self.first = columns[heir_of(before, columns, at) or 0] or ""
    end
    self:settle()
  end

  --- Makes the first column in view the one that is there, after a change of the width or the columns.
  function settle(self)
    if #self.columns > 0 then self.first = self.columns[self:at()]! end
  end

  --- Moves the view by `by` columns, at most to the first or the last one. The widths go along. Returns whether it moved.
  function turn(self, by: integer): boolean
    local at, fits = self:at(), self:fits()
    local far = math.max(1 - at, math.min(by, #self.columns - fits + 1 - at))
    if far == 0 then return false end
    local widths = self:chosen()
    local now: mut {number} = {}
    for i = 1, fits do
      now[i] = widths[turned(i - 1 + far, fits) + 1]!
    end
    self.first, self.shares[tostring(fits)] = self.columns[at + far]!, now
    return true
  end

  --- Brings the column `n` into view. The view moves as little as possible. Returns whether it moved.
  function show(self, n: integer): boolean
    local at = self:at()
    return self:turn(if n < at then n - at else math.max(0, n - self:fits() + 1 - at) end)
  end

  --- Gives the column `n` all the width that the others in view can spare. If it already has that, makes all equal.
  function most(self, n: integer)
    if not self:has(n) or self.width <= 0 then return end
    local widths, its, least = self:widths(), n - self:at() + 1, math.min(self.least / self.width, 1)
    local spare = true
    for i, one in ipairs(widths) do
      if i ~= its and one * self.width > least * self.width + 1 then spare = false end
    end
    local now: mut {number} = {}
    for i = 1, #widths do
      now[i] = if spare then 1 elseif i == its then math.max(1 - least * (#widths - 1), least) else least end
    end
    self.shares[tostring(#widths)] = shares_of(now)
  end

  --- Gives the place at the left of the column `n` the width `size`, in points, and the column `n` what is left of both. A click on the line changes
  --- nothing: a narrow page can have changed the widths that show. Returns false if no such place is in view.
  function divide(self, n: integer, size: number): boolean
    if not self:has(n) or not self:has(n - 1) or self.width <= 0 then return false end
    local was, at = self:widths(), n - self:at()
    local both = was[at]! + was[at + 1]!
    if math.abs(was[at]! * self.width - size) < 1 then return true end
    local left = View.divided(both * self.width, size, self.least) / self.width
    local now: mut {number} = {}
    for i, one in ipairs(was) do
      now[i] = if i == at then left elseif i == at + 1 then both - left else one end
    end
    self.shares[tostring(#now)] = shares_of(now)
    return true
  end

  --- Takes the view of a layout that a program wrote: the id of the first column in view, and the widths of those in view. Widths that did not
  --- change do not count, because a narrow page can have changed them.
  function take(self, first: string, widths: {number})
    if place_of(self.columns, first) == nil then return end
    self.first = first
    self:settle()
    if #widths ~= self:fits() then return end
    local shares, same = shares_of(widths), true
    for i, one in ipairs(shares_of(self:widths())) do
      if math.abs(one - shares[i]!) > 0.0005 then same = false end
    end
    if not same then self.shares[tostring(#widths)] = shares end
  end

  --- Takes the shares that `stored` returned.
  function restore(self, text: string)
    local kept, _ = Json.decode_object(text)
    for places, row in pairs(kept or {}) do
      local all: mut {number} = {}
      for _, one in ipairs(Json.array_of(row) or {}) do
        local share = Json.number_of(one) or 0
        if share > 0 then all[#all + 1] = share end
      end
      if tostring(#all) == places then self.shares[places] = all end
    end
  end

  --- Returns the shares as JSON.
  function stored(self): string
    local out: mut {string: Json.Value} = {}
    for places, row in pairs(self.shares) do
      out[places] = Json.array(row)
    end
    return assert(Json.encode(out))
  end
end

--- Returns the view of a host that has not reported its width yet.
function View.new(count: integer): View
  return { count = count, width = 0, least = 320, single = false, columns = {}, first = "", shares = {}, rows = 3, own = {}, windows = {}, tops = {}, given = {} }
end

--- Returns the sizes of the windows in view after the window `n` of them has come forward: it has two thirds of the space `room`, or `most` if its
--- text needs less. Each of the others gives in proportion to what it can spare. `came` tells that the window was not in view before.
function View.raised(sizes: {number}, n: integer, came: boolean, most: number, room: number): {number}
  local wanted, others, spare = math.min((room * 2) / 3, most), 0.0, 0.0
  for i, one in ipairs(sizes) do
    if i ~= n then others, spare = others + one, spare + math.max(one - LOWEST, 0) end
  end
  local now = if came then 0.0 else sizes[n] or 0 end
  -- What the others keep.
  local left = if came then room - wanted else others - math.max(0, math.min(wanted - now, spare)) end
  if not came and others - left < 1 then return sizes end
  local share = if spare > 0 then math.max(0, left - LOWEST * (#sizes - 1)) / spare else 0 end
  local out: mut {number} = {}
  for i, one in ipairs(sizes) do
    out[i] = if i == n then (if came then wanted else now + others - left end) else LOWEST + math.max(one - LOWEST, 0) * share end
  end
  return out
end

--- Returns the sizes of the windows in view after a window of the height `size` was dropped among them, at `y` points below the first one, and its place.
--- It takes the rest of the window under it. Just below the top of the first window, it comes before that one. `room` is the space of an empty column.
function View.dropped(sizes: {number}, size: number, y: number, room: number): Dropped
  local out: mut {number} = { table.unpack(sizes) }
  if #out == 0 then return { sizes = { room }, at = 1 } end
  if y < LOWEST / 2 then
    local mine = math.max(math.min(size, out[1]! - LOWEST), LOWEST)
    out[1] = math.max(out[1]! - mine, LOWEST)
    table.insert(out, 1, mine)
    return { sizes = out, at = 1 }
  end
  local start, n = 0.0, 1
  while n < #out and y >= start + out[n]! do
    start, n = start + out[n]!, n + 1
  end
  local whole = out[n]!
  local above = math.max(math.min(y - start, whole - LOWEST), LOWEST)
  out[n] = above
  table.insert(out, n + 1, math.max(whole - above, LOWEST))
  return { sizes = out, at = n + 1 }
end

--- Returns the size of the first of two parts that share `both`, after the person gave it `size`. None gets less than `least`.
function View.divided(both: number, size: number, least?: number): number
  local low = least or LOWEST
  return math.max(low, math.min(both - low, size))
end

return View
