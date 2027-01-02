--- Finds the units of a text around a position: word, sentence, paragraph and larger, each inside the next. Clicks and keys use them to extend the
--- selection.
---
--- The meaning of sentence and paragraph depends on the kind of text. In code they are a line and a whole statement, in JSON an item and an object,
--- and in a table a field and a row. For code, this module looks only at brackets, strings, comments and indentation, so one set of rules works for
--- every language.

local Code = require("lib.units_code")
local Prose = require("lib.units_prose")
local Words = require("lib.units_words")

local record Units
  type Unit = Words.Unit
  --- The kind of a text: `prose` (including Markdown), `table`, `output` (code in an unknown language), or the extension of the file.
  type Kind = string
end

local type Unit = Units.Unit

--- Returns the kind of the text in the file `name`.
function Units.kind(name: string): Units.Kind
  local ending = (name:match("%.(%w+)$") or ""):lower()
  if ending == "csv" or ending == "tsv" then return "table" end
  if Code.COMMENT[ending] ~= nil then return ending end
  return if name:match("^%+[^/]*$") ~= nil or name:match("/%+[^/]*$") ~= nil then "output" else "prose" end
end

--- Returns where all that stands between two spaces at `at` is.
function Units.between(text: string, at: integer): Unit
  return Words.span(text, at, "%S")
end

--- Returns the text between spaces at `at`, without the punctuation around it. A press on the text uses this name.
function Units.name(text: string, at: integer): string
  local its = Words.span(text, at, "%S")
  return (text:sub(its.from, its.past - 1):gsub("^[%(<%[\"'`*]+", ""):gsub("[%)>%]\"'`*.,:;]+$", ""))
end

