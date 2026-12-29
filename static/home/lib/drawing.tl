--- The marks that a person or a program draws on a window. Each mark belongs to words of the text, so it follows them if the text changes or wraps.
--- The marks of `plan.md` are the file `plan.md.marks.svg`:
---
---     <svg xmlns="http://www.w3.org/2000/svg">
---       <rect id="m1" data-on="two cups" x="16" y="40" width="70" height="24"><title>Box around “two cups”</title></rect>
---       <line id="m2" data-on="beans" data-to="shopping" x1="60" y1="90" x2="200" y2="140"/>
---       <text id="m3" data-on="beans" x="80" y="90">which ones?</text>
---       <path id="m4" data-on="oven" d="M10 200L14 204"/>
---       <g id="c1" data-on="two cups" data-state="open">
---         <title>Comment on “two cups”</title>
---         <text data-at="2026-12-29T05:01:15Z">is this enough?</text>
---         <text data-at="2026-12-29T05:03:40Z" data-by="+Claude">For four people, yes.</text>
---       </g>
---     </svg>
---
--- A `<g>` is a comment: the words of each person and agent, the first one first. A text without `data-by` is by the person. A comment with the state
--- `closed` stays in the file, and the page does not show it.
---
--- `data-on` has the words of the source text that the mark is on, and `data-to` those at the end of an arrow. A program has to write only these: without
--- numbers, the page places the mark at the words. `data-on-at` (`3:5`, the line and the character) says which of several equal words is meant,
--- and `data-on-near` finds them if the lines have moved (lib/fragment.tl).
--- If words of these were deleted, `data-on-was` has all of them, and `data-on` those that are left.
--- `data-on-box` is the rectangle of the words, `x y width height`, when the mark was drawn.
---
--- The host knows where words stand, takes the pointer and draws the shapes. All else about a mark is here: on which words a stroke is, where these words
--- are after an edit, and which corner of them each point of a mark stays with.

local Failure = require("cosmic.failure")
local Fragment = require("lib.fragment")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Shape = require("cosmic.shape")
local String = require("cosmic.string")
local Updates = require("lib.updates")
local Xml = require("cosmic.xml")

local record Drawing
  --- The words that a mark is on: the bytes from `from` to before `past`. If the words are gone, both are the place where they were, and `text` still has
  --- the words.
  record Place
    from: integer
    past: integer
    text: string
    --- All the words, if some of them were deleted since.
    whole?: string
    --- The distance of the deleted words from the start of what was deleted with them.
    inside?: integer
    box?: {number}
  end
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
    --- The texts of a comment, and whether it is closed.
    says?: {Said}
    closed?: boolean
  end
  --- A text of a comment: when it was written, and the name of the agent that wrote it. The person has none.
  record Said
    at: string
    by?: string
    text: string
  end
  --- Marks after a change of their text, and whether the host has to get them again.
  record Moved
    marks: {Mark}
    touched: boolean
  end
end

--- The color of the lines in the file. The page uses that of the theme.
local COLOR <const> = "#fe8c2c"
local STROKE <const> = Shape.record_of("lib.host.Stroke"):strict()
--- The number of letters in a line of a text on a window.
local LINE <const> = 36
--- The elements of the file, and their attributes for `points`.
local ELEMENTS <const>: {string: Host.Shape} = { rect = "box", line = "arrow", text = "text", path = "pen", g = "comment" }

--- Returns whether the words of a place are gone.
local function gone(place: Drawing.Place): boolean
  return place.text ~= "" and place.from == place.past
end

