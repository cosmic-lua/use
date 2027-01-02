--- The comments on the texts of the windows, as commands.

local Acts = require("lib.acts")
local Drawing = require("lib.drawing")
local Edits = require("apps.windows.edits")
local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Layout = require("apps.windows.layout")
local Lines = require("lib.lines")
local Model = require("apps.windows.model")
local Quote = require("lib.quote")
local Sheet = require("lib.sheet")
local Start = require("apps.windows.start")
local String = require("cosmic.string")

local type Part = Model.Part
local going <const> = Model.going
local parts <const> = Model.parts

local record Commented end

--- Shows the comment `id` in a window of its own below its text, or a new one on the bytes from `from` to before `past`.
function Commented.talk(window: Part, from: integer, past: integer, id?: string)
  for _, one in pairs(parts) do
    if id ~= nil and one.talks == id then
      Layout.appear(one)
      Model.tell({ kind = "focus", id = one.id })
      return
    end
  end
  local name = Model.name_of(window)
  local called = (if name == "" then window.id else name end) .. ":" .. tostring(Lines.at(window.body, from)) .. "+Comment"
  local taken: mut {string: boolean} = {}
  for _, one in pairs(parts) do
    taken[Model.name_of(one)] = true
  end
  local free, count = called, 1
  while taken[free] == true do
    count = count + 1
    free = called .. tostring(count)
  end
  local its = Layout.new_window(Layout.column_of(window), free .. " | ", window)
  its.talks = id
  local line = "Comments show " .. (id or "")
  if id == nil then
    local sheet = going.sheet(window)
    line = "Comments on '" .. assert(Json.encode_any({ path = sheet.path, on = Drawing.point(sheet.of, from, past) })):gsub("'", "'\\''") .. "'"
  end
  Start.shell(its, line, "person")
  -- The person can type at once. The program gets what came before it has started.
  local _ = Model.console_field(its)
  its.input = true
  Model.stated(its)
  Model.tell({ kind = "focus", id = its.id })
end

--- Shows the comment `id` of the window, or what was its place.
local function show(window: Part, id: string): (true) | (nil, Failure)
  for _, one in ipairs(going.sheet(window).marks) do
    if one.id ~= id or one.kind ~= "comment" then continue end
    Layout.appear(window)
    Model.caught_up(window)
    going.sheet(window):fold(id, false, false)
    Model.outline_open(window, one.on.from - 1)
    Model.tell({ kind = "show", id = window.id, from = Lines.units(window.body, one.on.from - 1), to = Lines.units(window.body, one.on.past - 1) })
    Commented.talk(window, one.on.from, one.on.past, id)
    return true
  end
  return nil, Failure.new("there is no comment " .. id)
end

--- Returns the window of the text that the comment `id` is on. It opens if there is none.
local function window_of(id: string, who: Acts.Who): (Part) | (nil, Failure)
  if Sheet.ALL.all[id] == nil then
    local ok, why = Sheet.ALL:look(id)
    if ok == nil then return nil, why end
  end
  local path = Sheet.ALL.all[id]!.path
  local function shown(): Part?
    for _, one in ipairs(Layout.ordered()) do
      if one.windows == nil and (path == Sheet.own(one.id) or path == going.sheet(one).path) then
        return one
      end
    end
    return nil
  end
  local window = shown()
  if window == nil then
    local opened, unopened = Start.open(Layout.active_column(), path, who)
    if opened == nil then return nil, unopened end
    window = shown()
  end
  if window == nil then return nil, Failure.new(path .. ": no window shows it") end
  return window
end

--- Shows the comment `id` in the window of its text.
going.comments = function(id: string, who: Acts.Who): (true) | (nil, Failure)
  local window, why = window_of(id, who)
  if window == nil then return nil, why end
  return show(window, id)
end

--- The bytes of a word that count: a text in Japanese has no spaces.
local WORD <const> = 24

--- Returns the last word of `text`, or "".
local function last_word(text: string): string
  return (text:match("([%w\128-\255]+)[^%w\128-\255]*$") or ""):sub(-WORD)
end

--- Returns the first word of `text`, or "".
local function first_word(text: string): string
  return (text:match("^[^%w\128-\255]*([%w\128-\255]+)") or ""):sub(1, WORD)
