--- The marks on a window (lib/pins.tl) as the host draws them. Each mark belongs to words of the text, so it is at those words if the text changes or wraps.
---
--- The host knows where words stand, takes the pointer and draws the shapes. All else about a mark is here: on which words a stroke is, and which corner
--- of them each point of a mark stays with. lib/quote.tl finds the words in the text of now.

local Failure = require("cosmic.failure")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local type Pins = require("lib.pins")
local Quote = require("lib.quote")
local Shape = require("cosmic.shape")
local String = require("cosmic.string")
local Xml = require("cosmic.xml")

local record Drawing
  --- The words that a mark is on: the bytes from `from` to before `past`. If the words are gone, both are the place where they were, and `text` still has
  --- the words.
  record Place
    from: integer
    past: integer
    text: string
    box?: {number}
    --- The point of the mark, if it is stored.
    point?: Quote.Point
  end
  --- A shape of a drawing, or the conversation of a mark. Each shape is one for the host. The first one has the id of its mark, and the next ones have a
  --- number after it, such as `k3x9a7bq-2`.
  record Mark
    id: string
    kind: Host.Shape
    on: Place
    to?: Place
    --- The corners of a box, the ends of an arrow, or the place of a text.
    points?: {number}
    --- The lines of a pen, as in SVG.
    path?: string
    text?: string
    --- The words that it was drawn around and through ([`Pins.Shape`]).
    encloses?: {string}
    crosses?: {string}
    --- The texts of a comment, and whether it is closed.
    says?: {Pins.Said}
    closed?: boolean
    --- The address of the text as it was when the comment was made.
    old?: string
  end
  --- A shape of a mark: the id of the mark, and the number of the shape.
  record Part
    id: string
    n: integer
  end
end

--- The color of the lines in the picture. The page uses that of the theme.
local COLOR <const> = "#fe8c2c"
local STROKE <const> = Shape.record_of("lib.host.Stroke"):strict()
--- The number of letters in a line of a text on a window.
local LINE <const> = 36
local KINDS <const>: {string: Pins.Kind} = { box = "box", arrow = "arrow", text = "text", pen = "pen" }

--- Returns whether the words of a place are gone.
local function gone(place: Drawing.Place): boolean
  return place.text ~= "" and place.from == place.past
end