--- Returns the place of `text` in `body` that is nearest to the byte `near`, or nil.
local function nearest(body: string, text: string, near: integer): integer?
  if body:sub(near, near + #text - 1) == text then return near end
  local best: integer? = nil
  local at = body:find(text, 1, true)
  while at ~= nil do
    if best ~= nil and at - near > near - best then break end
    best = at
    at = body:find(text, at + 1, true)
  end
  return best
end

--- Finds the words of `place` in `body` again. If they have changed, looks for the most similar ones, as for the address of a note.
local function settled(place: Drawing.Place, body: string): Drawing.Place
  local near = math.max(1, math.min(place.from, #body + 1))
  if place.text == "" then return { from = near, past = near, text = "", box = place.box } end
  local at = nearest(body, place.text, near)
  if at ~= nil then
    return { from = at, past = at + #place.text, text = place.text, box = place.box }
  end
  local fragment = Fragment.make(place.text, 1, #place.text, true)
  local found = if fragment ~= "" then Fragment.find(body, fragment, near, true) else nil end
  if found ~= nil then
    return { from = found.from, past = found.to + 1, text = body:sub(found.from, found.to), box = place.box }
  end
  return { from = near, past = near, text = place.text, box = place.box }
end

--- Returns the place of `words` in `body` that is nearest to the byte `near` and touches the bytes from `from` to before `past`, or nil.
local function returned(words: string, body: string, near: integer, from: integer, past: integer): integer?
  local first = math.max(1, from - #words + 1)
  local at = nearest(body:sub(first, past + #words - 2), words, near - first + 1)
  return if at ~= nil then first + at - 1 else nil end
end

--- Returns `its`, but for a mark at `place`: a change that can be at several places, such as `c` typed before `cups`, is before the words, if possible.
local function beside(place: Drawing.Place, its: Updates.Change, body: string): Updates.Change
  if (its.was == "") == (its.now == "") or its.at >= place.past then return its end
  local text, back = its.now .. its.was, its.at + #its.was - place.from
  if back <= 0 or its.at - back < 1 then return its end
  local both = body:sub(its.at - back, its.at - 1) .. text
  if both:sub(1, back) ~= both:sub(#text + 1) then return its end
  text = both:sub(1, #text)
  return { at = its.at - back, was = if its.was == "" then "" else text end, now = if its.now == "" then "" else text end }
end

--- Returns `place` after the change `change`, which made the text `body`, and whether the host has to know: it only moves the words behind a change.
local function moved(place: Drawing.Place, change: Updates.Change, body: string): (Drawing.Place, boolean)
  local its = beside(place, change, body)
  local past, more = its.at + #its.was, #its.now - #its.was
  local whole = place.whole or place.text
  --- Returns the place with the words from `from` to before `to`. If none are left, the mark waits for all of them.
  local function at(from: integer, to: integer): Drawing.Place
    local text = body:sub(from, to - 1)
    if text == "" or (text:find("[%w\128-\255]") == nil and whole:find("[%w\128-\255]") ~= nil) then
      return { from = from, past = from, text = whole, inside = math.max(0, place.from - its.at), box = place.box }
    end
    -- Words that someone added are a part of the whole from now on.
    local less = text ~= whole and (#its.now < #its.was or whole:find(text, 1, true) ~= nil)
    return { from = from, past = to, text = text, whole = if less then whole else nil end, box = place.box }
  end
  if place.text ~= "" and (gone(place) or place.whole ~= nil) and its.at - #whole <= place.past and place.from <= past + #whole then
    -- The words can come back, by `Undo` or letter by letter.
    local back = returned(whole, body, place.from + (place.inside or 0), its.at, its.at + #its.now)
    if back ~= nil then
      return { from = back, past = back + #whole, text = whole, box = place.box }, true
    end
  end
  if past <= place.from then
    if more == 0 then return place, its ~= change end
    return { from = place.from + more, past = place.past + more, text = place.text, whole = place.whole, inside = place.inside, box = place.box }, its ~= change
  end
  if its.at == place.past and its.was == "" and place.whole ~= nil then
    -- The person types other words in the place of those.
    local typed = its.now:match("^[%w\128-\255]+")
    if typed ~= nil then
      local to = place.past + #typed
      return { from = place.from, past = to, text = body:sub(place.from, to - 1), whole = whole, box = place.box }, true
    end
  end
  if its.at >= place.past then return place, false end
  if its.at >= place.from and past <= place.past then
    return at(place.from, place.past + more), true
  end
  -- The change is larger than the words, so it can have the same words again.
  local again = settled({ from = place.from - its.at + 1, past = 0, text = place.text }, its.now)
  if again.past > again.from then
    return at(its.at + again.from - 1, its.at + again.past - 1), true
  end
  local from, to = if place.from < its.at then place.from else its.at + #its.now end, if place.past > past then place.past + more else its.at end
  while from < to and body:find("^%s", from) ~= nil do from = from + 1 end
  while from < to and body:find("^%s", to - 1) ~= nil do to = to - 1 end
  return if to > from then at(from, to) else at(its.at, its.at) end, true
end

local function with(mark: Drawing.Mark, on: Drawing.Place, to?: Drawing.Place): Drawing.Mark
  return { id = mark.id, kind = mark.kind, on = on, to = to, points = mark.points, path = mark.path, text = mark.text, says = mark.says, closed = mark.closed }
end

--- Returns `marks` after the change `its` of their text, which is `now` since, and whether the host has to get them again.
--- `known` has the places that were moved already, because many steps of `Undo` have the same ones.
function Drawing.moved(marks: {Drawing.Mark}, its: Updates.Change, now: string, known?: mut {Drawing.Place: Drawing.Place}): Drawing.Moved
  local touched = false
  local function follows(place: Drawing.Place): Drawing.Place
    local before = if known ~= nil then known[place] else nil end
    if before ~= nil then return before end
    local after, changed = moved(place, its, now)
    -- Without its words, a mark is at a letter beside them, and that can be another one now.
    touched = touched or changed or gone(after)
    if known ~= nil then known[place] = after end
    return after
  end
  local out: mut {Drawing.Mark} = {}
  for i, one in ipairs(marks) do
    out[i] = with(one, follows(one.on), if one.to ~= nil then follows(one.to!) else nil end)
  end
  return { marks = out, touched = touched }
end

--- Returns an id that no mark of `marks` has: `letter` and a number.
local function new_id(marks: {Drawing.Mark}, letter: string): string
  local most = 0
  for _, one in ipairs(marks) do
    most = math.max(most, math.tointeger(tonumber(one.id:match("^" .. letter .. "(%d+)$") or "")) or 0)
  end
  return letter .. tostring(most + 1)
end

--- Returns `marks` with `mark`, in the place of the one with the same id.
function Drawing.put(marks: {Drawing.Mark}, mark: Drawing.Mark): {Drawing.Mark}
  local out: mut {Drawing.Mark} = {}
  local known = false
  for i, one in ipairs(marks) do
    known = known or one.id == mark.id
    out[i] = if one.id == mark.id then mark else one end
  end
  if not known then out[#out + 1] = mark end
  return out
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
  return settled({ from = start, past = start, text = text, box = box }, body)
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

--- Returns the mark for what the person drew. If it has the `id` of one of `marks`, it is that mark after a change.
function Drawing.taken(marks: {Drawing.Mark}, its: Host.Stroke, body: string): (Drawing.Mark) | (nil, Failure)
  if its.kind == "comment" then
    return nil, Failure.new("stroke: a comment is not drawn. Write `comment` to `ctl`")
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
  local id = its.id or new_id(marks, "m")
  if near == nil then
    return { id = id, kind = its.kind, on = was!.on, to = was!.to, points = at, path = path, text = text }
  end
  --- Returns the place of the rectangle, or that of the end which the person did not move. The host sent the present rectangle of its words.
  local function place(stays?: Drawing.Place, box?: {number}, x1: number, y1: number, x2: number, y2: number): Drawing.Place
    -- The numbers of an arrow without a rectangle count from the start of the text, and that stays so.
    if stays ~= nil and stays.box == nil and was!.points ~= nil then return stays end
    if stays ~= nil and box ~= nil then
      return { from = stays.from, past = stays.past, text = stays.text, whole = stays.whole, inside = stays.inside, box = box }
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
  return { id = id, kind = its.kind, on = on, to = to, points = at, path = path, text = text }
end

--- Returns `marks` without those that `ids` names.
function Drawing.without(marks: {Drawing.Mark}, ids: string): {Drawing.Mark}
  local out: mut {Drawing.Mark} = {}
  for _, one in ipairs(marks) do
    if (" " .. ids .. " "):find(" " .. one.id .. " ", 1, true) == nil then out[#out + 1] = one end
  end
  return out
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
function Drawing.talks(marks: {Drawing.Mark}, body: string, html: function(said: Drawing.Said): string, folded: {string: boolean}, drafts: {string: string}): {Host.Remark}
  local spot = spots(body)
  local out: mut {Host.Remark} = {}
  for _, one in ipairs(marks) do
    local draft = drafts[one.id]
    if one.kind ~= "comment" or (one.closed == true and draft == nil) then continue end
    local says: mut {Host.Said} = {}
    for i, its in ipairs(one.says or {}) do
      says[i] = { text = its.text, html = html(its) }
    end
    out[#out + 1] = { id = one.id, on = spot(one.on, false), says = Json.array(says), pale = if gone(one.on) then true else nil end, folded = if folded[one.id] == true and one.closed ~= true then true else nil end, closed = one.closed, draft = draft }
  end
  return Json.array(out)
end

--- Returns a new comment about the words of `body` from the byte `from` to before `past`.
function Drawing.comment(marks: {Drawing.Mark}, body: string, from: integer, past: integer, said: Drawing.Said): Drawing.Mark
  while from < past and body:find("^%s", from) ~= nil do from = from + 1 end
  while from < past and body:find("^%s", past - 1) ~= nil do past = past - 1 end
  return { id = new_id(marks, "c"), kind = "comment", on = { from = from, past = past, text = body:sub(from, past - 1) }, says = { said } }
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
  return (if mark.kind == "box" then "Box around " elseif mark.kind == "text" then "Text at " elseif mark.kind == "comment" then (if mark.closed == true then "Closed comment on " else "Comment on " end) else "Drawing on " end) .. on
end

--- Returns the line and the character of the byte `at`, such as `3:5`.
local function position(body: string, at: integer): string
  local line = body:sub(1, at - 1):match("[^\n]*$") or ""
  return tostring(Lines.at(body, at)) .. ":" .. tostring((utf8.len(line) or #line) + 1)
end
--- Returns the byte at such a position.
local function byte_of(body: string, at: string): integer
  local line, char = at:match("^(%d+):(%d+)$")
  if line == nil or char == nil then return 1 end
  local from = Lines.start(body, math.tointeger(tonumber(line)) or 1)
  local text = body:match("^[^\n]*", from) or ""
  return from + math.min((utf8.offset(text, math.tointeger(tonumber(char)) or 1) or (#text + 1)) - 1, #text)
end

--- Returns `text` without the control characters that XML does not have.
local function clean(text: string): string
  return (text:gsub("[%z\1-\8\11\12\14-\31]", " "))
end

--- Returns the file for `marks`, which are on the text `body` with the name `name`.
function Drawing.write(marks: {Drawing.Mark}, body: string, name: string): (string) | (nil, Failure)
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
  local function near(place: Drawing.Place): string
    return if place.past > place.from then Fragment.make(body, place.from, place.past - 1, true) else "" end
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
  local function placed(its: mut {string: string}, attribute: string, place: Drawing.Place)
    its[attribute], its[attribute .. "-at"], its[attribute .. "-near"] = if gone(place) then "" else clean(place.text) end, position(body, place.from), near(place)
    local whole = if gone(place) then place.text else place.whole end
    if whole ~= nil then its[attribute .. "-was"] = clean(whole) end
  end
  for _, one in ipairs(marks) do
    if one.kind == "comment" then continue end
    local its: mut {string: string} = { id = one.id }
    placed(its, "data-on", one.on)
    local function boxed(attribute: string, box?: {number})
      if box == nil then return end
      local all: mut {string} = {}
      for i, value in ipairs(box) do
        all[i] = number(value)
      end
      its[attribute] = table.concat(all, " ")
    end
    boxed("data-on-box", one.on.box)
    if one.to ~= nil then
      placed(its, "data-to", one.to!)
      boxed("data-to-box", one.to!.box)
    end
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
  -- Where a viewer shows the picture alone, the texts of the comments stand below the marks.
  local below = if left <= right then bottom + 32 else 20 end
  for _, one in ipairs(marks) do
    if one.kind ~= "comment" then continue end
    local its: mut {string: string} = { id = one.id, ["data-state"] = if one.closed == true then "closed" else "open" end, fill = COLOR, stroke = "none" }
    placed(its, "data-on", one.on)
    out[#out + 1] = { kind = "start", name = "g", attributes = its }
    titled(clean(Drawing.title(one)))
    for _, said in ipairs(one.says or {}) do
      local text = clean(said.text)
      line()
      local about: mut {string: string} = { x = "0", y = number(below), ["data-at"] = clean(said.at) }
      if said.by ~= nil then about["data-by"] = clean(said.by!) end
      out[#out + 1] = { kind = "start", name = "text", attributes = about }
      out[#out + 1] = { kind = "text", text = text }
      out[#out + 1] = { kind = "end", name = "text" }
      reaches(0, below)
      reaches(math.min(8 * #text, 640), below)
      below = below + 20
    end
    line()
    out[#out + 1] = { kind = "end", name = "g" }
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

--- Reads the marks for the text `body` from the text of such a file.
function Drawing.read(text: string, body: string): ({Drawing.Mark}) | (nil, Failure)
  local root, why = Xml.tree(text, { local_names = true })
  if root == nil then return nil, why end
  if root.name ~= "svg" then return nil, Failure.new("the marks are not an <svg>") end
  local marks: {Drawing.Mark} = {}
  local later: mut {Xml.Element} = {}
  local function take(one: Xml.Element): (true) | (nil, Failure)
    local kind, its = ELEMENTS[one.name], one.attributes
    if kind == nil then
      return nil, Failure.new("<" .. one.name .. "> is not a mark. Write rect, line, text, path or g")
    end
    local function numbers(value?: string): {number}?
      if value == nil then return nil end
      local out: mut {number} = {}
      for word in value:gmatch("[^%s,]+") do
        out[#out + 1] = tonumber(word) or (0 / 0)
      end
      return out
    end
    local function place(words: string): Drawing.Place
      local from, rect, near = byte_of(body, its[words .. "-at"] or ""), numbers(its[words .. "-box"]), its[words .. "-near"] or ""
      local found = if near ~= "" then Fragment.find(body, near, from, true) else nil end
      if found ~= nil then from = found.from end
      local left, whole, box = its[words] or "", its[words .. "-was"] or "", if rect ~= nil and #rect == 4 then rect else nil end
      if left == "" and whole ~= "" then
        -- These words were deleted. Equal words at another place are not the ones that the mark is on.
        local back = returned(whole, body, from, from, from + 1)
        return { from = back or from, past = if back ~= nil then back + #whole else from end, text = whole, box = box }
      end
      local on = settled({ from = from, past = from, text = left, box = box }, body)
      return { from = on.from, past = on.past, text = on.text, whole = if whole ~= "" then whole else nil end, box = box }
    end
    local points: {number}? = nil
    if kind == "arrow" and its["x1"] ~= nil then
      points = numbers(table.concat({ its["x1"]!, its["y1"] or "", its["x2"] or "", its["y2"] or "" }, " "))
    elseif (kind == "box" or kind == "text") and its["x"] ~= nil then
      points = numbers(its["x"]! .. " " .. (its["y"] or "") .. " " .. (its["width"] or "") .. " " .. (its["height"] or ""))
      if kind == "box" and points ~= nil and #points == 4 then
        points = { points[1]!, points[2]!, points[1]! + points[3]!, points[2]! + points[4]! }
      end
    end
    local says: mut {Drawing.Said} = {}
    if kind == "comment" then
      for _, part in ipairs(Xml.children(one)) do
        if part.name ~= "text" then continue end
        local by, its_text = String.trim(part.attributes["data-by"] or ""), String.trim(Xml.text(part))
        if its_text ~= "" then
          says[#says + 1] = { at = part.attributes["data-at"] or "", by = if by ~= "" then by else nil end, text = its_text }
        end
      end
    end
    local words = ""
    for _, part in ipairs(one.content) do
      if part is string then
        words = words .. part
      elseif part.name == "tspan" then
        words = words .. Xml.text(part)
      end
    end
    local said: string? = if kind == "text" then String.trim(words) else nil end
    local fault = if kind == "comment" and #says == 0 then "it has no <text>" else wrong(kind, points, its["d"], said) end
    local id = its["id"] or ""
    if fault ~= nil then
      return nil, Failure.new("<" .. one.name .. (if id ~= "" then ' id="' .. id .. '"' else "" end) .. ">: " .. fault)
    end
    if id:find("^[%w_-]+$") == nil then
      id = new_id(marks, if kind == "comment" then "c" else "m" end)
    end
    marks = Drawing.put(marks, { id = id, kind = kind, on = place("data-on"), to = if its["data-to"] ~= nil then place("data-to") else nil end, points = points, path = if kind == "pen" then its["d"] else nil end, text = said,
      says = if kind == "comment" then says else nil end, closed = if kind == "comment" and its["data-state"] == "closed" then true else nil end })
    return true
  end
  for _, one in ipairs(Xml.children(root)) do
    if one.name == "title" or one.name == "desc" or one.name == "defs" or one.name == "style" then
      continue
    elseif (one.attributes["id"] or "") == "" then
      -- A new mark must not take the id of one that comes later in the file.
      later[#later + 1] = one
    else
      local ok, fault = take(one)
      if ok == nil then return nil, fault end
    end
  end
  for _, one in ipairs(later) do
    local ok, fault = take(one)
    if ok == nil then return nil, fault end
  end
  return marks
end

return Drawing
