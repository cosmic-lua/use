--- The units of a text around a place: word, sentence, paragraph and more, each inside the next one, for clicks and keys that select more and more.
---
--- What a sentence and a paragraph are depends on the text. In code they are a line, and a statement with all that is in it; in JSON an item, and an object; in a table a
--- field, and a row. Code is read by its brackets, its strings, its comments and its indentation alone, so that one set of rules does for every language.

local String = require("cosmic.string")

local record Units
  --- A part of a text, from its byte `from` up to the byte `past`, which is not in it. `level` is 2 for a word or a part of a sentence, 3 for a sentence or what is
  --- like one, 4 for a paragraph or what is like one, and 5 for what is larger.
  record Unit
    from: integer
    past: integer
    level: integer
  end
  --- What sort of text there is: `prose` (Markdown too), `table`, `output`, which is code of no known sort, or a file by the ending of its name.
  type Kind = string
end

local type Unit = Units.Unit
local type Sink = function(from: integer, past: integer, level: integer)

--- What a comment begins with, by the ending of a name. Data has none.
local COMMENT <const>: {string: string} = {
  tl = "--", lua = "--", sql = "--", hs = "--", js = "//", mjs = "//", cjs = "//", ts = "//", tsx = "//", jsx = "//", c = "//", h = "//", cc = "//", cpp = "//", zig = "//", go = "//", rs = "//",
  java = "//", swift = "//", kt = "//", css = "//", py = "#", sh = "#", bash = "#", zsh = "#", rb = "#", yaml = "#", yml = "#", toml = "#", conf = "#", ini = "#", mk = "#",
  json = "", jsonl = "", html = "", xml = "", svg = "",
}

--- What sort of text the file called `name` is.
function Units.kind(name: string): Units.Kind
  local ending = (name:match("%.(%w+)$") or ""):lower()
  if ending == "csv" or ending == "tsv" then return "table" end
  if COMMENT[ending] ~= nil then return ending end
  return if name:match("^%+[^/]*$") ~= nil or name:match("/%+[^/]*$") ~= nil then "output" else "prose" end
end

--- `text` with one byte for one, where marks that are no ASCII cannot be taken for letters: \2 opens a quotation, \3 closes one, and \1 is any other.
local function masked(text: string): string
  if text:find("[\xC2\xE2\xE3]") == nil then return text end
  local out = text:gsub("\xE2\x80\xA6", "\1\1."):gsub("\xE2\x80\x9C", "\2\1\1"):gsub("\xE2\x80\x9D", "\1\1\3"):gsub("\xC2\xAB", "\2\1"):gsub("\xC2\xBB", "\1\3")
  out = out:gsub("\xE2[\x80\x81][\x80-\xBF]", "\1\1\1"):gsub("\xE3\x80[\x80-\xBF]", "\1\1\1"):gsub("\xC2[\x80-\xBF]", "\1\1")
  return out
end

local LETTER <const> = "[%w_$\128-\255]"

--- The first byte of the run of bytes of the class `class` that ends before `at`, and the first byte past the run that begins there.
local function run(text: string, at: integer, class: string): (integer, integer)
  local from = at
  while from > 1 and text:sub(from - 1, from - 1):find(class) ~= nil do
    from = from - 1
  end
  local _, last = text:find("^" .. class .. "+", at)
  return from, if last ~= nil then last + 1 else at end
end

--- What stands between spaces at `at`, without the marks around it: what a press there names.
function Units.name(text: string, at: integer): string
  local from, past = run(text, at, "%S")
  return (text:sub(from, past - 1):gsub("^[%(<%[\"'`*]+", ""):gsub("[%)>%]\"'`*.,:;]+$", ""))
end

--- The word at `at`. A name such as `home.md:5` or `a/b_c` is one word in prose.
local function word(text: string, at: integer, add: Sink, code?: boolean)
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
    -- An apostrophe in a word is of it.
    while text:sub(past, past + 1):find("^'%a") ~= nil do
      local _, after = run(text, past + 1, LETTER)
      past = after
    end
    if text:sub(from - 2, from - 1):find("^%a'") ~= nil then from = run(text, from - 2, LETTER) end
  end
  add(from, past, 2)