--- Adds the units of a table: the field, the row and the whole table.
local function fields(text: string, at: integer, add: Words.Sink)
  local lines = Words.lined(text)
  local line = assert(lines[Words.line_of(lines, at)])
  local separator = if line.text:find("\t", 1, true) ~= nil then "\t" else "," end
  local from, past, quoted = line.from, line.past, false
  for n = line.from, line.past - 1 do
    local one = text:sub(n, n)
    if one == '"' then
      quoted = not quoted
    elseif one == separator and not quoted then
      if n < at then
        from = n + 1
      else
        past = n
        break
      end
    end
  end
  Words.word(Words.masked(text), at, add)
  add(from, past, 3)
  add(line.from, line.past, 4)
  add(1, #text + 1, 5)
end

--- Returns the position that a click at `at` means. A click can land beside a word or after the end of a line.
local function meant(text: string, at: integer): integer
  if text:find("^%S", at) ~= nil then return at end
  if at > 1 and text:find("^%S", at - 1) ~= nil then return at - 1 end
  return text:find("%S", at) or math.max(#(text:gsub("%s+$", "")), 1)
end

--- Returns the units of `text` that contain the bytes from `from` up to but not including `past`, smallest first, without surrounding space. If
--- `rendered` is true, it leaves out a unit that differs from the one before it only in markup.
function Units.around(text: string, kind: Units.Kind, from: integer, past: integer, rendered?: boolean): {Unit}
  local all: mut {Unit} = {}
  local function add(first: integer, after: integer, level: integer)
    local begins, stops = first, after
    while begins < stops and text:find("^[%s\1]", begins) ~= nil do
      begins = begins + 1
    end
    while stops > begins and text:find("^[%s\1]", stops - 1) ~= nil do
      stops = stops - 1
    end
    if begins < stops and begins <= from and stops >= past then
      all[#all + 1] = { from = begins, past = stops, level = level }
    end
  end
  if text:find("%S") == nil then return all end
  if kind == "prose" then
    Prose.prose(text, from, add)
  elseif kind == "table" then
    fields(text, from, add)
  else
    Code.code(text, from, kind, add)
  end
  table.sort(all, function(a: Unit, b: Unit): boolean
    local one, other = a.past - a.from, b.past - b.from
    return if one ~= other then one < other else a.level < b.level end
  end)
  local out: mut {Unit} = {}
  for _, one in ipairs(all) do
    local last = out[#out]
    if last == nil then
      out[1] = one
    elseif one.from <= last.from and one.past >= last.past then
      local before, after = text:sub(one.from, last.from - 1), text:sub(last.past, one.past - 1)
      local same = before == "" and after == ""
      if rendered == true and before:find("^[%s#>*+`|%-]*%d*[.%)]?%s*$") ~= nil and after:find("^[%s`|*]*$") ~= nil then
        same = true
      end
      if same then
        table.remove(out)
        out[#out + 1] = { from = last.from, past = last.past, level = math.max(last.level, one.level) }
      else
        out[#out + 1] = one
      end
    end
  end
  return out
end

--- Returns the unit that click number `count` at byte `at` selects: 2 for a word, 3 for a sentence, 4 for a paragraph or their equivalents, and a
--- larger unit for each further click. A click on a bracket or a quotation mark starts with the text inside the pair. Returns nil if there is no
--- unit.
function Units.click(text: string, kind: Units.Kind, at: integer, count: integer, rendered?: boolean): Unit?
  local place = meant(text, at)
  local all = Units.around(text, kind, place, place + 1, rendered)
  local now = all[1]
  if text:find("^[%(%)%[%]{}\"`]", place) ~= nil then
    for _, one in ipairs(all) do
      if (one.from == place or one.past == place + 1) and one.past - one.from > 2 and one.level == 2 then
        now = { from = one.from + 1, past = one.past - 1, level = 2 }
        break
      end
    end
  end
  for step = 3, count do
    if now == nil then break end
    for _, one in ipairs(all) do
      if one.level >= math.min(step, 5) and one.past - one.from > now.past - now.from then
        now = one
        break
      end
    end
  end
  return now
end

--- Returns the unit at byte `at` of the level that `count` clicks select, or nil if there is none. A paragraph of one sentence is its own sentence, so
--- there the fourth click selects more, but this returns the paragraph.
local function only(text: string, kind: Units.Kind, at: integer, count: integer, rendered?: boolean): Unit?
  local place = meant(text, at)
  for _, one in ipairs(Units.around(text, kind, place, place + 1, rendered)) do
    if one.level >= math.min(count, 5) then return one end
  end
  return nil
end

--- Returns the selection of a drag from the unit `first` to byte `at`, in whole units of the level that `count` clicks select. Below `first` it ends
--- with the unit at `at`, and above `first` it begins with that unit, so it never adds text on the other side of `first`. Empty space between two
--- units belongs to neither.
function Units.reach(text: string, kind: Units.Kind, first: Unit, at: integer, count: integer, rendered?: boolean): Unit
  local down, place = at >= first.past, at
  if text:find("^%S", at) == nil then
    if at > 1 and text:find("^%S", at - 1) ~= nil then
      place = at - 1
    elseif down then
      place = #(text:sub(1, at - 1):gsub("%s+$", ""))
    else
      place = text:find("%S", at) or first.from
    end
  end
  if place >= first.from and place < first.past then return first end
  local one = only(text, kind, place, count, rendered)
  if one == nil then return first end
  return { from = if down then first.from else math.min(first.from, one.from) end, past = if down then math.max(first.past, one.past) else first.past end, level = first.level }
end

--- Returns the unit that one more click selects when the bytes from `from` up to `past` are selected: after a word the sentence, then the paragraph, then
--- each larger unit. If the selection is not a unit, returns the smallest one that contains it. Returns nil if nothing is larger.
function Units.wider(text: string, kind: Units.Kind, from: integer, past: integer, rendered?: boolean): Unit?
  local level = 1
  for _, one in ipairs(Units.around(text, kind, from, past, rendered)) do
    if one.from == from and one.past == past then
      level = one.level
    elseif one.level > math.min(level, 4) then
      return one
    end
  end
  return nil
end

--- Returns the smallest unit that is larger than the bytes from `from` up to `past`, or nil if there is none. For a cursor without a selection,
--- `from` equals `past`.
function Units.larger(text: string, kind: Units.Kind, from: integer, past: integer, rendered?: boolean): Unit?
  local first = if from < past then from else meant(text, from) end
  for _, one in ipairs(Units.around(text, kind, first, math.max(past, first + 1), rendered)) do
    if one.past - one.from > past - from then return one end
  end
  return nil
end

return Units
