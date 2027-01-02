--- What clicks and keys of a person select in a text: a word, a sentence or a larger unit (lib/units.tl).

local Acts = require("lib.acts")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Texts = require("apps.windows.texts")
local Units = require("lib.units")

local type Part = Model.Part

local record Selecting end

--- Returns the kind of text in a window, which decides what a sentence is there.
local function sort_of(window: Part): Units.Kind
  local kind = Units.kind(Model.name_of(window))
  return if window.rendered or (kind == "output" and (Model.is_free(window) or window.input == true)) then "prose" else kind end
end

--- Returns the numbers in `rest`.
function Selecting.numbers(rest: string): {integer}
  local out: mut {integer} = {}
  for word in rest:gmatch("%d+") do
    out[#out + 1] = math.tointeger(tonumber(word)) or 0
  end
  return out
end

--- Selects a part of a text on the page.
function Selecting.selects(window: Part, unit: Units.Unit, who: Acts.Who)
  Texts.caught_up(window)
  Texts.outline_open(window, unit.from - 1)
  if who == "person" then
    -- The next tap can come before the page has the answer.
    window.selected = { text = window.body:sub(unit.from, unit.past - 1), start = Lines.units(window.body, unit.from - 1), ["end"] = Lines.units(window.body, unit.past - 1) }
  end
  Model.tell({ kind = "select", id = window.id, from = Lines.units(window.body, unit.from - 1), to = Lines.units(window.body, unit.past - 1), mine = who == "person" })
end

--- Stores `unit`, which COUNT clicks select, as the anchor of the next Shift-click.
local function anchored(window: Part, unit: Units.Unit, count: integer)
  window.anchor = { unit = unit, text = window.body:sub(unit.from, unit.past - 1), count = count }
end

--- `reach AT` extends the selection from the anchor to the unit of the same kind at AT, and includes that unit.
function Selecting.reach(window: Part, rest: string, who: Acts.Who)
  local at = Selecting.numbers(rest)[1]!
  local body, anchor, kind = window.body, window.anchor, sort_of(window)
  local byte = Lines.byte(body, at) + 1
  local unit: Units.Unit? = nil
  -- The text can have changed since the anchor was set.
  if anchor ~= nil and body:sub(anchor.unit.from, anchor.unit.past - 1) == anchor.text then
    unit = Units.reach(body, kind, anchor.unit, byte, anchor.count, window.rendered)
  else
    local count = if anchor ~= nil then anchor.count else 2 end
    unit = Units.click(body, kind, byte, count, window.rendered)
    if unit ~= nil then anchored(window, unit, count) end
  end
  if unit == nil then return end
  window.grown = { unit }
  Selecting.selects(window, unit, who)
end

--- `select AT COUNT [TO]` selects what COUNT clicks at AT select, extended to the same kind of unit at TO. The page gives positions in
--- UTF-16 units.
function Selecting.click(window: Part, rest: string, who: Acts.Who)
  local all = Selecting.numbers(rest)
  local at, times, to = all[1]!, all[2], all[3]
  local body, kind = window.body, sort_of(window)
  local unit = Units.click(body, kind, Lines.byte(body, at) + 1, times or 2, window.rendered)
  if unit == nil then return end
  anchored(window, unit, times or 2)
  if to ~= nil then
    unit = Units.reach(body, kind, unit, Lines.byte(body, to) + 1, times or 2, window.rendered)
  end
  window.grown = { unit }
  Selecting.selects(window, unit, who)
end

--- `more START END` selects the next larger unit around the selection. `less` returns to the previous one. With `as_click`, the unit is the one that one
--- more click selects, and nothing stays selected if there is no larger one.
function Selecting.larger(window: Part, rest: string, who: Acts.Who, as_click?: boolean)
  local all = Selecting.numbers(rest)
  local start, after = all[1]!, all[2]
  local from, past = Lines.byte(window.body, start) + 1, Lines.byte(window.body, after or start) + 1
  local grown: mut {Units.Unit} = {}
  local last = if window.grown ~= nil then window.grown![#window.grown!] else nil end
  if last ~= nil and last.from == from and last.past == past then
    grown = { table.unpack(window.grown!) }
  else
    grown[1] = { from = from, past = past, level = 2 }
  end
  local unit = (if as_click == true then Units.wider else Units.larger end)(window.body, sort_of(window), from, past, window.rendered)
  if unit == nil then
    if as_click == true then
      Selecting.selects(window, { from = past, past = past, level = 2 }, who)
    end
    return
  end
  grown[#grown + 1] = unit
  window.grown = grown
  anchored(window, unit, unit.level)
  Selecting.selects(window, unit, who)
end
function Selecting.smaller(window: Part, who: Acts.Who)
  local grown = { table.unpack(window.grown or {}) }
  if #grown < 2 then return end
  table.remove(grown)
  window.grown = grown
  local unit = assert(grown[#grown])
  anchored(window, unit, unit.level)
  Selecting.selects(window, unit, who)
end

return Selecting
