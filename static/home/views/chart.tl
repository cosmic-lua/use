--- Draws lines that have a name and numbers, such as `Monday 12`, or `Monday,12` in CSV. What the lines contain decides the form:
---
---     Monday 12                        a bar for each line
---     2026-12-28T20:23:31Z 1104        a line over time, if each name is a time
---     localhost 4 60 212               a spread, if each line has three numbers: half of all are up to the first one, 95%
---                                      up to the second one, and the third one is the most
---
--- A line without a number is the heading of the chart, such as `the start of the page, in ms`.

local Parts = require("lib.parts")
local Shown = require("lib.shown")
local String = require("cosmic.string")
local Svg = require("cosmic.svg")
local Time = require("cosmic.time")

--- The width of a chart. A narrower window makes all of it smaller, so it is not much wider than a phone.
local WIDE <const> = 440
--- The mean width of a letter, and of one of Chinese, Japanese or Korean or an emoji, the space between two parts,
--- and the height of a line, of a bar and of a chart over time.
local LETTER <const>, BROAD <const>, GAP <const>, STEP <const>, THICK <const>, HIGH <const> = 6.4, 11, 10, 20, 10, 100
--- The widest name that shows in full.
local NAME_MOST <const> = 180

local record Row
  name: string
  --- The numbers as the text has them, as the chart shows them, and their values.
  words: {string}
  short: {string}
  sizes: {number}
end

--- Returns the number `word` with at most six digits, but with all digits before the point as far as they fit.
local function shorter(word: string, size: number): string
  if #word <= 7 then return word end
  local whole = ("%.0f"):format(size)
  return if math.abs(size) >= 1e5 and #whole <= 12 then whole else ("%.6g"):format(size) end
end

--- Returns the row of `line` with its last `count` numbers, or nil if it has fewer.
local function row_of(line: string, count: integer): Row?
  local name = line
  local words: mut {string} = {}
  local short: mut {string} = {}
  local sizes: mut {number} = {}
  for _ = 1, count do
    local before, word = name:match("^(.-)[,%s]%s*(-?[%d.]+)%s*$")
    local size = tonumber(word or "")
    if before == nil or word == nil or size == nil or math.abs(size) > 1e100 then return nil end
    name = before
    table.insert(words, 1, word)
    table.insert(short, 1, shorter(word, size))
    table.insert(sizes, 1, size + 0.0)
  end
  return { name = String.trim(name), words = words, short = short, sizes = sizes }
end

--- Returns the text `words` at a place. `anchor` is the part of it that is there: `start`, `middle` or `end`.
local function label(x: number, y: number, words: string, anchor: string): Svg.Node
  return Svg.text(x, y, words, { class = "at", ["text-anchor"] = anchor })
end

--- Returns a node that shows `words` at the mouse, with what it is about.
local function about(words: string, ...: Svg.Node): Svg.Node
  local title = Svg.el("title")
  title.text = words
  return Svg.el("g", nil, title, ...)
end

--- Returns the width of the letter with the number `code`.
local function broad(code: integer): number
  return if code >= 0x1100 then BROAD else LETTER end
end

local function width_of(words: string): number
  local out = 0.0
  for _, code in utf8.codes(words) do
    out = out + broad(code)
  end
  return out
end

