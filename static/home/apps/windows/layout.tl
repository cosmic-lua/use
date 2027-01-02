--- The columns, the sizes and places of the windows in them, and which of them the page shows.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Host = require("lib.host")
local Ids = require("lib.ids")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Shown = require("lib.shown")
local Poll = require("cosmic.poll")
local Sections = require("lib.sections")
local Settings = require("lib.settings")
local Signs = require("lib.signs")
local View = require("lib.view")

local type Part = Model.Part
local going <const> = Model.going
local columns <const> = Model.columns
local MOST <const> = Model.MOST
local parts <const> = Model.parts

--- What changes the layout or the view.
local record Layout
  sizes: Sizes
  places: mut {string: string}
  trail: mut {integer: {string: Json.Value}}
  mut active: string
end

--- The sizes in pixels that the page last reported: of the page, of the windows of a column, and of the tag and the full text of a window.
local record Sizes
  record Window
    tag: number
    text: number
    --- The height that a window in view has now, until the next layout, and its maximum height, if it has one.
    mut high?: number
    most?: number
  end
  mut page: number
  columns: mut {string: number}
  windows: mut {string: Window}
end
local sizes: Sizes = { page = 0, columns = {}, windows = {} }
Layout.sizes = sizes

--- Returns the columns and their windows, and which columns are in view.
going.layout = function(): {Host.Column}
  local out: mut {Host.Column} = {}
  for i, column in ipairs(columns) do
    local windows: mut {Host.Row} = {}
    local given = going.view.given[column.id]
    for n, window in ipairs(column.windows or {}) do
      windows[n] = { id = window.id, size = window.size, seen = going.view:shows(column.id, n), letter = Lines.letter(n), how = if given ~= nil and given!.id == window.id and given!.how ~= "share" then given!.how elseif window.own == true then "own" else nil end }
    end
    out[#out + 1] = { id = column.id, name = column.name, size = going.view:width_of(i), windows = Json.array(windows), rows = going.view.own[column.id], seen = going.view:has(i) }
  end
  return Json.array(out)
end

--- How long a program works before its sign shows, and how long the sign then stays at least. So short work does not flash.
local SOON <const> = Clock.seconds(1)
--- Whether a look at the signs at a later time is due.
local looks = false

--- Returns the state for the sign of `window`.
local function sign_of(window: Part, now: integer): string
  local first = window.report
  local state = if first ~= nil and first.state ~= "idle" then first.state else "" end
  local was = window.sign or ""
  local due = 0
  if state == "works" and was ~= "works" then
    due = (first!.since or now) + SOON - now
    if due > 0 then state = "" end
  elseif state == "" and was == "works" then
    due = (window.signed or 0) + SOON - now
    if due > 0 then state = "works" end
  end
  if due > 0 and not looks then
    looks = true
    Poll.spawn(function()
      local _, _ = Clock.sleep(due)
      looks = false
      going.signs()
    end)
  end
  if state ~= was then window.sign, window.signed = state, now end
  return state
end

going.signs = function()
  local now = Clock.now_ns()
  local all: mut {Signs.Column} = {}
  for i, column in ipairs(columns) do
    local windows: mut {Signs.Window} = {}
    for n, one in ipairs(column.windows or {}) do
      windows[n] = { id = one.id, name = Model.name_of(one), state = sign_of(one, now) }
    end
    all[i] = { id = column.id, windows = windows }
  end
  local signs = Signs.of(all)
  local text = assert(Json.encode_any(signs))
  if text == going.signed then return end
  going.signed = text
  Model.tell({ kind = "signs", signs = signs })
end

--- Tells the programs that follow all windows that a window opened or closed, or that a program started.
function Layout.listed()
  going.log(nil, "move")
end

going.shows = function(id?: string, stays?: boolean)
  for _, one in pairs(sizes.windows) do
    one.high = nil
  end
  Model.changed({ kind = "layout", id = id, columns = going.layout() })
  if stays ~= true then going.meets() end
end

going.follow = function()
  local ids: mut {string} = {}
  for i, column in ipairs(columns) do
    ids[i] = column.id
  end
  going.view:lay(ids)
  local rows: mut {string: {string}} = {}
  for _, column in ipairs(columns) do
    local its: mut {string} = {}
    for n, one in ipairs(column.windows or {}) do
      its[n] = one.id
    end
    rows[column.id] = its
  end
  going.view:fill(rows, going.recently)
end

--- Sends the page the columns after a change of them, as `going.shows` does.
function Layout.laid(id?: string, stays?: boolean)
  going.follow()
  going.shows(id, stays)
  Layout.listed()
end

going.last_in = function(column: Part): Part?
  local last = column.windows![1]
  for _, one in ipairs(column.windows!) do
    if (one.turn or 0) > (last!.turn or 0) then last = one end
  end
  return last
end

going.bring = function(id: string)
  for i, column in ipairs(columns) do
    local its, moved = column.id == id, false
    for _, one in ipairs(column.windows or {}) do
      if one.id == id then its, moved = true, going.view:reveal(column.id, id) end
    end
    if its and going.view:show(i) then moved = true end
    if moved then going.shows(id, true) end
  end
end

function Layout.tag_height(window: Part): number
  local room = sizes.windows[window.id]
  return if room ~= nil then math.max(room.tag, MOST.tag) else MOST.tag end
end

--- Returns the index of `part` in `all`, or 0.
function Layout.index_of_part(all: {Part}, part: Part): integer
  for i, one in ipairs(all) do
    if one == part then return i end
  end
  return 0
end

going.turn = function(words: string): (true) | (nil, Failure)
  local by, id = words:match("^(%-?%d+)%s*(%w*)$")
  if by == nil or id == nil then
    return nil, Failure.new("turn: write how many columns, such as turn 1 or turn -1")
  end
  local from = parts[id]
  local seen = if from ~= nil and from.windows ~= nil then Layout.index_of_part(columns, from) - going.view:at() else 0 end
  if going.view:turn(seen + (math.tointeger(tonumber(by)) or 0)) then going.shows() end
  return true
end

--- Returns the windows of `column` that are in view. The others are only letters in a bar.
local function seen_in(column: Part): {Part}
  -- A window can have come or gone since the last layout.
  if #(going.view.windows[column.id] or {}) ~= #(column.windows or {}) then going.follow() end
  local out: mut {Part} = {}
  for n, one in ipairs(column.windows or {}) do
    if going.view:shows(column.id, n) then out[#out + 1] = one end
  end
  return out
end

--- Sets the shares of the windows of `column` to their heights in pixels. A window out of view keeps its share in relation to the others.
function Layout.in_pixels(column: Part)
  local windows, sum = seen_in(column), 0.0
  for _, one in ipairs(windows) do
    sum = sum + one.size
  end
  local height = sizes.columns[column.id] or 800
  for _, one in ipairs(column.windows or {}) do
    one.size = if sum > 0 then (one.size / sum) * height else height / #windows end
  end
end

--- Enlarges `window` as Acme does: it takes lines from the windows below and above, the nearest first, and at most half of each.
function Layout.grow(column: Part, window: Part)
  Layout.in_pixels(column)
  local windows, at = seen_in(column), 0
  for i, one in ipairs(windows) do
    if one == window then at = i end
  end
  local lines = math.max(window.size - Layout.tag_height(window), 0) / MOST.line
  local wanted = math.max(5, lines / 2) * MOST.line
  for k = 1, #windows do
    for _, i in ipairs({ at + k, at - k }) do
      local other = windows[i]
      if other ~= nil and wanted > 0 then
        local given = math.min(wanted, math.max(other.size - Layout.tag_height(other), 0) / 2)
        other.size, window.size, wanted = other.size - given, window.size + given, wanted - given
      end
    end
  end
end

--- Puts a new `window` into `column` by the rules of Acme. It uses the largest blank space below a text if that space is large enough. Otherwise it
--- halves the window `from`, where the person is. If `from` is much smaller than the largest window, it halves the largest one.
function Layout.put_in(column: Part, window: Part, from?: Part)
  local all = assert(column.windows)
  if #all == 0 then
    all[1] = window
    return
  end
  Layout.in_pixels(column)
  local windows = seen_in(column)
  local function body(one: Part): number return one.size - Layout.tag_height(one) end
  local function blank(one: Part): number
    local room = sizes.windows[one.id]
    return if room ~= nil then body(one) - room.text else 0 end
  end
  local big, empty, own = 1, 1, 0
  for i, one in ipairs(windows) do
    -- For equal sizes, use the lower window.
    if body(one) >= body(assert(windows[big])) then big = i end
    if blank(one) >= blank(assert(windows[empty])) then empty = i end
    if one == from then own = i end
  end
  local largest, free = assert(windows[big]), blank(assert(windows[empty]))
  local at, share = big, 0.0
  if free > 15 * MOST.line or (free > 3 * MOST.line and free > body(largest) / 2) then
    at, share = empty, assert(windows[empty]).size - free
  else
    local here = windows[own]
    if here ~= nil and here.size > (largest.size * 2) / 3 then at = own end
  end
  -- In a full column, another window leaves the view for the new one. It is not the one where the person is.
  if not going.view.single and own > 0 and #windows >= going.view:rows_of(column.id) then
    at, share = own, 0
  end
  local before = assert(windows[at])
  if body(before) <= 3 * MOST.line then Layout.grow(column, before) end
  if share == 0 then share = before.size / 2 end
  -- The window above keeps no more space than its text needs, and the new window has at least two lines.
  local room = sizes.windows[before.id]
  if room ~= nil then share = math.min(share, Layout.tag_height(before) + room.text) end
  share = math.max(math.min(share, before.size - MOST.tag - 2 * MOST.line), math.min(Layout.tag_height(before), before.size / 2))
  window.size, before.size = before.size - share, share
  table.insert(all, Layout.index_of_part(all, before) + 1, window)
  if window.size < MOST.tag + 2 * MOST.line then Layout.grow(column, window) end
end

--- Puts `window` at the place `at` of `column`, or at its end. It gets half of the space of the window there.
going.put_at = function(column: Part, window: Part, at: integer)
  local all = assert(column.windows)
  local there = all[at] or all[#all]
  if there == nil then
    Layout.put_in(column, window)
    return
  end
  Layout.in_pixels(column)
  if there.size < 2 * MOST.tag + 4 * MOST.line then Layout.grow(column, there) end
  there.size = there.size / 2
  window.size = there.size
  table.insert(all, math.min(at, #all + 1), window)
end

--- Moves `one` to the place `at` among the others of `all`.
going.rank = function(all: mut {Part}, one: Part, at: integer)
  table.remove(all, Layout.index_of_part(all, one))
  table.insert(all, math.max(1, math.min(at, #all + 1)), one)
end

--- Puts `one` into the place `at` of `all`, instead of the part there.
going.puts = function(all: mut {Part}, at: integer, one: Part)
  table.remove(all, at)
  table.insert(all, at, one)
end

--- Exchanges `column` and the column with the number `n`.
going.swaps = function(column: Part, name: string): (true) | (nil, Failure)
  local other = going.column(name)
  if other == nil then
    return nil, Failure.new("Swap: write the number of a column that is there, such as Swap 1")
  end
  local here = Layout.index_of_part(columns, column)
  local there = Layout.index_of_part(columns, other)
  going.puts(columns, here, other)
  going.puts(columns, there, column)
  Layout.laid()
  return true
end

--- Gives `column` a number of windows of its own, or that of the page again without `n`. The window where the person was last stays in view.
function Layout.rows(column: Part, n?: integer)
  local view = going.view
  if n ~= nil then view.own[column.id] = n else view.own[column.id] = nil end
  view.given[column.id] = nil
  local last = going.last_in(column)
  if last ~= nil and last.turn ~= nil then
    local _ = view:reveal(column.id, last.id)
  end
  going.shows()
end

--- Removes `part` from `all`. The next part gets its space, or the previous one if there is no next part.
function Layout.take(all: mut {Part}, part: Part)
  local rows = going.view.rows
  for _, column in ipairs(columns) do
    if column.windows == all then rows = going.view:rows_of(column.id) end
  end
  for i, one in ipairs(all) do
    if one == part then
      table.remove(all, i)
      -- The widths belong to the places on the page. A window from outside the view takes the place of this one.
      if part.windows ~= nil or (not going.view.single and #all >= rows) then return end
      local heir = all[i] or all[i - 1]
      if heir ~= nil then heir.size = heir.size + part.size end
      return
    end
  end
end

function Layout.column_of(window: Part): Part
  if window.waits ~= nil then
    local from = parts[window.waits!]
    if from ~= nil then return if from.windows ~= nil then from else Layout.column_of(from) end end
    return assert(columns[#columns])
  end
  for _, column in ipairs(columns) do
    for _, one in ipairs(column.windows or {}) do
      if one == window then return column end
    end
  end
  error("the window has no column")
end

going.placed = function(window: Part, column: Part?, at: integer): (true) | (nil, Failure)
  if column == nil or window.waits ~= nil then
    return nil, Failure.new("move: write the id of a column and a place in it")
  end
  local from = Layout.column_of(window)
  if from == column then
    going.rank(assert(from.windows), window, at)
  else
    Layout.take(assert(from.windows), window)
    going.put_at(column, window, math.max(at, 1))
  end
  -- The person drags in the map, and goes back to the active window after that.
  Layout.laid(window.id, true)
  return true
end

--- Returns the heights of the windows of `column` in view as they show, by id: some are only as high as their text. The page reports them after each
--- layout. Before that, they are the shares.
going.heights = function(column: Part): {string: number}
  Layout.in_pixels(column)
  local shown, known: mut {string: number}, boolean = {}, true
  for _, one in ipairs(seen_in(column)) do
    local high = if sizes.windows[one.id] ~= nil then sizes.windows[one.id]!.high else nil end
    if high == nil then known = false else shown[one.id] = high end
  end
  if known then return shown end
  local shares: mut {string: number} = {}
  for _, one in ipairs(seen_in(column)) do
    shares[one.id] = one.size
  end
  return shares
end

--- Returns the windows of `column` in view, with their heights as sizes.
going.measured = function(column: Part): mut {Part}
  local heights = going.heights(column)
  local all: mut {Part} = {}
  for i, one in ipairs(seen_in(column)) do
    one.size = heights[one.id] or one.size
    all[i] = one
  end
  return all
end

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
  for i, one in ipairs(seen_in(column)) do
    now[i] = was[one.id] or one.size
    if one == window then n = i end
  end
  local its = sizes.windows[window.id]
  local new = View.raised(now, n, came, if its ~= nil and its.most ~= nil then its.most! else math.huge end, sizes.columns[column.id] or 800)
  for i, one in ipairs(seen_in(column)) do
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

going.sized = function(window: Part, how?: string)
  -- On a phone, each window fills the page.
  if going.view.single or window.waits ~= nil then return end
  local column = Layout.column_of(window)
  local _ = going.view:reveal(column.id, window.id)
  local now = going.view:give(column.id, window.id, how, going.heights(column), sizes.columns[column.id] or 800)
  for _, one in ipairs(seen_in(column)) do
    one.size = now[one.id] or one.size
  end
  going.shows(window.id)
end

going.column = function(word: string): Part?
  local n, known = math.tointeger(tonumber(word)), parts[word]
  if n ~= nil then return columns[n] end
  for _, one in ipairs(columns) do
    if one.name == word then return one end
  end
  return if known ~= nil and known.windows ~= nil then known else nil end
end

--- The last position in each closed file, by name, and the position of each step in the person's jumps.
local places: mut {string: string} = {}
Layout.places = places
local trail: mut {integer: {string: Json.Value}} = {}

--- Returns how much of a text that opens is rendered first: all of it, if the page then goes to an earlier position in it.
function Layout.begins_with(window: Part): integer?
  local where = window.where or places[Model.name_of(window)]
  local at = if where ~= nil then Json.decode_object(where) else nil end
  if at == nil then return MOST.first end
  local top = Json.number_of(at["top"]) or 0
  return if top == 0 and Json.object_of(at["held"]) == nil and #(Json.array_of(at["closed"]) or {}) == 0 then MOST.first else nil end
end

Layout.trail = trail

--- Sends the page the full state of a new part.
function Layout.told(part: Part)
  local where = part.where or places[Model.name_of(part)]
  local at = if where ~= nil then Json.decode_object(where) else nil end
  Model.tagged(part)
  if part.windows == nil then
    Model.changed({ kind = "state", id = part.id, state = Model.state(part) })
    -- Send the position before the text, which then appears at that position.
    if at ~= nil then
      Model.tell({ kind = "place", id = part.id, data = assert(Json.encode(at)), how = "before" })
    end
    local closed: mut {integer} = {}
    if at ~= nil and at["closed"] ~= nil then
      for _, one in ipairs(Json.array_of(at["closed"]!) or {}) do
        closed[#closed + 1] = Json.integer_of(one) or 0
      end
    end
    if #closed > 0 and part.sections == nil then part.sections = Sections.new(part.body, closed) end
    Model.outline_sent(part)
    if part.above ~= nil then
      Model.tell({ kind = "above", id = part.id, html = Shown.line(part.above!) })
    end
    if part.draft ~= nil then Model.tell({ kind = "draft", id = part.id, text = part.draft! }) end
    Model.sent_body(part)
    part.told, part.placed = false, nil
    Model.drawn(part)
    going.remarked(part, true)
    local sheet = going.sheet(part)
    if #sheet.marks > 0 or sheet.tool ~= nil then going.drawn(part) end
  end
end

--- Makes a column. If `apart` is true, the caller puts it on the page.
function Layout.new_column(apart?: boolean): Part
  local column: Part = { id = Ids.new(), tag = Settings.now().column!.tag! .. " | ", size = 1, offered = "", windows = {}, body = "", rendered = false, changed = false, followers = {} }
  parts[column.id] = column
  if apart == true then return column end
  columns[#columns + 1] = column
  Layout.laid()
  Layout.told(column)
  return column
end

--- Returns the column in view at the place `n`, or the last one in view if `n` is greater.
function Layout.in_view(n: integer): Part
  if #columns == 0 then return Layout.new_column() end
  return assert(columns[math.max(1, math.min(going.view:at() - 1 + math.min(n, going.view:fits()), #columns))])
end

--- The column where the person last did something, or the first one in view if that one is out of view.
Layout.active = ""
going.chooses = function(window: Part)
  if window.windows ~= nil then return end
  Layout.active = Layout.column_of(window).id
  if going.recently ~= window.id then going.log(window, "focus") end
  going.recently, going.turns = window.id, going.turns + 1
  window.turn = going.turns
end

going.meets = function(id?: string)
  local last = parts[going.recently]
  if last == nil or last.waits ~= nil then return end
  local next_one: Part?
  for i, column in ipairs(columns) do
    if not going.view:has(i) then continue end
    local its = going.last_in(column)
    local first: Part?
    for n, one in ipairs(column.windows or {}) do
      if not going.view:shows(column.id, n) then continue end
      if one == last then return end
      if first == nil or one == its then first = one end
      if one.id == id then next_one = one end
    end
    next_one = next_one or first
  end
  if next_one == nil then return end
  going.chooses(next_one)
  going.named = next_one.id
  Model.tell({ kind = "active", id = next_one.id })
end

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

function Layout.active_column(): Part
  for n = 1, going.view:fits() do
    if Layout.in_view(n).id == Layout.active then return Layout.in_view(n) end
  end
  return Layout.in_view(1)
end

--- Returns the column for the output of a program that the window or the column `from` started: that of `from`. Without it, or if it was closed, returns the last
--- column in view. If there is only one column, adds a second one, unless the page is too narrow.
function Layout.output_column(from?: Part): Part
  -- On a phone, one window fills the page, so another column takes no space there.
  if #columns == 1 and (sizes.page <= 600 or sizes.page >= 700) then return Layout.new_column() end
  if from == nil or parts[from.id] ~= from then return Layout.in_view(#columns) end
  return if from.windows ~= nil then from else Layout.column_of(from) end
end

function Layout.made_window(tag: string): Part
  local window: Part = { id = Ids.new(), tag = tag, size = 1, offered = "", body = "", rendered = false, changed = false, followers = {} }
  parts[window.id] = window
  return window
end

function Layout.new_window(column: Part, tag: string, from?: Part): Part
  local window = Layout.made_window(tag)
  Layout.put_in(column, window, from)
  Layout.laid()
  Layout.told(window)
  Model.offer(window)
  going.log(window, "new")
  return window
end

--- Moves the cursor to a window that has its first output, if the person typed its line in a tag and has done nothing since.
going.leads = function(window: Part)
  if window.waits ~= nil then return end
  local led = window.led
  window.led = nil
  if led ~= nil and led == going.acts then Model.tell({ kind = "focus", id = window.id }) end
end

--- Puts a hidden window on the page.
function Layout.appear(window: Part)
  if window.waits == nil or parts[window.id] ~= window then return end
  local from = parts[window.waits!]
  window.waits = nil
  if window.away == true then
    window.away, window.leaving = nil, nil
    Layout.listed()
  end
  local named: Part? = nil
  if window.into ~= nil then
    named = parts[window.into!] or parts[going.fresh[window.into!] or ""]
    if named == nil and tonumber(window.into!) ~= nil then
      named = Layout.new_column()
      going.fresh[window.into!] = named.id
    end
  end
  window.into = nil
  if named ~= nil and #named.windows! > 0 then
    -- A stack of programs, such as agents: the new one gets the same share as the others on average, and they keep their proportions.
    local windows, sum = named.windows!, 0.0
    for _, one in ipairs(windows) do
      sum = sum + one.size
    end
    window.size = sum / #windows
    windows[#windows + 1] = window
  else
    Layout.put_in(named or Layout.output_column(from), window, from)
  end
  Layout.laid()
  Layout.told(window)
  -- The program can have reported something before.
  Model.told_status(window)
  Model.offer(window)
  if window.led == going.acts then
    going.leads(window)
  elseif Clock.monotonic_ns() - (window.goes or -Clock.seconds(5)) < Clock.seconds(5) then
    Model.tell({ kind = "came", id = window.id })
  end
  window.goes = nil
  going.log(window, "new")
end

--- Returns all windows: first those on the page, then the hidden ones.
function Layout.ordered(): {Part}
  local out: mut {Part} = {}
  for _, column in ipairs(columns) do
    for _, one in ipairs(column.windows or {}) do
      out[#out + 1] = one
    end
  end
  for _, one in pairs(parts) do
    if one.windows == nil and one.away == true then out[#out + 1] = one end
  end
  return out
end

return Layout
