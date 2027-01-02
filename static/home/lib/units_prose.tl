--- Finds the units of a Markdown text or of plain prose (lib/units.tl).

local Code = require("lib.units_code")
local Words = require("lib.units_words")

local record UnitsProse end

--- Returns the level of a heading, or nil if the line is not a heading.
local function heading(line: string): integer?
  local marks = line:match("^(#+)%s")
  return if marks ~= nil and #marks <= 6 then #marks else nil end
end
--- Returns the marker of a list item, or nil if the line is not an item.
local function item(line: string): string?
  local lead = line:match("^%s*[-*+]%s+") or line:match("^%s*%d+[.%)]%s+")
  return if lead ~= nil then lead .. (line:match("^%[[ xX]%]%s+", #lead + 1) or "") else nil end
end
local function fence(line: string): string?
  return line:match("^%s*```%s*(%w*)") or line:match("^%s*~~~%s*(%w*)")
end
local function quote(line: string): string? return line:match("^%s*>[%s>]*") end

--- Adds the units of a Markdown text or of plain prose.
function UnitsProse.prose(text: string, at: integer, add: Words.Sink)
  local lines = Words.lined(text)
  local here = Words.line_of(lines, at)
  add(1, #text + 1, 5)
  local function span(first: integer, last: integer, level: integer)
    add(assert(lines[first]).from, assert(lines[last]).past, level)
  end
  local opened, language = 0, ""
  for n = 1, here do
    local found = fence(assert(lines[n]).text)
    if found ~= nil then
      if opened == 0 then opened, language = n, found elseif n < here then opened = 0 end
    end
  end
  -- A section starts at its heading and ends before the next heading of the same or a higher level.
  local least = 7
  for n = here, 1, -1 do
    local its = heading(assert(lines[n]).text)
    if its ~= nil and its < least then
      least = its
      local last = n
      while lines[last + 1] ~= nil and (heading(assert(lines[last + 1]).text) or 7) > its do
        last = last + 1
      end
      span(n, last, 5)
    end
  end
  if opened > 0 then
    local close = opened + 1
    while lines[close] ~= nil and fence(assert(lines[close]).text) == nil do
      close = close + 1
    end
    span(opened, math.min(close, #lines), 5)
    if here > opened and here < close then
      local from, past = assert(lines[opened + 1]).from, assert(lines[close - 1]).past
      Code.code(text:sub(from, past - 1), at - from + 1, if Code.COMMENT[language] ~= nil then language else "output" end, Words.moved(add, from - 1))
    else
      Words.word(text, at, add)
    end
    return
  end
  local line = assert(lines[here])
  if line.blank then return end
  local function row(n: integer): boolean
    local its = lines[n]
    return its ~= nil and its.text:find("^%s*|") ~= nil
  end
  if row(here) then
    local from, past = line.from, line.past
    for n = line.from, line.past - 1 do
      if text:sub(n, n) == "|" then
        if n < at then
          from = n + 1
        elseif n > at then
          past = n
          break
        end
      end
    end
    Words.word(Words.masked(text), at, add)
    Words.enclosed(Words.masked(text:sub(from, past - 1)), math.max(at - from + 1, 1), Words.moved(add, from - 1))
    add(from, past, 3)
    span(here, here, 4)
    local first, last = here, here
    while row(first - 1) do
      first = first - 1
    end
    while row(last + 1) do
      last = last + 1
    end
    span(first, last, 5)
    return
  end
  -- A paragraph ends at an empty line, a heading or the next list item.
  local function stops(n: integer): boolean
    local its = lines[n]
    return its == nil or its.blank or heading(its.text) ~= nil or fence(its.text) ~= nil
  end
  local first, last = here, here
  if heading(line.text) == nil then
    while item(assert(lines[first]).text) == nil and not stops(first - 1) do
      first = first - 1
    end
    while not stops(last + 1) and item(assert(lines[last + 1]).text) == nil do
      last = last + 1
    end
  end
  local top = assert(lines[first])
  local lead = item(top.text)
  local from = top.from + #(top.text:match("^#+%s+") or lead or quote(top.text) or "")
  local its = text:sub(from, assert(lines[last]).past - 1):gsub("\n%s*>[%s>]*", function(found: string): string
    return (" "):rep(#found)
  end)
  Words.paragraph(its, math.max(at - from + 1, 1), Words.moved(add, from - 1))
  span(first, last, 4)
  if quote(line.text) ~= nil then
    local above, below = first, last
    while lines[above - 1] ~= nil and quote(assert(lines[above - 1]).text) ~= nil do
      above = above - 1
    end
    while lines[below + 1] ~= nil and quote(assert(lines[below + 1]).text) ~= nil do
      below = below + 1
    end
    span(above, below, 5)
  end
  if lead == nil then return end
  -- Add the item with its nested items, then the item that contains it, and then the whole list.
  local n = first
  while true do
    local depth = assert(lines[n]).depth
    local function below(k: integer): boolean
      local one = lines[k]
      if one ~= nil and one.blank then one = lines[k + 1] end
      return one ~= nil and not one.blank and one.depth > depth
    end
    local bottom = if n == first then last else n end
    while below(bottom + 1) do
      bottom = bottom + 1
    end
    span(n, bottom, 5)
    local up = n - 1
    while up >= 1 and (assert(lines[up]).blank or assert(lines[up]).depth >= depth) and heading(assert(lines[up]).text) == nil do
      up = up - 1
    end
    if depth == 0 or up < 1 or item(assert(lines[up]).text) == nil then break end
    n = up
  end
  local function of_list(k: integer): boolean
    local one = lines[k]
    return one ~= nil and not one.blank and (item(one.text) ~= nil or one.depth > 0)
  end
  while of_list(first - 1) do
    first = first - 1
  end
  while of_list(last + 1) do
    last = last + 1
  end
  span(first, last, 5)
end

return UnitsProse