--- Returns the place of `point` in `body`.
local function place_of(point: Quote.Point, body: string): Drawing.Place
  local found = Quote.find(body, point)
  local from = if found ~= nil then found.from else math.min(point.offset, #body) + 1 end
  return { from = from, past = if found ~= nil then found.past else from end, text = point.quote, box = point.box, point = point }
end

--- Returns the id of the shape `n` of the mark `id`.
function Drawing.named(id: string, n: integer): string
  return if n > 1 then id .. "-" .. tostring(n) else id end
end

--- Returns the mark that has the shape `id`, and the number of the shape.
function Drawing.part_of(id: string): Drawing.Part
  local mark, n = id:match("^(.*)%-(%d+)$")
  return { id = mark or id, n = math.tointeger(tonumber(n or "1")) or 1 }
end

--- Returns what the host shows of `mark` on the text `body`: its conversation, and its shapes while it is open.
--- `numbers` has the number of each shape in its id. Without it, they are 1, 2 and so on.
function Drawing.of(mark: Pins.Mark, body: string, numbers?: {integer}): {Drawing.Mark}
  local out: mut {Drawing.Mark} = {}
  local closed = mark.state == "closed"
  if #mark.said > 0 then
    out[1] = { id = mark.id, kind = "comment", on = place_of(mark.on, body), says = mark.said, closed = if closed then true else nil end, old = Pins.old(mark) }
  end
  for i, one in ipairs(mark.shapes) do
    if closed then break end
    out[#out + 1] = {
      id = Drawing.named(mark.id, (numbers or {})[i] or i), kind = one.kind, on = place_of(one.on, body), to = if one.to ~= nil then place_of(one.to!, body) else nil end,
      points = one.points, path = one.pen, text = one.text, encloses = one.encloses, crosses = one.crosses,
    }
  end
  return out
end

--- Returns the point of the bytes from `from` to before `past` of `body`. A text without words has a point too, for a drawing on its window.
function Drawing.point(body: string, from: integer, past: integer, box?: {number}): Quote.Point
  local its = if past > from then Quote.at(body, from - 1, past) else nil end
  if its == nil then
    return { offset = from - 1, quote = "", before = "", after = "", box = box }
  end
  return { offset = its.offset, line = its.line, quote = its.quote, before = its.before, after = its.after, box = box }
end

--- Returns `mark`, which is a shape on `body`, as the service stores it.
function Drawing.shape(mark: Drawing.Mark, body: string): Pins.Shape
  local function point(place: Drawing.Place): Quote.Point
    local its = place.point
    if its == nil then return Drawing.point(body, place.from, place.past, place.box) end
    return { offset = its.offset, line = its.line, quote = its.quote, before = its.before, after = its.after, box = place.box }
  end
  return { kind = assert(KINDS[mark.kind]), on = point(mark.on), to = if mark.to ~= nil then point(mark.to!) else nil end, points = mark.points, pen = mark.path, text = mark.text, encloses = mark.encloses, crosses = mark.crosses }
end

--- Returns why `mark` cannot be drawn, or nil.
local function wrong(kind: Host.Shape, points?: {number}, path?: string, text?: string): string?
  if points ~= nil then
    if #points ~= (if kind == "text" then 2 else 4 end) then
      return "it does not have all its numbers"
    end
    for _, one in ipairs(points) do
      if one ~= one or math.abs(one) > 1e7 then return "its numbers are too large" end
    end
  end
  if kind == "pen" and (path or ""):find("^M[ML%d%s.,-]*$") == nil then
    return "`d` can contain only M, L and numbers"
  end
  if kind == "text" and String.trim(text or "") == "" then return "it has no words" end
  return nil
end

--- Returns `value` with one digit after the point.
local function number(value: number): string
  return (("%.1f"):format(value):gsub("%.0$", ""))
end

--- Calls `each` with each point of the lines of a pen, and returns the lines with the points that it returns.
local function each_point(path: string, each: function(x: number, y: number): (number, number)): string
  return (path:gsub("(-?[%d.]+)[%s,]+(-?[%d.]+)", function(a: string, b: string): string
    local x, y = each(tonumber(a) or 0, tonumber(b) or 0)
    return number(x) .. " " .. number(y)
  end))
end

--- Returns the smallest rectangle around the lines of a pen.
function Drawing.around(path: string): {number}
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  each_point(path, function(x: number, y: number): (number, number)
    left, top, right, bottom = math.min(left, x), math.min(top, y), math.max(right, x), math.max(bottom, y)
    return x, y
  end)
  return if left > right then { 0, 0, 0, 0 } else { left, top, right - left, bottom - top } end
end

--- Returns the lines of a pen with only those points that are needed to see their form.
local function slim(path: string): string
  return (path:gsub("[^M]+", function(line: string): string
    local xs: mut {number} = {}
    local ys: mut {number} = {}
    each_point(line, function(x: number, y: number): (number, number)
      xs[#xs + 1], ys[#ys + 1] = x, y
      return x, y
    end)
    local stays: mut {integer: boolean} = { [1] = true, [#xs] = true }
    -- The parts of the line whose points between their ends are not decided.
    local parts: mut {{integer}} = { { 1, #xs } }
    while #parts > 0 do
      local part = table.remove(parts)!
      local first, last = part[1]!, part[2]!
      if last - first < 2 then continue end
      local x1, y1, x2, y2 = xs[first]!, ys[first]!, xs[last]!, ys[last]!
      local long = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
      local far, at = 0.0, first
      for i = first + 1, last - 1 do
        local x, y = xs[i]!, ys[i]!
        local off = if long > 0 then math.abs((x2 - x1) * (y1 - y) - (x1 - x) * (y2 - y1)) / long else math.sqrt((x - x1) ^ 2 + (y - y1) ^ 2) end
        if off > far then far, at = off, i end
      end
      if far >= 0.8 then
        stays[at] = true
        parts[#parts + 1] = { first, at }
        parts[#parts + 1] = { at, last }
      end
    end
    local out: mut {string} = {}
    for i = 1, #xs do
      if stays[i] == true then out[#out + 1] = number(xs[i]!) .. " " .. number(ys[i]!) end
    end
    return table.concat(out, "L")
  end))
end

--- Returns whether `text` is the source of a picture, and nothing more.
local function is_picture(text: string): boolean
  local rest = text:match("^!%[[^%]\n]*%]%(([^\n]*)%)$")
  return rest ~= nil and rest:find("](", 1, true) == nil
end

--- Reads the mark that the person drew, which the host sent as JSON.
function Drawing.stroke(data: string): (Host.Stroke) | (nil, Failure)
  return STROKE:decode_into(data)
end

--- Returns the place of the words `first` to `last` of those that the host sent, in `body`.
local function spanned(near: Host.Near, first: integer, last: integer, body: string): Drawing.Place
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  for i = first, last do
    local one = near.words[i]!
    left, top, right, bottom = math.min(left, one.x), math.min(top, one.y), math.max(right, one.x + one.w), math.max(bottom, one.y + one.h)
  end
  local box: {number} = { left, top, right - left, bottom - top }
  local from, past = Lines.byte(near.text, near.words[first]!.from) + 1, Lines.byte(near.text, near.words[last]!.to) + 1
  local text = near.text:sub(from, past - 1)
  if text == "" then return { from = 1, past = 1, text = "", box = box } end
  local start = Lines.byte(body, near.at) + from
  if body:sub(start, start + #text - 1) == text then
    return { from = start, past = start + #text, text = text, box = box }
  end
  -- The text has changed since the host sent this.
  local was = Drawing.point(near.text, from, past, box)
  local now = place_of({ offset = Lines.byte(body, near.at) + was.offset, quote = was.quote, before = was.before, after = was.after, box = box }, body)
  return { from = now.from, past = now.past, text = now.text, box = box, point = if now.past == now.from then now.point else nil end }
end

--- Returns the words of a mark on `was` to which the person has added a line on `now`, in the same text. `near` has the words near the new line. If it
--- does not have all words from the first to the last one, the mark stays on `was`.
function Drawing.joined(was: Drawing.Place, now: Drawing.Place, near: Host.Near, body: string): Drawing.Place
  if was.past <= was.from or now.past <= now.from or is_picture(was.text) or is_picture(now.text) then
    return was
  end
  local from, past = math.min(was.from, now.from), math.max(was.past, now.past)
  local first: integer? = nil
  for i = 1, #near.words do
    local one = spanned(near, i, i, body)
    if one.from == from then first = i end
    if first ~= nil and one.past == past then return spanned(near, first, i, body) end
  end
  return was
end

--- Returns the place of the words that a stroke is on: those in the rectangle from `x1`, `y1` to `x2`, `y2`, or else the word that is nearest to its
--- middle. If the text has no words, the stroke is on the window.
local function covered(near: Host.Near, body: string, x1: number, y1: number, x2: number, y2: number): Drawing.Place
  local first: integer? = nil
  local last, best, least = 0, 0, math.huge
  local x, y = (x1 + x2) / 2, (y1 + y2) / 2
  for i, one in ipairs(near.words) do
    local middle = one.x + one.w / 2
    -- A flat rectangle, as of a line under words, goes through them, and a higher one has their middles.
    local level = if y2 - y1 < one.h then y >= one.y and y <= one.y + one.h else one.y + one.h / 2 >= y1 and one.y + one.h / 2 <= y2 end
    if level and middle >= x1 and middle <= x2 then
      first, last = first or i, i
    end
    local far = math.sqrt(math.max(one.x - x, 0, x - one.x - one.w) ^ 2 + math.max(one.y - y, 0, y - one.y - one.h) ^ 2)
    if far < least then best, least = i, far end
  end
  for i = first or 1, last do
    -- A picture with words beside it changes its size alone, so the mark is only on the picture.
    local one = near.words[i]!
    if is_picture(near.text:sub(Lines.byte(near.text, one.from) + 1, Lines.byte(near.text, one.to))) then
      return spanned(near, i, i, body)
    end
  end
  if first ~= nil then return spanned(near, first, last, body) end
  if best > 0 then return spanned(near, best, best, body) end
  return { from = 1, past = 1, text = "", box = { 0, 0, 0, 0 } }
end

--- Returns whether the point is inside the closed line through the points.
local function inside(xs: {number}, ys: {number}, x: number, y: number): boolean
  local within, k = false, #xs
  for i = 1, #xs do
    local x1, y1, x2, y2 = xs[i]!, ys[i]!, xs[k]!, ys[k]!
    if (y1 > y) ~= (y2 > y) and x < ((x2 - x1) * (y - y1)) / (y2 - y1) + x1 then
      within = not within
    end
    k = i
  end
  return within
end

--- Returns the words of `near` that have a number in `marked`. Those that follow each other in a line are one string.
local function phrases(near: Host.Near, marked: {integer: boolean}): {string}?
  local out: mut {string} = {}
  local i = 1
  while i <= #near.words do
    if marked[i] ~= true then
      i = i + 1
      continue
    end
    local from = Lines.byte(near.text, near.words[i]!.from) + 1
    local all = near.text:sub(from, Lines.byte(near.text, near.words[i]!.to))
    i = i + 1
    while i <= #near.words and marked[i] == true do
      local more = near.text:sub(from, Lines.byte(near.text, near.words[i]!.to))
      if more:find("\n", 1, true) ~= nil then break end
      all = more
      i = i + 1
    end
    -- A picture that is the whole text of its window has no words.
    if all ~= "" then table.insert(out, all) end
  end
  return if #out > 0 then out else nil end
end

--- Returns the words that the lines of a shape are around, and those that they go through or underline.
local function touched(near: Host.Near, path: string): ({string}?, {string}?)
  local around: mut {integer: boolean} = {}
  local through: mut {integer: boolean} = {}
  for line in path:gmatch("[^M]+") do
    local xs: mut {number} = {}
    local ys: mut {number} = {}
    each_point(line, function(x: number, y: number): (number, number)
      xs[#xs + 1], ys[#ys + 1] = x, y
      return x, y
    end)
    if #xs == 0 then continue end
    local long = 0.0
    for i = 2, #xs do
      long = long + math.sqrt((xs[i]! - xs[i - 1]!) ^ 2 + (ys[i]! - ys[i - 1]!) ^ 2)
    end
    -- A hand leaves a circle a little open.
    local closed = #xs > 2 and math.sqrt((xs[#xs]! - xs[1]!) ^ 2 + (ys[#ys]! - ys[1]!) ^ 2) < long / 4
    local flat = Drawing.around(line)[4]! < 14
    local holds = false
    for i, one in ipairs(near.words) do
      if closed and not flat and inside(xs, ys, one.x + one.w / 2, one.y + one.h / 2) then
        around[i], holds = true, true
      end
    end
    -- A circle around words also touches some beside them, and means only those inside.
    if holds then continue end
    for i, one in ipairs(near.words) do
      -- A flat line that is a little below the words underlines them.
      local low = one.y + one.h * 0.9 + (if flat then 8 else 0 end)
      for k = 1, #xs do
        local x1, y1 = xs[math.max(k - 1, 1)]!, ys[math.max(k - 1, 1)]!
        local x2, y2 = xs[k]!, ys[k]!
        local steps = math.max(1, math.ceil(math.max(math.abs(x2 - x1), math.abs(y2 - y1)) / 3))
        for n = 0, steps do
          local x, y = x1 + ((x2 - x1) * n) / steps, y1 + ((y2 - y1) * n) / steps
          if x > one.x + 1 and x < one.x + one.w - 1 and y > one.y + one.h * 0.1 and y < low then
            through[i] = true
          end
        end
        if through[i] == true then break end
      end
    end
  end
  for i in pairs(around) do
    through[i] = nil
  end
  return phrases(near, around), phrases(near, through)
end

--- Returns the mark for what the person drew. If it has the `id` of one of `marks`, it is that mark after a change. Another one has no id yet.
function Drawing.taken(marks: {Drawing.Mark}, its: Host.Stroke, body: string): (Drawing.Mark) | (nil, Failure)
  if its.kind == "comment" then
    return nil, Failure.new("stroke: a comment is not drawn. Write `comment` to `ctl`")
  end
  if its.kind == "erase" then
    return nil, Failure.new("stroke: the eraser draws nothing. Write `erase` and the ids of the marks to `ctl`")
  end
  local was: Drawing.Mark? = nil
  for _, one in ipairs(marks) do
    if one.id == its.id then was = one end
  end
  if its.id ~= nil and (was == nil or was!.kind ~= its.kind) then
    return nil, Failure.new("stroke: there is no " .. its.kind .. " with the id " .. its.id!)
  end
  local at, near = its.points, its.near
  local path = if its.path ~= nil then slim(its.path!) else nil end
  if was ~= nil and at == nil and path == nil then
    -- Only the words of a text changed.
    at, path = was!.points, was!.path
  elseif near == nil or (at == nil and path == nil) then
    return nil, Failure.new("stroke: it has no numbers, or not the words near them")
  end
  local text = its.text or (if was ~= nil then was!.text else nil end)
  local fault = wrong(its.kind, at, path, text)
  if fault ~= nil then return nil, Failure.new("stroke: " .. fault) end
  local id = its.id or ""
  if near == nil then
    return { id = id, kind = its.kind, on = was!.on, to = was!.to, points = at, path = path, text = text, encloses = was!.encloses, crosses = was!.crosses }
  end
  --- Returns the place of the rectangle, or that of the end which the person did not move. The host sent the present rectangle of its words.
  local function place(stays?: Drawing.Place, box?: {number}, x1: number, y1: number, x2: number, y2: number): Drawing.Place
    -- The numbers of an arrow without a rectangle count from the start of the text, and that stays so.
    if stays ~= nil and stays.box == nil and was!.points ~= nil then return stays end
    if stays ~= nil and box ~= nil then
      return { from = stays.from, past = stays.past, text = stays.text, point = stays.point, box = box }
    end
    return covered(near, body, x1, y1, x2, y2)
  end
  local on: Drawing.Place
  local to: Drawing.Place? = nil
  if its.kind == "arrow" and at ~= nil then
    on = place(if was ~= nil and its.moved == 2 then was!.on else nil end, its.on, at[1]!, at[2]!, at[1]!, at[2]!)
    to = place(if was ~= nil and its.moved == 1 then was!.to else nil end, its.to, at[3]!, at[4]!, at[3]!, at[4]!)
  elseif its.kind == "text" and at ~= nil then
    on = place(nil, nil, at[1]!, at[2]! - 5, at[1]!, at[2]! - 5)
  elseif its.kind == "box" and at ~= nil then
    on = place(nil, nil, at[1]!, at[2]!, at[3]!, at[4]!)
  else
    local box = Drawing.around(path or "")
    local x, y, w, h = box[1]!, box[2]!, box[3]!, box[4]!
    -- A flat line is below its words or through them. A circle is a little larger than its words.
    on = if h < 14 then place(nil, nil, x, y - 6, x + w, y - 6) else place(nil, nil, x + w * 0.05, y + h * 0.1, x + w * 0.95, y + h * 0.9) end
  end
  local encloses: {string}? = nil
  local crosses: {string}? = nil
  if its.kind == "box" and at ~= nil then
    encloses, crosses = touched(near, ("M%f %fL%f %fL%f %fL%f %fL%f %f"):format(at[1]!, at[2]!, at[3]!, at[2]!, at[3]!, at[4]!, at[1]!, at[4]!, at[1]!, at[2]!))
  elseif path ~= nil then
    encloses, crosses = touched(near, path)
  end
  return { id = id, kind = its.kind, on = on, to = to, points = at, path = path, text = text, encloses = encloses, crosses = crosses }
end

--- Returns the start of the letter at which a mark is without its words, and the byte after it: the next letter, or else the last one.
local function beside_letter(body: string, from: integer): (integer, integer)
  local at = body:find("[%w\194-\244]", from)
  local back = math.min(from, #body)
  while at == nil and back > 0 do
    if body:find("^[%w\194-\244]", back) ~= nil then at = back end
    back = back - 1
  end
  if at == nil then return 1, 1 end
  local _, last = body:find("^.[\128-\191]*", at)
  return at, (last or at) + 1
end

--- Returns the words of a text in lines.
local function rows(text: string): {string}
  local out: mut {string} = { "" }
  for word in text:gmatch("%S+") do
    local last = out[#out]!
    if last == "" then
      out[#out] = word
    elseif (utf8.len(last) or #last) + (utf8.len(word) or #word) >= LINE then
      out[#out + 1] = word
    else
      out[#out] = last .. " " .. word
    end
  end
  return out
end

--- Returns what gives a place of `body` for the host, which counts in UTF-16 units. `loose` says that the numbers of the mark do not belong to a
--- rectangle of words, as in a file that a program wrote. They count from the start of the text.
local function spots(body: string): function(place: Drawing.Place, loose: boolean): Host.Spot
  local known, count = 0, 0
  --- Returns the number of units in the first `bytes` bytes, counted from the last place that was asked for.
  local function units(bytes: integer): integer
    if bytes >= known then
      count = count + Lines.units(body:sub(known + 1, bytes), bytes - known)
    else
      count = count - Lines.units(body:sub(bytes + 1, known), known - bytes)
    end
    known = bytes
    return count
  end
  return function(place: Drawing.Place, loose: boolean): Host.Spot
    if loose then return { from = 0, to = 0 } end
    local from, past = place.from, place.past
    if gone(place) then from, past = beside_letter(body, from) end
    local picture = not gone(place) and (place.text == "" or is_picture(place.text))
    local wide = if picture and place.box ~= nil then place.box![3] else nil end
    return { from = units(from - 1), to = units(past - 1), picture = if picture then true else nil end, wide = if wide ~= nil and wide > 0 then wide else nil end }
  end
end

--- Returns the drawn marks of `marks` for the host. The comments are not among them.
function Drawing.sent(marks: {Drawing.Mark}, body: string): {Host.Mark}
  local spot = spots(body)
  --- Returns the point `x`, `y` as a distance from a corner of the words: the first one, or the last one.
  local function point(place: Drawing.Place, x: number, y: number, last?: boolean): {number}
    local box = place.box or { 0, 0, 0, 0 }
    local part = if last == true then 1 else 0 end
    return { part, part, x - box[1]! - part * box[3]!, y - box[2]! - part * box[4]! }
  end
  local out: mut {Host.Mark} = {}
  for _, one in ipairs(marks) do
    if one.kind == "comment" then continue end
    local on, at = one.on, one.points
    local to = one.to or on
    local points: {{number}}? = nil
    if one.kind == "box" then
      -- The box keeps its distance from the words at each side, so it grows and shrinks with them.
      points = if at ~= nil then { point(on, at[1]!, at[2]!), point(on, at[3]!, at[4]!, not gone(on) and on.box ~= nil) } else { { 0, 0, -4, -2 }, { 1, 1, 4, 2 } } end
    elseif one.kind == "text" then
      points = if at ~= nil then { point(on, at[1]!, at[2]!) } else { { 0, 1, 0, 18 } } end
    elseif one.kind == "arrow" and at ~= nil then
      points = { point(on, at[1]!, at[2]!), point(to, at[3]!, at[4]!) }
    end
    local path = if one.kind == "pen" then each_point(one.path or "", function(x: number, y: number): (number, number)
      local its = point(on, x, y)
      return its[3]!, its[4]!
    end) else nil end
    local numbers = at ~= nil or path ~= nil
    out[#out + 1] = {
      id = one.id, kind = one.kind, on = spot(on, numbers and on.box == nil), to = if one.to ~= nil then spot(to, numbers and to.box == nil) else nil end,
      points = points, path = path, text = one.text, lines = if one.text ~= nil then rows(one.text!) else nil end, pale = if gone(on) or gone(to) then true else nil end,
    }
  end
  return Json.array(out)
end

--- Returns the open comments of `marks` for the host. `html` renders a text of one, with its writer and its time. `drafts` has the words of the person that are not in a comment yet. A
--- closed comment stays there while it has some.
function Drawing.talks(marks: {Drawing.Mark}, body: string, html: function(said: Pins.Said, old?: string): string, folded: {string: boolean}, drafts: {string: string}): {Host.Remark}
  local spot = spots(body)
  local out: mut {Host.Remark} = {}
  for _, one in ipairs(marks) do
    local draft = drafts[one.id]
    if one.kind ~= "comment" or (one.closed == true and draft == nil) then continue end
    local says: mut {Host.Said} = {}
    for i, its in ipairs(one.says or {}) do
      says[i] = { text = its.text, html = html(its, if i == 1 and gone(one.on) then one.old else nil end) }
    end
    local said = one.says or {}
    local last = said[#said]
    local line = ""
    if last ~= nil then
      -- The page cuts it to its space. Nobody reads more than this there.
      line = (last.by or "you") .. ": " .. String.as_utf8(String.trim((last.text:gsub("%s+", " "))):sub(1, 300)) .. (if #said > 1 then " (" .. tostring(#said) .. ")" else "" end)
    end
    out[#out + 1] = { id = one.id, on = spot(one.on, false), says = Json.array(says), line = line, pale = if gone(one.on) then true else nil end, folded = if folded[one.id] == true and one.closed ~= true then true else nil end, closed = one.closed, draft = draft }
  end
  return Json.array(out)
end

--- Returns the words of a place for a title.
local function quoted(place: Drawing.Place): string
  local text = String.trim((place.text:gsub("%s+", " ")))
  if utf8.len(text) == nil or utf8.len(text)! > 80 then
    text = text:sub(1, (utf8.offset(text, 80) or 80) - 1) .. "…"
  end
  return if text == "" then "the window" else "“" .. text .. "”" .. (if gone(place) then " (deleted)" else "" end) end
end

--- Says in words what a mark is.
function Drawing.title(mark: Drawing.Mark): string
  local on = quoted(mark.on)
  if mark.kind == "arrow" then
    return "Arrow from " .. on .. (if mark.to ~= nil then " to " .. quoted(mark.to!) else "" end)
  end
  return (if mark.kind == "box" then "Box around " elseif mark.kind == "text" then "Text at " else "Drawing on " end) .. on
end

--- Returns `text` without the control characters that XML does not have.
local function clean(text: string): string
  return (text:gsub("[%z\1-\8\11\12\14-\31]", " "))
end

--- Returns a picture of the shapes `marks`, which are on the text with the name `name`, as SVG.
function Drawing.picture(marks: {Drawing.Mark}, name: string): (string) | (nil, Failure)
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  local function reaches(x: number, y: number)
    left, top, right, bottom = math.min(left, x), math.min(top, y), math.max(right, x), math.max(bottom, y)
  end
  local out: mut {Xml.Event} = {}
  local function titled(text: string)
    out[#out + 1] = { kind = "start", name = "title", attributes = {} }
    out[#out + 1] = { kind = "text", text = text }
    out[#out + 1] = { kind = "end", name = "title" }
  end
  local function line() out[#out + 1] = { kind = "text", text = "\n" } end
  local root: mut {string: string} = { xmlns = "http://www.w3.org/2000/svg", fill = "none", stroke = COLOR, ["stroke-width"] = "2.5", ["stroke-linecap"] = "round", ["stroke-linejoin"] = "round", ["font-family"] = "sans-serif", ["font-size"] = "15" }
  out[1] = { kind = "start", name = "svg", attributes = root }
  line()
  titled("Marks on " .. name)
  line()
  for _, event in ipairs(assert(Xml.events('<defs><marker id="head" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="5" markerHeight="5" orient="auto"><path d="M2 1L8 5L2 9"/></marker></defs>'))) do
    out[#out + 1] = event
  end
  line()
  for _, one in ipairs(marks) do
    local its: mut {string: string} = { id = one.id, ["data-on"] = clean(one.on.text) }
    if one.to ~= nil then its["data-to"] = clean(one.to!.text) end
    local at, element = one.points, "path"
    if at ~= nil then
      for i = 1, #at, 2 do
        reaches(at[i]!, at[i + 1]!)
      end
    end
    if one.kind == "box" then
      element = "rect"
      if at ~= nil then
        its["x"], its["y"], its["width"], its["height"], its["rx"] = number(at[1]!), number(at[2]!), number(at[3]! - at[1]!), number(at[4]! - at[2]!), "4"
      end
    elseif one.kind == "arrow" then
      element, its["marker-end"] = "line", "url(#head)"
      if at ~= nil then
        its["x1"], its["y1"], its["x2"], its["y2"] = number(at[1]!), number(at[2]!), number(at[3]!), number(at[4]!)
      end
    elseif one.kind == "text" then
      element, its["fill"], its["stroke"] = "text", COLOR, "none"
      if at ~= nil then
        its["x"], its["y"] = number(at[1]!), number(at[2]!)
        reaches(at[1]! + 8 * #(one.text or ""), at[2]! - 16)
      end
    else
      its["d"] = one.path or ""
      for x, y in (one.path or ""):gmatch("(-?[%d.]+)[%s,]+(-?[%d.]+)") do
        reaches(tonumber(x) or 0, tonumber(y) or 0)
      end
    end
    out[#out + 1] = { kind = "start", name = element, attributes = its }
    titled(clean(Drawing.title(one)))
    if one.kind == "text" then
      local said = clean(one.text or "")
      out[#out + 1] = { kind = "text", text = said }
    end
    out[#out + 1] = { kind = "end", name = element }
    line()
  end
  if left <= right then
    root["viewBox"] = number(left - 16) .. " " .. number(top - 16) .. " " .. number(right - left + 32) .. " " .. number(bottom - top + 32)
  end
  out[#out + 1] = { kind = "end", name = "svg" }
  local text, why = Xml.write(out)
  if text == nil then return nil, why end
  return text .. "\n"
end

return Drawing