end

--- Makes the edit that the comment `id` suggests in the text that it is on, in one step for `Undo`.
going.applies = function(id: string, who: Acts.Who): (true) | (nil, Failure)
  local window, why = window_of(id, who)
  if window == nil then return nil, why end
  local mark = Sheet.ALL.all[id]!
  if mark.edit == nil then return nil, Failure.new("this comment suggests no edit") end
  local body, quote = window.body, mark.on.quote
  local found = Quote.find(body, mark.on)
  if found == nil or body:sub(found.from, found.past - 1) ~= quote then
    return nil, Failure.new("the words have changed, so the edit does not fit any more")
  end
  -- The same words can also be at another place. There, the words on both sides are others.
  local left, right = last_word(mark.on.before), first_word(mark.on.after)
  local beside = (last_word(body:sub(math.max(1, found.from - 200), found.from - 1)) == left and left ~= "") or
    (first_word(body:sub(found.past, found.past + 200)) == right and right ~= "")
  if not beside and (left ~= "" or right ~= "") then
    return nil, Failure.new("the text around the words has changed, so the edit does not fit any more")
  end
  return going.writes(window.id .. "/body", body:sub(1, found.from - 1) .. mark.edit! .. body:sub(found.past))
end

--- `comment WHAT` makes a comment, or changes the one with the `id`. This is for the host: a program writes to /mnt/marks. WHAT is JSON:
--- - `words`: what the person says. A comment that is there gets it as an answer
--- - `text`, `start`, `end`: for a new comment, the words that it is on, and their position. Without the position, it is on the first such words
--- - `closed`: true closes the comment, and false opens it again
--- - `folded`: true leaves only the sign of the comment on the window, and with `all`, also of the others there
--- - `draft`: the words that the person has typed in the field of the comment until now
going.comment = function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local id, words, draft = Json.string_of(what["id"]), String.trim(Json.string_of(what["words"]) or ""), Json.string_of(what["draft"])
  local closed = if what["closed"] == nil then nil else what["closed"] == true end
  local sheet, body = going.sheet(window), window.body
  if id ~= nil then
    if what["folded"] ~= nil then
      sheet:fold(id, what["folded"] == true, what["all"] == true)
      return true
    end
    if draft ~= nil then
      sheet:keep(id, draft)
      return true
    end
    -- The words that the person sends are not a draft any more.
    if who == "person" then sheet.drafts[id] = nil end
    local ok, undone = sheet:remark(id, words, closed)
    if ok == nil and who == "person" and words ~= "" then
      sheet:keep(id, words)
      going.drawn(window)
      Model.tell({ kind = "answer", id = window.id, how = id, text = words })
    end
    if ok == nil then return nil, undone end
    return true
  end
  local chosen = Json.string_of(what["text"]) or ""
  if words == "" then return nil, Failure.new("comment: write some words") end
  if String.trim(chosen) == "" then
    return nil, Failure.new("comment: select the words that it is on")
  end
  local start, last = Json.integer_of(what["start"]), Json.integer_of(what["end"])
  if start ~= nil and last ~= nil then
    return sheet:comment(Lines.byte(body, start) + 1, Lines.byte(body, last) + 1, words)
  end
  local first, to = body:find(chosen, 1, true)
  if first == nil or to == nil then
    return nil, Failure.new((if sheet.name ~= "" then sheet.name else "the window" end) .. " does not contain the text " .. chosen)
  end
  return sheet:comment(first, to + 1, words)
end

going.commented = function(window: Part, who: Acts.Who): (true) | (nil, Failure)
  local dot = Edits.dot_of(window, who)
  local next_one, first: Drawing.Mark?, Drawing.Mark? = nil, nil
  for _, one in ipairs(going.sheet(window).marks) do
    if one.kind ~= "comment" or one.closed == true then continue end
    if first == nil or one.on.from < first.on.from then first = one end
    if one.on.past >= dot.from and (next_one == nil or one.on.from < next_one.on.from) then
      next_one = one
    end
  end
  local its = next_one or first
  if its == nil then return nil, Failure.new("Comment: select some words first") end
  return show(window, its.id)
end

return Commented
