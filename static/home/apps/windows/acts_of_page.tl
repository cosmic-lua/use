--- What each act of lib/acts.tl does for a column and for the page, and those that do the same everywhere.

local Acts = require("lib.acts")
local Codec = require("cosmic.codec")
local Commands = require("apps.windows.commands")
local Docs = require("lib.docs")
local Edits = require("apps.windows.edits")
local Enters = require("apps.windows.enters")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Settings = require("lib.settings")
local Running = require("apps.windows.running")
local Start = require("apps.windows.start")
local Words = require("lib.words")
require("apps.windows.acts_of_windows")

local type Part = Model.Part
local going <const> = Model.going
local columns <const> = Model.columns
local parts <const> = Model.parts
local trail <const> = Layout.trail

--- This module has no names of its own: it fills [`Commands.does`].
local record Pages end

--- Sets how many columns or windows the page shows.
local function shows_most(name: string, rest: string): (true) | (nil, Failure)
  local n = math.tointeger(tonumber(rest))
  if n == nil or n < 1 then
    return nil, Failure.new(name .. ": write a number, such as " .. name .. " 3")
  end
  return Settings.set("page", name, n)
end

--- Runs a line of the shell in a window of its own, which appears in the column `wanted`: its name, its id or its number. The number after the last column
--- makes a new one.
local function start_in(part: Part, wanted: string, line: string, who: Acts.Who): (true) | (nil, Failure)
  local at = math.tointeger(tonumber(wanted))
  if going.column(wanted) == nil and (at == nil or at < 1) then
    return nil, Failure.new("column: write the name or the number of a column, and then run LINE, such as column 3")
  end
  Running.shell(part, line, who, true)
  local window = assert(parts[going.begun])
  if window.waits == nil then
    -- The window of an earlier run of this line is on the page already.
    return Commands.control(window, "move " .. wanted, who)
  end
  -- The column of a number that is not there yet is made for the first window that needs it.
  local column = going.column(wanted)
  if column == nil then
    local shared = false
    for _, one in pairs(parts) do
      shared = shared or (one ~= window and one.waits ~= nil and one.into == wanted)
    end
    if not shared then going.fresh[wanted] = nil end
  end
  window.into = if column ~= nil then column.id else wanted end
  return true
end

--- Goes to the window `name`: a letter in the column of `part`, or the id of a window. A program only brings it into view.
local function goes_to_window(part: Part?, name: string, who: Acts.Who): (true) | (nil, Failure)
  local one = parts[name]
  if part ~= nil then
    local column = if part.windows ~= nil then part else Layout.column_of(part) end
    local n = Lines.place(name)
    if n ~= nil then one = column.windows![n] end
  end
  if one == nil or one.windows ~= nil then
    return nil, Failure.new("window: there is no window " .. name .. ". Write " .. if part ~= nil then "its letter in this column, such as b, or its id" else "its id" end)
  end
  if who == "person" then Model.tell({ kind = "focus", id = one.id }) else going.bring(one.id) end
  return true
end