end

local ABBREVIATION <const>: {string: boolean} = { ["e.g"] = true, ["i.e"] = true, etc = true, vs = true, cf = true, approx = true, no = true, No = true, Mr = true, Mrs = true, Ms = true, Dr = true, St = true }

--- The sentence at `at` in one paragraph, whose lines may be broken anywhere.
local function sentence(text: string, at: integer, add: Sink)
  local from, look = 1, 1
  while true do
    local stop, last = text:find("[.!?]+[%)%]\"'`*_\1\3]*%s+", look)
    if stop == nil or last == nil then break end
    look = last + 1
    local before = text:sub(math.max(from, stop - 12), stop - 1):match("([%a.]+)$") or ""
    -- An abbreviation ends none, and a small letter begins none.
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

local CLOSE <const>: {string: string} = { ["("] = ")", ["["] = "]", ["{"] = "}", ["\2"] = "\3", ['"'] = '"', ["`"] = "`", ["*"] = "*", ["**"] = "**" }

--- A bracket or a quote that is open, in a paragraph or in code.
local record Open
  from: integer
  width: integer
  close: string
  commas: mut {integer}
end

--- What stands in brackets, quotes or marks around `at` in one paragraph: without them, and with them.
local function enclosed(text: string, at: integer, add: Sink)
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
        -- A mark that is no ASCII has more bytes.
        local stop = if mark == "\3" then here - #(text:sub(1, here - 1):match("\1*$") or "") else here end
        add(one.from + one.width, stop, 2)
        add(one.from, n, 2)
        -- A link has its target after it.
        local _, last = text:find("^%b()", n)
        if mark == "]" and last ~= nil then add(one.from, last + 1, 2) end
      end
    else
      local close = CLOSE[mark]
      if close ~= nil and (mark:sub(1, 1) ~= "*" or text:find("^%S", n) ~= nil) then
        open[#open + 1] = { from = here, width = if mark == "\2" then #(text:match("^\2\1*", here) or mark) else #mark end, close = close, commas = {} }
      end
    end
  end
end

--- `add`, for a part of a text that begins at the byte `by` + 1.
local function moved(add: Sink, by: integer): Sink
  return function(from: integer, past: integer, level: integer) add(from + by, past + by, level) end
end

--- The units of the paragraph `text`.
local function paragraph(text: string, at: integer, add: Sink)
  local plain = masked(text)
  word(plain, at, add)
  enclosed(plain, at, add)
  sentence(plain:gsub("%s", " "), at, add)
  add(1, #text + 1, 4)
end

--- A line of a text: its first byte, the byte past its end, and how far in it stands.
local record Line
  from: integer
  past: integer
  text: string
  blank: boolean
  depth: integer
end

local function lined(text: string): {Line}
  local out: mut {Line} = {}
  local from = 1
  for line in String.lines(text) do
    local lead = line:match("^%s*") or ""
    out[#out + 1] = { from = from, past = from + #line, text = line, blank = #lead == #line, depth = #lead:gsub("\t", "    ") }
    from = from + #line + 1
  end
  return out
end

--- The number of the line that has the byte `at`.
local function line_of(lines: {Line}, at: integer): integer
  local low, high = 1, #lines
  while low < high do
    local middle = (low + high + 1) // 2
    if assert(lines[middle]).from <= at then low = middle else high = middle - 1 end
  end
  return low
end

--- What stands in brackets or in a string of a code, with them.
local record Pair
  from: integer
  past: integer
  commas: {integer}
  is_string: boolean
end

local record Scan
  pairs: {Pair}
  comments: {Unit}
end

--- The brackets, strings and comments of a code.
local function scan(text: string, kind: Units.Kind): Scan
  local mark = COMMENT[kind] or ""
  local pairs_: mut {Pair} = {}
  local comments: mut {Unit} = {}
  local open: mut {Open} = {}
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
      open[#open + 1] = { from = here, width = 1, close = assert(CLOSE[one]), commas = {} }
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
--- What a line begins with that ends the statement above it, and what goes on with that.
local ENDS <const>, GOES <const> = one_of({ "end", "fi", "done", "esac", "until" }), one_of({ "else", "elseif", "elif", "except", "finally", "catch", "then", "do" })
local function goes(line: string): boolean
  return GOES[line:match("^%s*}?%s*(%a+)") or ""] == true
end
local function ends(line: string): boolean
  return line:find("^%s*[%)%]}]") ~= nil or line:find("^%s*</") ~= nil or ENDS[line:match("^%s*(%a+)") or ""] == true
end

--- The units of a code or of data.
local function code(text: string, at: integer, kind: Units.Kind, add: Sink)
  local lines, scanned = lined(text), scan(text, kind)
  local comments, data = scanned.comments, kind == "json" or kind == "jsonl"
  word(text, at, add, true)
  -- A name with its parts, such as `a.b:c`.
  local from, past = run(text, at, "[%w_$.:]")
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
    local first, last = line_of(lines, pair.from), line_of(lines, pair.past - 1)
    local more = first ~= last
    add(pair.from + 1, pair.past - 1, if more then 5 else 2 end)
    add(pair.from, pair.past, if not more then 2 elseif data then 4 else 5 end)
    if pair.is_string then
      if at > pair.from and at < pair.past - 1 then
        enclosed(masked(text:sub(pair.from + 1, pair.past - 2)), at - pair.from, moved(add, pair.from))
      end
      continue
    end
    if more then span(first, last, 5) end
    -- One of the things between the commas.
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
  local here = line_of(lines, at)
  add(1, #text + 1, 5)
  local line = assert(lines[here])
  if line.blank then return end
  add(line.from, line.past, 3)
  --- Whether the line `n` is of a comment and of nothing else.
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
    -- Lines of comments that stand together are a paragraph, whose marks are no words.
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
    paragraph(its:sub(2), at - begins + 1, moved(add, begins - 1))
  end
  --- The last line of the statement that begins in the line `n`.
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
  --- The first line of the statement that the line `n` is of.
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
      -- The statements beside it, up to an empty line.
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
      -- With the comment above it.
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
    -- All that stands in there.
    local bottom = up + 1
    while lines[bottom + 1] ~= nil and (assert(lines[bottom + 1]).blank or assert(lines[bottom + 1]).depth >= depth) do
      bottom = bottom + 1
    end
    span(up + 1, bottom, 5)
    first, level = beginning(up), 5
  end
end

--- The units of a table of fields: field, row, all.
local function fields(text: string, at: integer, add: Sink)
  local lines = lined(text)
  local line = assert(lines[line_of(lines, at)])
  local separator = if line.text:find("\t", 1, true) ~= nil then "\t" else "," end
  local from, past, quoted = line.from, line.past, false
  for n = line.from, line.past - 1 do
    local one = text:sub(n, n)
    if one == '"' then
      quoted = not quoted
    elseif one == separator and not quoted then
      if n < at then
        from = n + 1
      else
        past = n
        break
      end
    end
  end
  word(masked(text), at, add)
  add(from, past, 3)
  add(line.from, line.past, 4)
  add(1, #text + 1, 5)
end

--- How deep a heading is, or nil.
local function heading(line: string): integer?
  local marks = line:match("^(#+)%s")
  return if marks ~= nil and #marks <= 6 then #marks else nil end
end
--- What an item of a list begins with, or nil.
local function item(line: string): string?
  local lead = line:match("^%s*[-*+]%s+") or line:match("^%s*%d+[.%)]%s+")
  return if lead ~= nil then lead .. (line:match("^%[[ xX]%]%s+", #lead + 1) or "") else nil end
end
local function fence(line: string): string?
  return line:match("^%s*```%s*(%w*)") or line:match("^%s*~~~%s*(%w*)")
end
local function quote(line: string): string? return line:match("^%s*>[%s>]*") end

--- The units of a Markdown text, or of one with no marks.
local function prose(text: string, at: integer, add: Sink)
  local lines = lined(text)
  local here = line_of(lines, at)
  add(1, #text + 1, 5)
  local function span(first: integer, last: integer, level: integer)
    add(assert(lines[first]).from, assert(lines[last]).past, level)
  end
  local opened, language = 0, ""
  for n = 1, here do
    local found = fence(assert(lines[n]).text)
    if found ~= nil then
      if opened == 0 then opened, language = n, found elseif n < here then opened = 0 end
    end
  end
  -- A section goes from its heading to the next one that is not below it.
  local least = 7
  for n = here, 1, -1 do
    local its = heading(assert(lines[n]).text)
    if its ~= nil and its < least then
      least = its
      local last = n
      while lines[last + 1] ~= nil and (heading(assert(lines[last + 1]).text) or 7) > its do
        last = last + 1
      end
      span(n, last, 5)
    end
  end
  if opened > 0 then
    local close = opened + 1
    while lines[close] ~= nil and fence(assert(lines[close]).text) == nil do
      close = close + 1
    end
    span(opened, math.min(close, #lines), 5)
    if here > opened and here < close then
      local from, past = assert(lines[opened + 1]).from, assert(lines[close - 1]).past
      code(text:sub(from, past - 1), at - from + 1, if COMMENT[language] ~= nil then language else "output" end, moved(add, from - 1))
    else
      word(text, at, add)
    end
    return
  end
  local line = assert(lines[here])
  if line.blank then return end
  local function row(n: integer): boolean
    local its = lines[n]
    return its ~= nil and its.text:find("^%s*|") ~= nil
  end
  if row(here) then
    local from, past = line.from, line.past
    for n = line.from, line.past - 1 do
      if text:sub(n, n) == "|" then
        if n < at then
          from = n + 1
        elseif n > at then
          past = n
          break
        end
      end
    end
    word(masked(text), at, add)
    enclosed(masked(text:sub(from, past - 1)), math.max(at - from + 1, 1), moved(add, from - 1))
    add(from, past, 3)
    span(here, here, 4)
    local first, last = here, here
    while row(first - 1) do
      first = first - 1
    end
    while row(last + 1) do
      last = last + 1
    end
    span(first, last, 5)
    return
  end
  -- The paragraph: up to an empty line, a heading, or the next item.
  local function stops(n: integer): boolean
    local its = lines[n]
    return its == nil or its.blank or heading(its.text) ~= nil or fence(its.text) ~= nil
  end
  local first, last = here, here
  if heading(line.text) == nil then
    while item(assert(lines[first]).text) == nil and not stops(first - 1) do
      first = first - 1
    end
    while not stops(last + 1) and item(assert(lines[last + 1]).text) == nil do
      last = last + 1
    end
  end
  local top = assert(lines[first])
  local lead = item(top.text)
  local from = top.from + #(top.text:match("^#+%s+") or lead or quote(top.text) or "")
  local its = text:sub(from, assert(lines[last]).past - 1):gsub("\n%s*>[%s>]*", function(found: string): string
    return (" "):rep(#found)
  end)
  paragraph(its, math.max(at - from + 1, 1), moved(add, from - 1))
  span(first, last, 4)
  if quote(line.text) ~= nil then
    local above, below = first, last
    while lines[above - 1] ~= nil and quote(assert(lines[above - 1]).text) ~= nil do
      above = above - 1
    end
    while lines[below + 1] ~= nil and quote(assert(lines[below + 1]).text) ~= nil do
      below = below + 1
    end
    span(above, below, 5)
  end
  if lead == nil then return end
  -- An item with those below it, then the item that it is below, and at last the list.
  local n = first
  while true do
    local depth = assert(lines[n]).depth
    local function below(k: integer): boolean
      local one = lines[k]
      if one ~= nil and one.blank then one = lines[k + 1] end
      return one ~= nil and not one.blank and one.depth > depth
    end
    local bottom = if n == first then last else n end
    while below(bottom + 1) do
      bottom = bottom + 1
    end
    span(n, bottom, 5)
    local up = n - 1
    while up >= 1 and (assert(lines[up]).blank or assert(lines[up]).depth >= depth) and heading(assert(lines[up]).text) == nil do
      up = up - 1
    end
    if depth == 0 or up < 1 or item(assert(lines[up]).text) == nil then break end
    n = up
  end
  local function of_list(k: integer): boolean
    local one = lines[k]
    return one ~= nil and not one.blank and (item(one.text) ~= nil or one.depth > 0)
  end
  while of_list(first - 1) do
    first = first - 1
  end
  while of_list(last + 1) do
    last = last + 1
  end
  span(first, last, 5)
end

--- The place that is meant by `at`, which may be beside a word or past the end of a line.
local function meant(text: string, at: integer): integer
  if text:find("^%S", at) ~= nil then return at end
  if at > 1 and text:find("^%S", at - 1) ~= nil then return at - 1 end
  return text:find("%S", at) or math.max(#(text:gsub("%s+$", "")), 1)
end

--- The units of `text` that hold its bytes from `from` up to `past`, which is not in it, from the smallest one, without the space around them. `rendered` leaves out
--- those that a rendered text shows as the one before, since they have only marks more.
function Units.around(text: string, kind: Units.Kind, from: integer, past: integer, rendered?: boolean): {Unit}
  local all: mut {Unit} = {}
  local function add(first: integer, after: integer, level: integer)
    local begins, stops = first, after
    while begins < stops and text:find("^[%s\1]", begins) ~= nil do
      begins = begins + 1
    end
    while stops > begins and text:find("^[%s\1]", stops - 1) ~= nil do
      stops = stops - 1
    end
    if begins < stops and begins <= from and stops >= past then
      all[#all + 1] = { from = begins, past = stops, level = level }
    end
  end
  if text:find("%S") == nil then return all end
  if kind == "prose" then
    prose(text, from, add)
  elseif kind == "table" then
    fields(text, from, add)
  else
    code(text, from, kind, add)
  end
  table.sort(all, function(a: Unit, b: Unit): boolean
    local one, other = a.past - a.from, b.past - b.from
    return if one ~= other then one < other else a.level < b.level end
  end)
  local out: mut {Unit} = {}
  for _, one in ipairs(all) do
    local last = out[#out]
    if last == nil then
      out[1] = one
    elseif one.from <= last.from and one.past >= last.past then
      local before, after = text:sub(one.from, last.from - 1), text:sub(last.past, one.past - 1)
      local same = before == "" and after == ""
      if rendered == true and before:find("^[%s#>*+`|%-]*%d*[.%)]?%s*$") ~= nil and after:find("^[%s`|*]*$") ~= nil then
        same = true
      end
      if same then
        table.remove(out)
        out[#out + 1] = { from = last.from, past = last.past, level = math.max(last.level, one.level) }
      else
        out[#out + 1] = one
      end
    end
  end
  return out
end

--- What the click number `count` at the byte `at` takes: 2 a word, 3 a sentence, 4 a paragraph, or what is like them, and then more each time. On a bracket or a quote
--- it begins with what stands between. nil where there is nothing.
function Units.click(text: string, kind: Units.Kind, at: integer, count: integer, rendered?: boolean): Unit?
  local place = meant(text, at)
  local all = Units.around(text, kind, place, place + 1, rendered)
  local now = all[1]
  if text:find("^[%(%)%[%]{}\"`]", place) ~= nil then
    for _, one in ipairs(all) do
      if (one.from == place or one.past == place + 1) and one.past - one.from > 2 and one.level == 2 then
        now = { from = one.from + 1, past = one.past - 1, level = 2 }
        break
      end
    end
  end
  for step = 3, count do
    if now == nil then break end
    for _, one in ipairs(all) do
      if one.level >= math.min(step, 5) and one.past - one.from > now.past - now.from then
        now = one
        break
      end
    end
  end
  return now
end

--- The next unit that is larger than the bytes from `from` up to `past`, or nil. The two are the same where only a cursor is.
function Units.larger(text: string, kind: Units.Kind, from: integer, past: integer, rendered?: boolean): Unit?
  local first = if from < past then from else meant(text, from) end
  for _, one in ipairs(Units.around(text, kind, first, math.max(past, first + 1), rendered)) do
    if one.past - one.from > past - from then return one end
  end
  return nil
end

return Units
