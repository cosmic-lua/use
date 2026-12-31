--- The words that a program marked in a window, or that have a comment, as ranges of the source. The windows program looks for them again after each change of
--- the text, so a host only colors the ranges that it gets ([`Host.Marked`]).

local Host = require("lib.host")
local Lines = require("lib.lines")
local Page = require("cosmic.markdown.page")
local String = require("cosmic.string")

local record Marked
  --- A range of a text in bytes. `past` is behind it.
  record Range
    from: integer
    past: integer
  end
  --- The marks that a host got, and the text that they are in.
  record Placed
    body: string
    its: {Host.Marked}
  end
end

--- What counts in a search. A text can be from the source or from the rendered text, which has other signs.
local WORD <const> = "[%w\128-\255]+"

local function letters(text: string): string return (text:gsub("[^%w\128-\255]+", "")) end

--- The letters that a window shows, in one text. `first` has the number of the first letter of each word there, and `from` its byte in the source.
local record Known
  body: string
  page?: Page.Page
  all: string
  first: {integer}
  from: {integer}
end

--- The last one, because most changes of the marks are not a change of the text.
local last: Known?

--- Returns the letters that the window shows: those of the whole text `body`, or of its page.
local function known(body: string, page?: Page.Page): Known
  local old = last
  if old ~= nil and old.body == body and old.page == page then return old end
  local words: mut {string} = {}
  local first: mut {integer} = {}
  local from: mut {integer} = {}
  local count = 1
  local function add(text: string, base: integer)
    for at, word in text:gmatch("()(" .. WORD .. ")") do
      local its = tostring(word)
      words[#words + 1], first[#first + 1], from[#from + 1] = its, count, base + (math.tointeger(at) or 1)
      count = count + #its
    end
  end
  if page == nil then
    add(body, 0)
  else
    for n, block in ipairs(page.blocks) do
      local base = page.document.blocks[n]!.offset - 1
      for _, run in ipairs(block.runs) do
        if not run.whole then
          add(block.shown:sub(run.at, run.at + run.long - 1), base + run.from - 1)
        end
      end
    end
  end
  local its: Known = { body = body, page = page, all = table.concat(words), first = first, from = from }
  last = its
  return its
end

--- Returns the byte in the source of the letter number `n`.
local function byte_of(its: Known, n: integer): integer
  local low, high = 1, #its.first
  while low < high do
    local mid = (low + high + 1) // 2
    if its.first[mid]! <= n then low = mid else high = mid - 1 end
  end
  return its.from[low]! + n - its.first[low]!
end

--- Returns the text that `page` shows for the `size` bytes of its source from `from` on.
local function shown(page: Page.Page, from: integer, size: integer): string
  local first, past = page:shown(from, size)
  if first == nil or past == nil then return "" end
  local out: mut {string} = {}
  for n = first.block, past.block do
    out[#out + 1] = page.blocks[n]!.shown:sub(if n == first.block then first.offset else 1 end, if n == past.block then past.offset - 1 else -1 end)
  end
  return table.concat(out)
end

--- Returns whether `page` shows something of a range, or true for a source.
local function visible(page: Page.Page?, from: integer, size: integer): boolean
  return page == nil or page:shown(from, size) ~= nil
end

--- Returns whether two texts have the same letters, or the same signs if they have no letters.
local function same(one: string, other: string): boolean
  local its = letters(one)
  return its == letters(other) and (its ~= "" or one == other)
end

--- Returns the range of `one`, which can have its place before it, or nil if the window does not show it.
local function place(one: string, body: string, page?: Page.Page): Marked.Range?
  local start, stop, rest = one:match("^#(%d+),#(%d+) (.*)$")
  local words = String.trim(rest or one)
  local wanted, near = letters(words), 1
  if rest ~= nil then
    near = Lines.byte(body, math.tointeger(tonumber(start)) or 0) + 1
    local size = Lines.byte(body, math.tointeger(tonumber(stop)) or 0) + 1 - near
    if size > 0 and visible(page, near, size) and (same(body:sub(near, near + size - 1), words) or (wanted ~= "" and page ~= nil and letters(shown(page, near, size)) == wanted)) then
      return { from = near, past = near + size }
    end
  end
  if wanted == "" then
    -- Signs alone, such as `->`.
    local best: Marked.Range?
    local from, to = body:find(words, 1, true)
    while from ~= nil and to ~= nil and to >= from do
      if best ~= nil and math.abs(from - near) >= math.abs(best.from - near) then break end
      if visible(page, from, to - from + 1) then best = { from = from, past = to + 1 } end
      from, to = body:find(words, from + 1, true)
    end
    return best
  end
  local its = known(body, page)
  local best, far = 0, math.maxinteger
  local at = its.all:find(wanted, 1, true)
  while at ~= nil do
    local away = math.abs(byte_of(its, at) - near)
    if away >= far then break end
    best, far = at, away
    at = its.all:find(wanted, at + 1, true)
  end
  return if best > 0 then { from = byte_of(its, best), past = byte_of(its, best + #wanted - 1) + 1 } else nil end
end

--- Returns the ranges in `body` for `others` and for the texts in `marks`, which has them with an empty line between them. A text can have its place before it,
--- in UTF-16 units: `#120,#140 the text`. If the text is not there, the nearest one counts, and one that the window does not show is left out. `page` is the
--- page of a rendered window.
function Marked.places(marks: string, others: {Marked.Range}, body: string, page?: Page.Page): {Host.Marked}
  local all: mut {Marked.Range} = {}
  for one in (marks:gsub("\n\n+", "\0")):gmatch("%Z+") do
    local its = place(one, body, page)
    if its ~= nil then all[#all + 1] = its end
  end
  for _, one in ipairs(others) do
    all[#all + 1] = one
  end
  -- All positions in one pass over the text.
  local bytes: mut {integer} = {}
  for _, one in ipairs(all) do
    bytes[#bytes + 1] = one.from
    bytes[#bytes + 1] = one.past
  end
  table.sort(bytes)
  local units: mut {integer: integer} = {}
  local at, count = 1, 0
  for _, byte in ipairs(bytes) do
    if byte > at then count = count + Lines.units(body:sub(at, byte - 1), byte - at) end
    at = math.max(at, byte)
    units[byte] = count
  end
  local out: mut {Host.Marked} = {}
  for n, one in ipairs(all) do
    out[n] = { from = units[one.from]!, to = units[one.past]! }
  end
  return out
end

return Marked