-- The acts of a column.
Commands.does.column = {
  -- `windows 5` is for this column, and `windows` gives it the number of the page again.
  windows = function(column: Part, rest: string): (true) | (nil, Failure)
    local n = math.tointeger(tonumber(rest))
    if rest ~= "" and (n == nil or n < 1) then
      return nil, Failure.new("windows: write a number, such as windows 3")
    end
    Layout.rows(column, n)
    return true
  end,
  -- `move N` moves the column to the place N, from 1, among the other columns.
  move = function(column: Part, rest: string): (true) | (nil, Failure)
    local at = math.tointeger(tonumber(rest))
    if at == nil or at < 1 then
      return nil, Failure.new("move: write the new number of the column")
    end
    going.rank(columns, column, at)
    Layout.laid(column.id, true)
    return true
  end,
  -- `name NAME` gives the column a name, which the files of the windows use (lib/acme.tl).
  name = function(column: Part, rest: string): (true) | (nil, Failure)
    column.name, going.unkept = rest, true
    return true
  end,
  -- `divide SIZE` gives the column at the left SIZE points of the width of both.
  divide = function(column: Part, rest: string): (true) | (nil, Failure)
    return going.drags(column, "divide " .. rest)
  end,
  -- `drop X` is the end of a drag of the column by its handle, X points from the left side of the page. The widths belong to the places on the page.
  drop = function(column: Part, rest: string): (true) | (nil, Failure)
    return going.drags(column, "drop " .. rest)
  end,
  ["try"] = function(column: Part, rest: string): (true) | (nil, Failure)
    return going.tries(column, rest)
  end,
  -- Shows as many windows of the column as fit.
  size = function(column: Part): (true) | (nil, Failure)
    going.view:most(Layout.index_of_part(columns, column))
    going.shows()
    return true
  end,
  -- `first` makes the column the first one in view, or as near to that as it can be. A host has moved there itself.
  first = function(column: Part): (true) | (nil, Failure)
    local _ = going.view:turn(Layout.index_of_part(columns, column) - going.view:at())
    going.shows(column.id)
    return true
  end,
  -- `next` and `previous` go to the window below or above, after a scroll over the column.
  next = function(column: Part): (true) | (nil, Failure)
    going.scrolls(column, 1)
    return true
  end,
  previous = function(column: Part): (true) | (nil, Failure)
    going.scrolls(column, -1)
    return true
  end,
  -- `show` brings the column into view.
  show = function(column: Part): (true) | (nil, Failure)
    Model.tell({ kind = "came", id = column.id })
    return true
  end,
  open = function(column: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Start.open(column, rest, who)
  end,
  swap = function(column: Part, rest: string): (true) | (nil, Failure)
    return going.swaps(column, rest)
  end,
  delcol = function(column: Part, _: string, who: Acts.Who): (true) | (nil, Failure)
    -- The windows move below those of the column that gets the space. If this is the only column, its windows close.
    local at = Layout.index_of_part(columns, column)
    local heir = columns[at + 1] or columns[at - 1]
    if heir == nil then
      for _, window in ipairs({ table.unpack(column.windows or {}) }) do
        Start.del(window, who)
      end
    else
      Layout.in_pixels(heir)
      Layout.in_pixels(column)
      local windows = assert(heir.windows)
      for _, window in ipairs(column.windows or {}) do
        windows[#windows + 1] = window
      end
      for _, one in pairs(parts) do
        if one.waits == column.id then one.waits = heir.id end
      end
      Layout.active = heir.id
    end
    Layout.take(columns, column)
    parts[column.id] = nil
    Layout.laid()
    return true
  end,
}

-- The acts of a window or a column alike, and those that do the same everywhere. Without a part, they are for the page.
Commands.does.anywhere = {
  -- Runs a line of the shell in its own window, even if the program of this window takes typed lines.
  start = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    Running.shell(assert(part), rest, who, true)
    return true
  end,
  -- `start-in N LINE` does the same, and the window appears in the column N.
  ["start-in"] = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local wanted, line = rest:match("^(%S+)%s+(.+)$")
    return start_in(assert(part), wanted or "", line or "", who)
  end,
  window = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return goes_to_window(part, rest, who)
  end,
  map = function(_: Part?): (true) | (nil, Failure)
    -- The page shows all windows small, and the person selects one there.
    Model.tell({ kind = "map" })
    return true
  end,
  plumb = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    Edits.plumb(part or Layout.active_column(), rest, who)
    return true
  end,
  new = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Start.begin(part or Layout.active_column(), rest, who)
  end,
  -- For the page, this shows the comment with the id `rest`.
  comment = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    if part == nil then return going.comments(rest, who) end
    return going.comment(part, rest)
  end,
  draw = function(_: Part?): (true) | (nil, Failure)
    Model.tell({ kind = "drawing", id = "page" })
    return true
  end,
  store = function(_: Part?): (true) | (nil, Failure)
    going.unkept = false
    going.keep()
    return true
  end,
  enter = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local what, why = Json.decode_object(rest)
    if what == nil then return nil, why end
    going.completed()
    return Enters.enter(part, what, who)
  end,
  complete = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return going.complete(part, rest, who)
  end,
  past = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return going.recall(part, rest, who)
  end,
  leaves = function(part: Part?): (true) | (nil, Failure)
    going.leaves(part)
    return true
  end,
  -- `escape` ends the search, where the match stays selected, or the list.
  escape = function(part: Part?, _: string, who: Acts.Who): (true) | (nil, Failure)
    if going.typing(part).how == "look" then going.unmode(assert(part), true) end
    return going.pick(part, "end", who)
  end,
  pick = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return going.pick(part, rest, who)
  end,
  -- `do WORD` does a word of the tags, such as `do Del`. With `Run`, `Now` or `Comment`, a host sends the state that decides what the word means, which is
  -- that of `enter`.
  ["do"] = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    local word, state = rest:match("^(%a+) ({.*)$")
    if word == "Run" or word == "Now" or word == "Comment" then
      local what, why = Json.decode_object(assert(state))
      if what == nil then return nil, why end
      going.completed()
      if part == nil then return true end
      return going.does(part, word!, what, who)
    end
    local its = Words.of(rest)
    if its == nil then
      return nil, Failure.new(Words.wrong(rest:match("^%S+") or ""))
    end
    return Commands.does_word(part, its, who)
  end,
  run = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Commands.runs(part, "run", rest, who)
  end,
  press = function(part: Part?, rest: string, who: Acts.Who): (true) | (nil, Failure)
    return Commands.runs(part, "press", rest, who)
  end,
}

-- The acts of the page.
Commands.does.page = {
  -- `apply ID` makes the edit that the comment ID suggests.
  apply = function(rest: string, who: Acts.Who): (true) | (nil, Failure)
    return going.applies(rest, who)
  end,
  docs = function(_: string): (true) | (nil, Failure)
    -- This waits until the files of the documentation are written.
    return Docs.ready()
  end,
  -- `jumped WHAT` reports that the person moved from one position to another.
  jumped = function(rest: string): (true) | (nil, Failure)
    local what, why = Json.decode_object(rest)
    if what == nil then return nil, why end
    going.step = going.step + 1
    local n = going.step
    for one in pairs(trail) do
      if one > n or one < n - 200 then trail[one] = nil end
    end
    trail[n], trail[n + 1] = Json.object_of(what["from"]!) or {}, Json.object_of(what["to"]!) or {}
    for _, one in ipairs({ trail[n]!, trail[n + 1]! }) do
      local window = parts[Json.string_of(one["id"]) or ""]
      if window ~= nil then window.where = assert(Json.encode(one)) end
    end
    going.unkept = true
    return true
  end,
  picture = function(rest: string): (true) | (nil, Failure)
    -- The text of a window can be an image too.
    local window = parts[rest:match("^(%w+)/body%.svg$") or ""]
    if window ~= nil then
      Model.tell({ kind = "picture", name = rest, data = Codec.base64(window.body) })
      return true
    end
    local data, why = Fs.read(rest)
    if data == nil then return nil, why end
    Model.tell({ kind = "picture", name = rest, data = Codec.base64(data) })
    return true
  end,
  -- The person went by some steps in the history of the browser.
  go = function(rest: string): (true) | (nil, Failure)
    return going.steps(math.tointeger(tonumber(rest)) or 0)
  end,
  back = function(_: string): (true) | (nil, Failure)
    if trail[going.step] ~= nil then Model.tell({ kind = "back" }) end
    return going.steps(-1)
  end,
  left = function(_: string): (true) | (nil, Failure) return going.turn("-1") end,
  right = function(_: string): (true) | (nil, Failure) return going.turn("1") end,
  -- `turn 1 ID` goes to the column after the one with this id, which a person saw as the first one: a program can have moved the view since then.
  turn = function(rest: string): (true) | (nil, Failure) return going.turn(rest) end,
  columns = function(rest: string): (true) | (nil, Failure) return shows_most("columns", rest) end,
  windows = function(rest: string): (true) | (nil, Failure) return shows_most("windows", rest) end,
  -- The person goes to the window where they were last in that column. A program only brings it into view.
  column = function(rest: string, who: Acts.Who): (true) | (nil, Failure)
    local column = going.column(rest)
    if column == nil then
      return nil, Failure.new("column: write a number from 1 to " .. tostring(#columns) .. ", or the name of a column")
    end
    if who == "program" then
      going.bring(column.id)
      return true
    end
    local last = going.last_in(column)
    if last ~= nil then
      Model.tell({ kind = "focus", id = last.id })
    else
      Model.tell({ kind = "came", id = column.id })
    end
    return true
  end,
  restart = function(_: string): (true) | (nil, Failure)
    -- The page loads again, and the machine starts again.
    going.keep()
    Model.tell({ kind = "restart" })
    return true
  end,
  lock = function(rest: string): (true) | (nil, Failure)
    if rest ~= "" and rest ~= "new" then
      return nil, Failure.new("Lock takes no other word than new, for a new passkey")
    end
    -- Only the page can ask for a passkey.
    Model.tell({ kind = "lock", name = if rest ~= "" then rest else nil end })
    return true
  end,
  switch = function(rest: string): (true) | (nil, Failure)
    -- The list has done its work. It would be out of date when the person comes back.
    for _, one in ipairs(Layout.ordered()) do
      if Fs.basename(Model.name_of(one)) == "+Switch" then Start.close(one) end
    end
    -- A page has the name in its address, and an app in the name of a folder. `/` is the first environment.
    going.keep()
    Model.tell({ kind = "switch", name = if rest == "/" then "" else (rest:lower():gsub("[^%w_.-]+", "-")) end })
    return true
  end,
  -- Closes the output of programs that have ended, and empty columns.
  tidy = function(_: string): (true) | (nil, Failure)
    for _, one in ipairs(Layout.ordered()) do
      if Start.is_over(one) then Start.close(one) end
    end
    for _, column in ipairs({ table.unpack(columns) }) do
      if #columns > 1 and #(column.windows or {}) == 0 then
        Layout.take(columns, column)
        parts[column.id] = nil
      end
    end
    Layout.laid()
    return true
  end,
  newcol = function(rest: string, who: Acts.Who): (true) | (nil, Failure)
    local column = Layout.new_column()
    going.begun = column.id
    -- A column with a name is one that a program made, and it does not move the view.
    if rest ~= "" then
      column.name = rest
    else
      Model.tell({ kind = "came", id = column.id })
      -- The person can type a line there at once, such as `New plan.md`.
      if who == "person" then Model.tell({ kind = "cursor", id = column.id }) end
    end
    return true
  end,
}

-- An act that does nothing where lib/acts.tl says that it works would fail only when somebody uses it.
local Does <const> = Commands.does
for _, act in ipairs(Acts.ALL) do
  for _, place in ipairs(act.on) do
    local own = if place == "page" then Does.page[act.name] ~= nil elseif place == "column" then Does.column[act.name] ~= nil else Does.window[act.name] ~= nil end
    assert(own or Does.anywhere[act.name] ~= nil, act.name .. ": nothing does this for a " .. place)
  end
end

return Pages
