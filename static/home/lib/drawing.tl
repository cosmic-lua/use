--- The marks that a person or a program draws on a window. Each mark belongs to words of the text, so it follows them if the text changes or wraps.
--- The marks of `plan.md` are the file `plan.md.marks.svg`:
---
---     <svg xmlns="http://www.w3.org/2000/svg">
---       <rect id="m1" data-on="two cups" x="16" y="40" width="70" height="24"><title>Box around “two cups”</title></rect>
---       <line id="m2" data-on="beans" data-to="shopping" x1="60" y1="90" x2="200" y2="140"/>
---       <text id="m3" data-on="beans" x="80" y="90">which ones?</text>
---       <path id="m4" data-on="oven" d="M10 200L14 204"/>
---     </svg>
---
--- `data-on` has the words of the source text that the mark is on, and `data-to` those at the end of an arrow. A program has to write only these: without
--- numbers, the page places the mark at the words. `data-on-at` (`3:5`, the line and the character) says which of several equal words is meant,
--- and `data-on-near` finds them if the lines have moved (lib/fragment.tl).
--- If words of these were deleted, `data-on-was` has all of them, and `data-on` those that are left.
--- `data-on-box` is the rectangle of the words, `x y width height`, when the mark was drawn.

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
  end
  --- Marks after a change of their text, and whether more than their positions changed.
  record Moved
    marks: {Mark}
    touched: boolean
  end
end

--- The color of the lines in the file. The page uses that of the theme.
local COLOR <const> = "#fe8c2c"
local MARK <const> = Shape.record_of("lib.host.Mark"):strict()
--- The elements of the file, and their attributes for `points`.
local ELEMENTS <const>: {string: Host.Shape} = { rect = "box", line = "arrow", text = "text", path = "pen" }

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

--- Returns `place` after the change `its`, which made the text `body`, and whether more than its position changed.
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
    if more == 0 then return place, false end
    return { from = place.from + more, past = place.past + more, text = place.text, whole = place.whole, inside = place.inside, box = place.box }, false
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
  return { id = mark.id, kind = mark.kind, on = on, to = to, points = mark.points, path = mark.path, text = mark.text }
end

--- Returns `marks` after the change `its` of their text, which is `now` since, and whether more than their positions changed.
--- `known` has the places that were moved already, because many steps of `Undo` have the same ones.
function Drawing.moved(marks: {Drawing.Mark}, its: Updates.Change, now: string, known?: mut {Drawing.Place: Drawing.Place}): Drawing.Moved
  local touched = false
  local function follows(place: Drawing.Place): Drawing.Place
    local before = if known ~= nil then known[place] else nil end
    if before ~= nil then return before end
    local after, changed = moved(place, its, now)
    touched = touched or changed
    if known ~= nil then known[place] = after end
    return after
  end
  local out: mut {Drawing.Mark} = {}
  for i, one in ipairs(marks) do
    out[i] = with(one, follows(one.on), if one.to ~= nil then follows(one.to!) else nil end)
  end
  return { marks = out, touched = touched }
end

--- Returns an id that no mark of `marks` has.
local function new_id(marks: {Drawing.Mark}): string
  local most = 0
  for _, one in ipairs(marks) do
    most = math.max(most, math.tointeger(tonumber(one.id:match("^m(%d+)$") or "")) or 0)
  end
  return "m" .. tostring(most + 1)
end

--- Returns `marks` with `mark`, in the place of the one with the same id.
local function put(marks: {Drawing.Mark}, mark: Drawing.Mark): {Drawing.Mark}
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

--- Returns `marks` with the mark that the page sent as JSON ([`Host.Mark`]). Without an `id`, it is a new one.
function Drawing.taken(marks: {Drawing.Mark}, data: string, body: string): ({Drawing.Mark}) | (nil, Failure)
  local its, why = MARK:decode_into(data)
  if its == nil then return nil, why end
  local fault = wrong(its.kind, its.points, its.path, its.text)
  if fault ~= nil then return nil, Failure.new("stroke: " .. fault) end
  local function place(spot: Host.Spot): Drawing.Place
    local from = Lines.byte(body, spot.from) + 1
    local past = math.max(from, Lines.byte(body, spot.to) + 1)
    -- The words are deleted, or the text has changed since the page sent this.
    if spot.from == spot.to then
      return { from = from, past = from, text = spot.text, box = spot.box }
    end
    if body:sub(from, past - 1) ~= spot.text then
      return settled({ from = from, past = from, text = spot.text, box = spot.box }, body)
    end
    return { from = from, past = past, text = spot.text, box = spot.box }
  end
  local id = its.id or ""
  return put(marks, { id = if id == "" then new_id(marks) else id end, kind = its.kind, on = place(its.on), to = if its.to ~= nil then place(its.to!) else nil end, points = its.points, path = its.path, text = its.text })
end

--- Returns `marks` without those that `ids` names.
function Drawing.without(marks: {Drawing.Mark}, ids: string): {Drawing.Mark}
  local out: mut {Drawing.Mark} = {}
  for _, one in ipairs(marks) do
    if (" " .. ids .. " "):find(" " .. one.id .. " ", 1, true) == nil then out[#out + 1] = one end
  end
  return out
end

--- Returns `marks` for the page, which counts in UTF-16 units.
function Drawing.sent(marks: {Drawing.Mark}, body: string): {Host.Mark}
  local function spot(place: Drawing.Place): Host.Spot
    return { from = Lines.units(body, place.from - 1), to = Lines.units(body, place.past - 1), text = place.text, box = place.box }
  end
  local out: mut {Host.Mark} = {}
  for i, one in ipairs(marks) do
    out[i] = { id = one.id, kind = one.kind, on = spot(one.on), to = if one.to ~= nil then spot(one.to!) else nil end, points = one.points, path = one.path, text = one.text }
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

local function number(value: number): string
  return (("%.1f"):format(value):gsub("%.0$", ""))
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
  for _, one in ipairs(marks) do
    local its: mut {string: string} = { id = one.id }
    local function placed(attribute: string, place: Drawing.Place)
      its[attribute], its[attribute .. "-at"], its[attribute .. "-near"] = if gone(place) then "" else clean(place.text) end, position(body, place.from), near(place)
      local whole = if gone(place) then place.text else place.whole end
      if whole ~= nil then its[attribute .. "-was"] = clean(whole) end
    end
    placed("data-on", one.on)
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
      placed("data-to", one.to!)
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
      return nil, Failure.new("<" .. one.name .. "> is not a mark. Write rect, line, text or path")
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
    local words = ""
    for _, part in ipairs(one.content) do
      if part is string then
        words = words .. part
      elseif part.name == "tspan" then
        words = words .. Xml.text(part)
      end
    end
    local said: string? = if kind == "text" then String.trim(words) else nil end
    local fault = wrong(kind, points, its["d"], said)
    local id = its["id"] or ""
    if fault ~= nil then
      return nil, Failure.new("<" .. one.name .. (if id ~= "" then ' id="' .. id .. '"' else "" end) .. ">: " .. fault)
    end
    if id:find("^[%w_-]+$") == nil then id = new_id(marks) end
    marks = put(marks, { id = id, kind = kind, on = place("data-on"), to = if its["data-to"] ~= nil then place("data-to") else nil end, points = points, path = if kind == "pen" then its["d"] else nil end, text = said })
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
