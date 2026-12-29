--- The columns that a host shows, and their widths. The program of the windows holds this for every host, and the host only draws it (lib/host.tl).
---
--- The columns follow one another in the order of their numbers. The host shows as many as the person wants and as its width allows, and the others
--- wait at the left and the right. The widths belong to the places on the page, and not to the columns, so the columns in view always fill the page.

local Json = require("cosmic.json")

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

--- Returns `sizes` as shares of their sum, with four digits.
local function shares_of(sizes: {number}): {number}
  local sum = 0.0
  for _, one in ipairs(sizes) do
    sum = sum + one
  end
  local out: mut {number} = {}
  for i, one in ipairs(sizes) do
    out[i] = math.floor((one / sum) * 10000 + 0.5) / 10000
  end
  return out
end

local class View
  --- The number of columns that the person wants to see.
  mut count: integer
  --- The width of the host, or 0 until it reports one, and the minimum width of a column.
  mut width: number
  mut least: number
  --- Whether the host shows one column, however wide it is: a phone.
  mut single: boolean
  --- The ids of all columns, and of the first one in view.
  mut columns: {string}
  mut first: string
  --- The shares of the places, for each number of places that a person has divided.
  shares: mut {string: {number}}
  --- How many columns a host of an older version shows, which holds the view itself (`page/view`).
  mut reported?: integer

  --- Returns how many columns the host shows.
  function fits(self): integer
    local most = self.count
    if self.reported ~= nil then
      most = self.reported!
    elseif self.single then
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
      local heir: string? = nil
      for i = at, #before do
        if heir == nil and place_of(columns, before[i]!) ~= nil then heir = before[i] end
      end
      for i = at - 1, 1, -1 do
        if heir == nil and place_of(columns, before[i]!) ~= nil then heir = before[i] end
      end
      self.first = heir or ""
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

  --- Takes the view of a layout that a host or a program wrote: the id of the first column in view, and the widths of those in view. Widths that a host
  --- only sent back do not count, because a narrow page can have changed them.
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

  --- Returns what tells one view from another.
  function sign(self): string
    return assert(Json.encode({ self.first, Json.array(self:widths()) }))
  end

  --- Takes the shares that [`View.stored`] returned.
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
  return { count = count, width = 0, least = 320, single = false, columns = {}, first = "", shares = {}, reported = nil }
end

return View