--- Returns `words`, without its middle if it is wider than `most`: names of the same kind often have the same start or the same end.
local function fit(words: string, most: number): string
  if width_of(words) <= most then return words end
  local codes: mut {integer} = {}
  for _, code in utf8.codes(words) do
    codes[#codes + 1] = code
  end
  local head, tail, from, to = "", "", 1, #codes
  local room = most - LETTER
  while from <= to do
    local at_head = from - 1 <= #codes - to
    local code = codes[if at_head then from else to end]!
    room = room - broad(code)
    if room < 0 then break end
    if at_head then
      head, from = head .. utf8.char(code), from + 1
    else
      tail, to = utf8.char(code) .. tail, to - 1
    end
  end
  return head .. "…" .. tail
end

--- Returns the least of `sizes` and 0, and the most of them and 0.
local function range(sizes: {number}): (number, number)
  local least, most = 0.0, 0.0
  for _, size in ipairs(sizes) do
    least, most = math.min(least, size), math.max(most, size)
  end
  return least, most
end

--- Draws a lying bar for each row, with the numbers at the right. A row with three numbers has a bar in three tones.
local function bars(rows: {Row}, count: integer): (Svg.Node, number)
  local HEADS <const> = { "half", "95%", "max" }
  local names = 0.0
  local all: mut {number} = {}
  local columns: mut {number} = {}
  for i = 1, count do
    columns[i] = if count > 1 then width_of(HEADS[i] or "") else 0.0 end
  end
  local short: mut {string} = {}
  for n, row in ipairs(rows) do
    short[n] = fit(row.name, NAME_MOST)
    names = math.max(names, width_of(short[n]!))
    for i, size in ipairs(row.sizes) do
      all[#all + 1] = size
      columns[i] = math.max(columns[i]!, width_of(row.short[i]!))
    end
  end
  local least, most = range(all)
  local left = names + GAP
  local right: number = WIDE - GAP
  for _, wide in ipairs(columns) do
    right = right - wide - (if count > 1 then GAP else 0 end)
  end
  local scale = if most > least then math.max(right - left, 0) / (most - least) else 0 end
  local zero = left - least * scale
  local out: mut {Svg.Node} = {}
  local top = if count > 1 then STEP else 0 end
  if count > 1 then
    local x = right
    for i, wide in ipairs(columns) do
      x = x + GAP + wide
      out[#out + 1] = label(x, 14, HEADS[i] or "", "end")
    end
  end
  for n, row in ipairs(rows) do
    local y = top + (n - 1) * STEP
    local its: mut {Svg.Node} = { label(0, y + 14, short[n]!, "start") }
    local x = right
    for i, size in ipairs(row.sizes) do
      local wide = math.abs(size) * scale
      its[#its + 1] = Svg.rect(if size < 0 then zero - wide else zero end, y + (STEP - THICK) / 2, wide, THICK, { class = "bar", opacity = if i == 1 then 1 else 0.35 end })
      if count > 1 then
        x = x + GAP + columns[i]!
        its[#its + 1] = label(x, y + 14, row.short[i]!, "end")
      else
        its[#its + 1] = label(zero + math.max(size, 0) * scale + GAP / 2, y + 14, row.short[i]!, "start")
      end
    end
    out[#out + 1] = about(row.name .. ": " .. table.concat(row.words, ", "), Svg.all(its))
  end
  local bottom = top + #rows * STEP
  out[#out + 1] = Svg.line(zero, top, zero, bottom, { class = "axis" })
  return Svg.all(out), bottom
end

--- Returns 1, 2 or 5 times a power of ten: the step of an axis from `least` to `most` that has at most four of them.
local function step_of(least: number, most: number): number
  local rough = (most - least) / 4
  if rough < 1e-100 then return 1 end
  local ten = 10 ^ math.floor(math.log(rough, 10))
  for _, times in ipairs({ 1, 2, 5 }) do
    if times * ten >= rough * 0.999 then return times * ten end
  end
  return 10 * ten
end

--- Returns the time `at` for an axis: the hour, the day, or both, as far as `span`, the length of the axis in ns, needs them. The day of
--- `first` shows already.
local function moment(at: Time.Instant, span: number, first: Time.Instant?): string
  local its = Time.civil(at, Shown.zone)
  local day = ("%d-%02d-%02d"):format(its.year, its.month, its.day)
  local hour = ("%d:%02d"):format(its.hour, its.minute)
  if span > 3 * 86400 * 1000000000 then return day end
  return if first == nil or Time.civil(first, Shown.zone).day ~= its.day then day .. " " .. hour else hour end
end

--- Draws a line through the rows, whose names are the times `at`.
local function over_time(rows: {Row}, at: {Time.Instant}): (Svg.Node, number)
  local order: mut {integer} = {}
  local sizes: mut {number} = {}
  for i, row in ipairs(rows) do
    order[i], sizes[i] = i, row.sizes[1]!
  end
  table.sort(order, function(a: integer, b: integer): boolean
    if at[a] ~= at[b] then return at[a]! < at[b]! end
    return a < b
  end)
  local least, most = range(sizes)
  local step = step_of(least, most)
  local from, to = math.floor(least / step), math.max(math.ceil(most / step), 1)
  local ticks: mut {string} = {}
  local left = 0.0
  for i = from, to do
    ticks[#ticks + 1] = ("%.10g"):format(i * step)
    left = math.max(left, width_of(ticks[#ticks]!) + GAP)
  end
  local first, last = at[order[1]!]!, at[order[#order]!]!
  -- Two times can be further apart than an integer can say.
  local span = (last + 0.0) - (first + 0.0)
  local final = rows[order[#order]!]!.short[1]!
  local right = WIDE - width_of(final) - GAP
  local function y_of(size: number): number
    return GAP + HIGH * (1 - (size / step - from) / (to - from))
  end
  local out: mut {Svg.Node} = {}
  for i = from, to do
    local y = y_of(i * step)
    out[#out + 1] = Svg.line(left, y, right, y, { class = "axis", opacity = if i == 0 then 1 else 0.5 end })
    out[#out + 1] = label(left - GAP, y + 4, ticks[i - from + 1]!, "end")
  end
  local path: mut {string} = {}
  local dots: mut {Svg.Node} = {}
  for n, i in ipairs(order) do
    local x = if span > 0 then left + (right - left) * (((at[i]! + 0.0) - (first + 0.0)) / span) else (left + right) / 2 end
    local y = y_of(sizes[i]!)
    path[n] = Svg.f("{} {}", math.floor(x * 10 + 0.5) / 10, math.floor(y * 10 + 0.5) / 10)
    -- With many points, dots would hide the line.
    if #order <= 40 then
      dots[#dots + 1] = about(Shown.long(rows[i]!.name) .. ": " .. rows[i]!.words[1]!, Svg.circle(x, y, 3, { class = "bar" }))
    end
    if n == #order then out[#out + 1] = label(x + GAP * 0.7, y + 4, final, "start") end
  end
  out[#out + 1] = Svg.path("M" .. table.concat(path, "L"), { class = "line", fill = "none", ["stroke-width"] = 2, ["stroke-linejoin"] = "round" })
  local bottom = GAP + HIGH + 18
  if span > 0 then
    out[#out + 1] = label(left, bottom, moment(first, span, nil), "start")
    out[#out + 1] = label(right, bottom, moment(last, span, first), "end")
  else
    out[#out + 1] = label((left + right) / 2, bottom, moment(first, 0, nil), "middle")
  end
  return Svg.all({ Svg.all(out), Svg.all(dots) }), bottom + 6
end

return function(given: string): Parts.Node
  -- A text that is no UTF-8 has no letters to measure.
  local text = if utf8.len(given) == nil then given:gsub("[\128-\255]+", "?") else given end
  local ones: mut {Row} = {}
  local threes: mut {Row} = {}
  local heads: mut {string} = {}
  local at: mut {Time.Instant} = {}
  for line in String.lines(text) do
    local one, three = row_of(line, 1), row_of(line, 3)
    if one ~= nil then
      ones[#ones + 1] = one
      local when, _ = Time.parse_rfc3339(one.name)
      if when ~= nil then at[#at + 1] = when end
    elseif String.trim(line) ~= "" then
      heads[#heads + 1] = String.trim(line)
    end
    if three ~= nil then threes[#threes + 1] = three end
  end
  local top = #heads * STEP
  local all: mut {Svg.Node} = {}
  for i, head in ipairs(heads) do
    all[i] = about(head, label(0, i * STEP - 7, fit(head, WIDE), "start"))
  end
  local drawn, high = Svg.none(), 0.0
  if #ones > 0 then
    if #at == #ones then
      drawn, high = over_time(ones, at)
    elseif #threes == #ones then
      drawn, high = bars(threes, 3)
    else
      drawn, high = bars(ones, 1)
    end
  end
  return { kind = "picture", picture = Svg.svg(WIDE, math.max(top + high, 1), { class = "chart" }, Svg.all(all), Svg.translate(0, top, drawn)) }
end
