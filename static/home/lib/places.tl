--- The places in the source of the words that a rendered text shows ([`Host.Places`]).
---
--- While lib/shown.tl makes the HTML, a sign stands before each run of words from the source: `<@FROM,TAKEN,LONG>`, the first byte of the run in the
--- source, its bytes there, and the bytes of the words. No text can contain such a sign, because each `<` of a text is escaped. A reader takes
--- the signs out and returns the places as numbers.

local Json = require("cosmic.json")
local Lines = require("lib.lines")

--- A sign, and the byte of the text before which it stands. An image has no `long`.
local record Mark
  mut at: integer
  from: integer
  taken: integer
  long: integer
end

--- Returns the sign for words of `long` bytes, which are the `taken` bytes of the source from the byte `from`.
local function sign(from: integer, taken: integer, long: integer): string
  return "<@" .. tostring(from) .. "," .. tostring(taken) .. "," .. tostring(long) .. ">"
end

--- Returns the numbers of a sign, or nil if `tag` is another tag.
local function read(tag: string): Mark?
  local from, taken, long = tag:match("^<@(%d+),(%d+),(%d+)>$")
  if from == nil then return nil end
  return { at = 0, from = math.tointeger(tonumber(from)) or 1, taken = math.tointeger(tonumber(taken)) or 0, long = math.tointeger(tonumber(long)) or 0 }
end

--- Returns the length of `text`, which is escaped, as the host shows it.
local function units(text: string): integer
  if text:find("[&\128-\255]") == nil then return #text end
  local plain = text:gsub("&[#%w]+;", " ")
  return Lines.units(plain, #plain)
end

local EMPTY <const>: {string: boolean} = { br = true, hr = true, img = true, input = true }

--- Finds the places while it reads HTML ([`Places.reader`]).
local class Reader
  source: string
  ascii: boolean
  all: mut {{integer}}
  --- The numbers of the element, the place in its text, and the end of its last run in both texts.
  mut its: mut {integer}
  mut depth: integer
  mut shown: integer
  mut shown_end: integer
  mut source_end: integer
  --- The source up to the byte `bytes` has `counted` units. The runs rise, so that each byte is counted once.
  mut bytes: integer
  mut counted: integer

  --- Takes a text between two tags.
  function text(self, text: string) self.shown = self.shown + units(text) end

  --- Takes the tag `tag` with the name `name`, which is an end if `ends` is "/".
  function tag(self, tag: string, ends: string, name: string)
    if ends == "/" then
      self.depth = self.depth - 1
      return
    end
    if self.depth == 0 then
      self.its = {}
      self.all[#self.all + 1] = self.its
      self.shown_end, self.source_end, self.shown = 0, 0, 0
    end
    if EMPTY[name] ~= true and tag:byte(-2) ~= 47 then self.depth = self.depth + 1 end
  end

  --- Takes the numbers of a sign.
  function sign(self, from: integer, taken: integer, long: integer)
    local before = from - 1
    -- A place that does not rise, such as that of a second copy of the same words, is left out.
    if before < self.bytes or self.depth == 0 then return end
    local all = math.min(taken, #self.source - before)
    local there, size = before, all
    if not self.ascii then
      there = self.counted + Lines.units(self.source:sub(self.bytes + 1, before), before - self.bytes)
      size = Lines.units(self.source:sub(before + 1, before + all), all)
    end
    if size <= 0 then return end
    self.bytes, self.counted = before + all, there + size
    local its = self.its
    -- Other words can stand for these bytes, such as spaces for a tab.
    local shows = if long == taken then size else math.min(size, long) end
    local n = #its
    if shows > 0 and n > 0 and its[n]! > 0 and self.shown == self.shown_end and there == self.source_end then
      its[n] = its[n]! + shows
    else
      its[#its + 1] = self.shown - self.shown_end
      its[#its + 1] = there - self.source_end
      its[#its + 1] = if long == 0 then -size else shows end
    end
    self.shown_end, self.source_end = self.shown + shows, there + (if long == 0 then size else shows end)
  end

  --- Takes `html`, and returns it without its signs.
  function html(self, html: string): string
    local out: mut {string} = {}
    local from = 1
    while true do
      local open, close = html:find("%b<>", from)
      if open == nil or close == nil then break end
      if open > from then
        local text = html:sub(from, open - 1)
        out[#out + 1] = text
        self:text(text)
      end
      local tag = html:sub(open, close)
      local mark = read(tag)
      if mark ~= nil then
        self:sign(mark.from, mark.taken, mark.long)
      else
        local ends, name = tag:match("^<(/?)(%w+)")
        self:tag(tag, ends or "", name or "")
        out[#out + 1] = tag
      end
      from = close + 1
    end
    out[#out + 1] = html:sub(from)
    return table.concat(out)
  end

  --- Returns the places of all elements that the reader got.
  function places(self): {{integer}}
    local out: mut {{integer}} = {}
    for i, its in ipairs(self.all) do
      out[i] = Json.array(its)
    end
    return Json.array(out)
  end
end

local record Places
  type Mark = Mark
  type Reader = Reader
  sign: function(from: integer, taken: integer, long: integer): string
  read: function(tag: string): Mark?
end
Places.sign, Places.read = sign, read

--- Returns `html` without its signs.
function Places.bare(html: string): string return (html:gsub("<@[%d,]+>", "")) end

--- Puts `marks` in `html`. Each `at` counts only the text of `html`, and not its tags.
function Places.put(html: string, marks: {Mark}): string
  local out: mut {string} = {}
  local n, seen, from = 1, 0, 1
  while marks[n] ~= nil do
    local open, close = html:find("%b<>", from)
    local stop = open or (#html + 1)
    while marks[n] ~= nil and marks[n]!.at - 1 - seen <= stop - from do
      local its = marks[n]!
      local cut = from + its.at - 1 - seen
      -- A sign at the end of a part of the text belongs to the next one.
      if cut == stop and open ~= nil then break end
      out[#out + 1] = html:sub(from, cut - 1) .. sign(its.from, its.taken, its.long)
      seen, from, n = its.at - 1, cut, n + 1
    end
    if open == nil or close == nil then break end
    out[#out + 1] = html:sub(from, close)
    seen, from = seen + open - from, close + 1
  end
  return table.concat(out) .. html:sub(from)
end

--- Starts to read HTML for the text `source`. The reader gets the tags, the texts and the signs in their order.
function Places.reader(source: string): Reader
  return { source = source, ascii = source:find("[\128-\255]") == nil, all = {}, its = {}, depth = 0, shown = 0, shown_end = 0, source_end = 0, bytes = 0, counted = 0 }
end

return Places
