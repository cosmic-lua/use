--- The sections of a Markdown text that a person collapsed at their headings, for one window.

local Host = require("lib.host")
local Lines = require("lib.lines")
local Markdown = require("cosmic.markdown")
local Updates = require("lib.updates")

--- A heading and its section, in bytes of the text: the heading is from `at` to before `from`, and its section goes on to before `past`.
local record Section
  at: integer
  from: integer
  mut past: integer
  level: integer
end

--- Returns `change`, which replaced `was` with `now` at the byte `at` of `text`, with its start moved to the start of a line, if that is the same change:
--- a line that came before a heading does not split its `##`.
local function lined(text: string, change: Updates.Change): Updates.Change
  local piece = change.was .. change.now
  if (change.was ~= "" and change.now ~= "") or piece:find("\n", 1, true) == nil then
    return change
  end
  local back = 0
  while change.at - back > 1 and text:byte(change.at - back - 1) ~= 10 do
    if text:byte(change.at - back - 1) ~= piece:byte(#piece - back % #piece) then return change end
    back = back + 1
  end
  local turn = #piece - back % #piece
  piece = piece:sub(turn + 1) .. piece:sub(1, turn)
  return if change.was == "" then { at = change.at - back, was = "", now = piece } else { at = change.at - back, was = piece, now = "" } end
end

--- Returns the set of the numbers in `list`.
local function set(list: {integer}): {integer: boolean}
  local out: mut {integer: boolean} = {}
  for _, one in ipairs(list) do
    out[one] = true
  end
  return out
end

local class Sections
  --- The first byte of each collapsed heading, and the text that these places fit.
  mut closed: {integer}
  mut of: string
  --- The text as it was last read, and its headings.
  mut read?: Markdown.Document
  --- The text, or an earlier one, as the page of the window read it. It saves the time to read it again.
  mut near?: Markdown.Document
  mut all: {Section}

  --- Moves the collapsed headings with their words after a change of the text. A heading that the change replaced is not collapsed any more.
  function follow(self, text: string)
    if text == self.of then return end
    -- A window can have its places before its text.
    if #self.closed > 0 and self.of ~= "" then
      local its = lined(self.of, Updates.difference(self.of, text))
      local kept: mut {integer} = {}
      for _, at in ipairs(self.closed) do
        if at < its.at then
          kept[#kept + 1] = at
        elseif at >= its.at + #its.was then
          kept[#kept + 1] = at + #its.now - #its.was
        end
      end
      self.closed = kept
    end
    self.of = text
  end

  --- Returns the headings of the text, and forgets the places without one.
  function headings(self): {Section}
    local text = self.of
    if text == "" then return {} end
    if self.read == nil or self.read!.text ~= text then
      local its = Markdown.read(text, self.near or self.read)
      local all: mut {Section} = {}
      -- The line break before the next heading, or at the end of the text, stays visible, so that the cursor can go below the heading.
      local finish = if text:sub(-1) == "\n" then #text else #text + 1 end
      for _, block in ipairs(its.blocks) do
        if block.node.kind ~= "heading" then continue end
        local last = block.offset + block.node.offset + block.node.length - 2
        all[#all + 1] = { at = block.offset, from = text:find("[\r\n]", last) or (#text + 1), past = finish, level = assert(block.node.level) }
      end
      for i, one in ipairs(all) do
        for n = i + 1, #all do
          if all[n]!.level <= one.level then
            one.past = all[n]!.at - 1
            break
          end
        end
      end
      self.read, self.near, self.all = its, nil, all
    end
    local kept: mut {integer} = {}
    local closed = set(self.closed)
    for _, one in ipairs(self.all) do
      if closed[one.at] == true then kept[#kept + 1] = one.at end
    end
    self.closed = kept
    return self.all
  end

  --- Collapses the section of the heading at the byte `at`, or opens it. With `all`, does the same to each section whose heading has that level.
  function turn(self, at: integer, all: boolean)
    local level = 0
    local headings = self:headings()
    for _, one in ipairs(headings) do
      if one.at == at then level = one.level end
    end
    local closed = set(self.closed)
    local opens = closed[at] == true
    local now: mut {integer} = {}
    for _, one in ipairs(headings) do
      local its = one.at == at or (all and one.level == level)
      if (its and not opens) or (not its and closed[one.at] == true) then now[#now + 1] = one.at end
    end
    self.closed = now
  end

  --- Opens the sections that hide the place after `bytes` bytes. Returns whether there were any.
  function open(self, bytes: integer): boolean
    if #self.closed == 0 then return false end
    local now: mut {integer} = {}
    local headings = self:headings()
    local closed = set(self.closed)
    for _, one in ipairs(headings) do
      if closed[one.at] == true and not (bytes >= one.from and bytes < one.past) then
        now[#now + 1] = one.at
      end
    end
    local some = #now < #self.closed
    self.closed = now
    return some
  end

  --- Returns the sections for the host.
  function for_page(self): {Host.Section}
    local bytes, count = 0, 0
    --- Returns the number of UTF-16 units before the byte `at`. Each call is for a later place.
    local function units(at: integer): integer
      count = count + Lines.units(self.of:sub(bytes + 1, at - 1), at - 1 - bytes)
      bytes = at - 1
      return count
    end
    local ends: mut {integer: integer} = {}
    local headings = self:headings()
    local starts: mut {{integer}} = {}
    for _, one in ipairs(headings) do
      local at = units(one.at)
      starts[#starts + 1] = { at, units(one.from) }
      ends[one.at - 1] = at - 1
    end
    local last = if self.of:sub(-1) == "\n" then #self.of else #self.of + 1 end
    ends[last] = units(math.max(last, bytes + 1))
    local out: mut {Host.Section} = {}
    local closed = set(self.closed)
    for i, one in ipairs(headings) do
      out[#out + 1] = { at = starts[i]![1]!, from = starts[i]![2]!, to = ends[one.past] or 0, closed = closed[one.at] == true }
    end
    return out
  end
end

--- Returns the sections of the text `of`, where the headings at the bytes `closed` are collapsed.
function Sections.new(of: string, closed: {integer}): Sections
  return { closed = closed, of = of, all = {}, read = nil, near = nil }
end

return Sections
