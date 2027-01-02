--- Finds the units in one paragraph of a text, such as a word, a sentence or what is in brackets, and the lines of a text. lib/units.tl uses it for
--- all kinds of texts.

local String = require("cosmic.string")

local record UnitsWords
  --- A range of a text, from byte `from` up to but not including byte `past`. `level` is 2 for a word or a part of a sentence, 3 for a sentence or
  --- its equivalent, 4 for a paragraph or its equivalent, and 5 for a larger unit.
  record Unit
    from: integer
    past: integer
    level: integer
  end
  type Sink = function(from: integer, past: integer, level: integer)

  --- An open bracket or quotation mark, in a paragraph or in code.
  record Open
    from: integer
    width: integer
    close: string
    commas: mut {integer}
  end

  --- A line of a text: its first byte, the byte after its end, and its indentation.
  record Line
    from: integer
    past: integer
    text: string
    blank: boolean
    depth: integer
  end

  --- The mark that closes each bracket, quotation mark or sign of emphasis.
  CLOSE: {string: string}
end

local type Sink = UnitsWords.Sink
local type Open = UnitsWords.Open
local type Line = UnitsWords.Line

UnitsWords.CLOSE = { ["("] = ")", ["["] = "]", ["{"] = "}", ["\2"] = "\3", ['"'] = '"', ["`"] = "`", ["*"] = "*", ["**"] = "**" }

--- Replaces punctuation outside ASCII with control bytes, so that it does not count as letters. The length in bytes stays the same. \2 opens a
--- quotation, \3 closes one, and \1 is any other byte.
function UnitsWords.masked(text: string): string
  if text:find("[\xC2\xE2\xE3]") == nil then return text end
  local out = text:gsub("\xE2\x80\xA6", "\1\1."):gsub("\xE2\x80\x9C", "\2\1\1"):gsub("\xE2\x80\x9D", "\1\1\3"):gsub("\xC2\xAB", "\2\1"):gsub("\xC2\xBB", "\1\3")
  out = out:gsub("\xE2[\x80\x81][\x80-\xBF]", "\1\1\1"):gsub("\xE3\x80[\x80-\xBF]", "\1\1\1"):gsub("\xC2[\x80-\xBF]", "\1\1")
  return out
end

local LETTER <const> = "[%w_$\128-\255]"

--- Returns the start and the end of the run of bytes in `class` around `at`. The end is the first byte after the run.
local function run(text: string, at: integer, class: string): (integer, integer)
  local from = at
  while from > 1 and text:sub(from - 1, from - 1):find(class) ~= nil do
    from = from - 1
  end
  local _, last = text:find("^" .. class .. "+", at)
  return from, if last ~= nil then last + 1 else at end
end

--- Returns the run of bytes in `class` around `at`.
function UnitsWords.span(text: string, at: integer, class: string): UnitsWords.Unit
  local from, past = run(text, at, class)
  return { from = from, past = past, level = 2 }
end

