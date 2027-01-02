--- Finds the units of code and of data, from brackets, strings, comments and indentation (lib/units.tl).

local Words = require("lib.units_words")

local record UnitsCode
  --- The start of a line comment, by file extension. It is empty for a data format.
  COMMENT: {string: string}
end

UnitsCode.COMMENT = {
  tl = "--", lua = "--", sql = "--", hs = "--", js = "//", mjs = "//", cjs = "//", ts = "//", tsx = "//", jsx = "//", c = "//", h = "//", cc = "//", cpp = "//", zig = "//", go = "//", rs = "//",
  java = "//", swift = "//", kt = "//", css = "//", py = "#", sh = "#", bash = "#", zsh = "#", rb = "#", yaml = "#", yml = "#", toml = "#", conf = "#", ini = "#", mk = "#",
  json = "", jsonl = "", html = "", xml = "", svg = "",
}

--- A bracket pair or a string in code, including its delimiters.
local record Pair
  from: integer
  past: integer
  commas: {integer}
  is_string: boolean
end

local record Scan
  pairs: {Pair}
  comments: {Words.Unit}
end

--- Finds the brackets, strings and comments of `text`.
local function scan(text: string, kind: string): Scan
  local mark = UnitsCode.COMMENT[kind] or ""
  local pairs_: mut {Pair} = {}
  local comments: mut {Words.Unit} = {}
  local open: mut {Words.Open} = {}
  local n = 1
  while true do
    local here = text:find("[\"'`%(%)%[%]{},#/%-]", n)
    if here == nil then break end
    local one = text:sub(here, here)
    n = here + 1
    local block = mark == "//" and text:sub(here, here + 1) == "/*"
    if block or (mark ~= "" and text:sub(here, here + #mark - 1) == mark and (mark ~= "#" or here == 1 or text:find("^%s", here - 1) ~= nil)) then
      local stop = if block then "*/" elseif mark == "--" and text:sub(here, here + 3) == "--[[" then "]]" else "\n" end
      local first, last = text:find(stop, here + 2, true)
      local past = if first == nil or last == nil then #text + 1 elseif stop == "\n" then first else last + 1 end
      comments[#comments + 1] = { from = here, past = past, level = 4 }
      n = past
    elseif one == '"' or one == "'" or one == "`" then
      local wanted = if one == "`" then "[`\\]" else "[" .. one .. "\\\n]" end
      local stop = text:find(wanted, here + 1)
      while stop ~= nil and text:sub(stop, stop) == "\\" do
        stop = text:find(wanted, stop + 2)
      end
      if stop ~= nil and text:sub(stop, stop) == one then
        pairs_[#pairs_ + 1] = { from = here, past = stop + 1, commas = {}, is_string = true }
        n = stop + 1
      end
    elseif one == "(" or one == "[" or one == "{" then
      open[#open + 1] = { from = here, width = 1, close = assert(Words.CLOSE[one]), commas = {} }
    elseif one == "," then
      local last = open[#open]
      if last ~= nil then
        last.commas[#last.commas + 1] = here
      end
    else
      local found = 0
      for i, each in ipairs(open) do
        if each.close == one then found = i end
      end
      if found > 0 then
        local first = assert(open[found])
        while #open >= found do
          table.remove(open)
        end
        pairs_[#pairs_ + 1] = { from = first.from, past = here + 1, commas = first.commas, is_string = false }
      end
    end
  end
  return { pairs = pairs_, comments = comments }
end

local function one_of(names: {string}): {string: boolean}
  local out: mut {string: boolean} = {}
  for _, name in ipairs(names) do
    out[name] = true
  end
  return out
end
--- The words that start the last line of a statement, and the words that continue the statement.
local ENDS <const>, GOES <const> = one_of({ "end", "fi", "done", "esac", "until" }), one_of({ "else", "elseif", "elif", "except", "finally", "catch", "then", "do" })
local function goes(line: string): boolean
  return GOES[line:match("^%s*}?%s*(%a+)") or ""] == true
end
local function ends(line: string): boolean
  return line:find("^%s*[%)%]}]") ~= nil or line:find("^%s*</") ~= nil or ENDS[line:match("^%s*(%a+)") or ""] == true
end

--- Adds the units of code or data.
function UnitsCode.code(text: string, at: integer, kind: string, add: Words.Sink)
  local lines, scanned = Words.lined(text), scan(text, kind)
  local comments, data = scanned.comments, kind == "json" or kind == "jsonl"
  Words.word(text, at, add, true)
  -- A name with its parts, such as `a.b:c`.
  local name = Words.span(text, at, "[%w_$.:]")
  local from, past = name.from, name.past
  while text:find("^[.:]", from) ~= nil and from < at do
    from = from + 1
  end
  while past > at + 1 and text:find("^[.:]", past - 1) ~= nil do
    past = past - 1
  end
  add(from, past, 2)
  local function span(first: integer, last: integer, level: integer)
    add(assert(lines[first]).from, assert(lines[last]).past, level)
  end
  for _, pair in ipairs(scanned.pairs) do
    if at < pair.from or at >= pair.past then continue end
    local first, last = Words.line_of(lines, pair.from), Words.line_of(lines, pair.past - 1)
    local more = first ~= last
    add(pair.from + 1, pair.past - 1, if more then 5 else 2 end)
    add(pair.from, pair.past, if not more then 2 elseif data then 4 else 5 end)
    if pair.is_string then
      if at > pair.from and at < pair.past - 1 then
        Words.enclosed(Words.masked(text:sub(pair.from + 1, pair.past - 2)), at - pair.from, Words.moved(add, pair.from))
      end
      continue
    end
    if more then span(first, last, 5) end
    -- Add the item between two commas.
    local before, after = pair.from, pair.past - 1
    for _, comma in ipairs(pair.commas) do
      if comma < at then
        before = comma
      else
        after = comma
        break
      end
    end
    if at > before then add(before + 1, after, if data then 3 else 2 end) end
  end
  local here = Words.line_of(lines, at)
  add(1, #text + 1, 5)
  local line = assert(lines[here])
  if line.blank then return end
  add(line.from, line.past, 3)
  --- Returns true if line `n` contains only a comment.
  local function only(n: integer): boolean
    local its = lines[n]
    if its == nil or its.blank then return false end
    local first = its.from + (its.text:find("%S") or 1) - 1
    for _, comment in ipairs(comments) do
      if comment.from <= first and comment.past >= its.past then return true end
      if comment.from > first then break end
    end
    return false
  end
  for _, comment in ipairs(comments) do
    if at < comment.from or at >= comment.past then continue end
    -- Adjacent comment lines form a paragraph. The comment markers are not words.
    local begins, stops = comment.from, comment.past
    if only(here) then
      local first, last = here, here
      while only(first - 1) do
        first = first - 1
      end
      while only(last + 1) do
        last = last + 1
      end
      begins, stops = math.min(begins, assert(lines[first]).from), math.max(stops, assert(lines[last]).past)
    end
    local function blanks(found: string): string return (" "):rep(#found) end
    local its = ("\n" .. text:sub(begins, stops - 1)):gsub("\n[ \t]*%-%-+", blanks):gsub("\n[ \t]*//+", blanks):gsub("\n[ \t]*/%*+", blanks):gsub("\n[ \t]*#+!?", blanks):gsub("\n[ \t]*%*+", blanks)
    Words.paragraph(its:sub(2), at - begins + 1, Words.moved(add, begins - 1))
  end
  --- Returns the last line of the statement that starts at line `n`.
  local function ending(n: integer): integer
    local depth, last = assert(lines[n]).depth, n
    for k = n + 1, #lines do
      local its = assert(lines[k])
      if its.blank then continue end
      if its.depth > depth or (its.depth == depth and goes(its.text)) then
        last = k
      else
        if its.depth == depth and last > n and ends(its.text) then last = k end
        break
      end
    end
    return last
  end
  --- Returns the first line of the statement that contains line `n`.
  local function beginning(n: integer): integer
    local first = n
    while first > 1 do
      local its = assert(lines[first])
      if not ends(its.text) and not goes(its.text) then break end
      local k = first - 1
      while k > 1 and (assert(lines[k]).blank or assert(lines[k]).depth > its.depth) do
        k = k - 1
      end
      if assert(lines[k]).depth ~= its.depth then break end
      first = k
    end
    return first
  end
  local first, level = beginning(here), 4
  while true do
    local depth, last = assert(lines[first]).depth, ending(first)
    if last > first then span(first, last, level) end
    if level == 4 then
      -- The adjacent statements, up to an empty line.
      local top, bottom = first, last
      while top > 1 and not assert(lines[top - 1]).blank and assert(lines[top - 1]).depth >= depth do
        local k = top - 1
        while k >= 1 and (assert(lines[k]).blank or assert(lines[k]).depth > depth) do
          k = k - 1
        end
        if k < 1 or assert(lines[k]).depth < depth then break end
        top = beginning(k)
      end
      while true do
        local next_one = lines[bottom + 1]
        if next_one == nil or next_one.blank or next_one.depth ~= depth or ends(next_one.text) then
          break
        end
        bottom = ending(bottom + 1)
      end
      span(top, bottom, 4)
    else
      -- Include the comment above the statement.
      local top = first
      while only(top - 1) do
        top = top - 1
      end
      span(top, last, 5)
    end
    local up = first - 1
    while up >= 1 and (assert(lines[up]).blank or assert(lines[up]).depth >= depth) do
      up = up - 1
    end
    if depth == 0 or up < 1 then break end
    -- Everything inside the enclosing statement.
    local bottom = up + 1
    while lines[bottom + 1] ~= nil and (assert(lines[bottom + 1]).blank or assert(lines[bottom + 1]).depth >= depth) do
      bottom = bottom + 1
    end
    span(up + 1, bottom, 5)
    first, level = beginning(up), 5
  end
end

return UnitsCode