--- Adds the word at `at`. In prose, a name such as `home.md:5` or `a/b_c` is one word.
function UnitsWords.word(text: string, at: integer, add: Sink, code?: boolean)
  if code ~= true then
    local from, past = run(text, at, "%S")
    local all = text:sub(from, past - 1)
    local lead = #(all:match("^[^%w_$/~@#+.%-\128-\255]*") or "")
    local name = all:sub(lead + 1):gsub("[^%w_$/\128-\255]+$", "")
    local first = from + lead
    if name:find("^[%w_$~@#+./:,=&?%%%-]+$") ~= nil and (name:find("[/_:@=]") ~= nil or name:find("%w%.%w") ~= nil or name:find("^[+.~][%w_]") ~= nil) and at >= first and at < first + #name then
      add(first, first + #name, 2)
      return
    end
  end
  local from, past = run(text, at, LETTER)
  if past == at then
    add(at, at + 1, 2)
    return
  end
  if code ~= true then
    -- An apostrophe inside a word belongs to the word.
    while text:sub(past, past + 1):find("^'%a") ~= nil do
      local _, after = run(text, past + 1, LETTER)
      past = after
    end
    if text:sub(from - 2, from - 1):find("^%a'") ~= nil then
      from = run(text, from - 2, LETTER)
    end
  end
  add(from, past, 2)
end

local ABBREVIATION <const>: {string: boolean} = { ["e.g"] = true, ["i.e"] = true, etc = true, vs = true, cf = true, approx = true, no = true, No = true, Mr = true, Mrs = true, Ms = true, Dr = true, St = true }

--- Adds the sentence at `at` in one paragraph. A line break does not end a sentence.
function UnitsWords.sentence(text: string, at: integer, add: Sink)
  local from, look = 1, 1
  while true do
    local stop, last = text:find("[.!?]+[%)%]\"'`*_\1\3]*%s+", look)
    if stop == nil or last == nil then break end
    look = last + 1
    local before = text:sub(math.max(from, stop - 12), stop - 1):match("([%a.]+)$") or ""
    -- A sentence does not end after an abbreviation, and does not start with a lower-case letter.
    if text:find("^[%(%[\"'`*_\1\2]*%l", look) == nil and ABBREVIATION[before] ~= true and before:find("^%u$") == nil and look <= #text then
      if at < look then
        add(from, look, 3)
        return
      end
      from = look
    end
  end
  add(from, #text + 1, 3)
end

--- Adds the text inside the brackets, quotation marks or emphasis around `at` in one paragraph, first without and then with the marks.
function UnitsWords.enclosed(text: string, at: integer, add: Sink)
  local open: mut {Open} = {}
  local n = 1
  while true do
    local here = text:find("[%(%)%[%]{}\"`*\2\3]", n)
    if here == nil then break end
    local mark = text:sub(here, here)
    if mark == "*" and text:sub(here, here + 1) == "**" then mark = "**" end
    n = here + #mark
    local found = 0
    for i, one in ipairs(open) do
      if one.close == mark then found = i end
    end
    if found > 0 then
      local one = assert(open[found])
      while #open >= found do
        table.remove(open)
      end
      if one.from <= at and at < n then
        -- A closing mark outside ASCII has several bytes.
        local stop = if mark == "\3" then here - #(text:sub(1, here - 1):match("\1*$") or "") else here end
        add(one.from + one.width, stop, 2)
        add(one.from, n, 2)
        -- Include the target of a link.
        local _, last = text:find("^%b()", n)
        if mark == "]" and last ~= nil then add(one.from, last + 1, 2) end
      end
    else
      local close = UnitsWords.CLOSE[mark]
      if close ~= nil and (mark:sub(1, 1) ~= "*" or text:find("^%S", n) ~= nil) then
        open[#open + 1] = { from = here, width = if mark == "\2" then #(text:match("^\2\1*", here) or mark) else #mark end, close = close, commas = {} }
      end
    end
  end
end

--- Returns `add` for a part of a text that starts after byte `by`.
function UnitsWords.moved(add: Sink, by: integer): Sink
  return function(from: integer, past: integer, level: integer) add(from + by, past + by, level) end
end

--- Adds the units of the paragraph `text`.
function UnitsWords.paragraph(text: string, at: integer, add: Sink)
  local plain = UnitsWords.masked(text)
  UnitsWords.word(plain, at, add)
  UnitsWords.enclosed(plain, at, add)
  UnitsWords.sentence(plain:gsub("%s", " "), at, add)
  add(1, #text + 1, 4)
end

--- Returns the lines of `text`.
function UnitsWords.lined(text: string): {Line}
  local out: mut {Line} = {}
  local from = 1
  for line in String.lines(text) do
    local lead = line:match("^%s*") or ""
    out[#out + 1] = { from = from, past = from + #line, text = line, blank = #lead == #line, depth = #lead:gsub("\t", "    ") }
    from = from + #line + 1
  end
  return out
end

--- Returns the number of the line that contains byte `at`.
function UnitsWords.line_of(lines: {Line}, at: integer): integer
  local low, high = 1, #lines
  while low < high do
    local middle = (low + high + 1) // 2
    if assert(lines[middle]).from <= at then low = middle else high = middle - 1 end
  end
  return low
end

return UnitsWords
