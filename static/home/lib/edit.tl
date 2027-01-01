--- Runs a command that changes a text, such as `s/old/new/g`. The commands are a part of those of the editor sam, which Acme uses too:
---
---     ADDRESS COMMAND
---
--- An address is a line `5`, lines `5,8`, the place after 12 characters `#12`, the next match `/regex/`, the end `$`, the selection `.`, or `,` for the whole text. Without an address, a
--- command changes the selection, or the whole text if nothing is selected. An address alone selects that text.
---
--- - `s/regex/text/` replaces the first match, `s2/regex/text/` the second one, and `s/regex/text/g` all matches. In the text, `&` is the match and
---   `\1` the first group.
--- - `d` deletes the text, and `c/text/` replaces it.
--- - `i/text/` inserts a text before it, and `a/text/` inserts one after it.
--- - `x/regex/ COMMAND` runs a command for each match, and `y/regex/ COMMAND` for each text between the matches.
--- - `g/regex/ COMMAND` runs a command if the text contains a match, and `v/regex/ COMMAND` if it does not.
--- - `|LINE`, `<LINE` and `>LINE` use a line of the shell.
---
--- Any punctuation character can stand in place of `/`. `^` and `$` match at each line, and `\n` is a line break.

local Failure = require("cosmic.failure")
local Regex = require("cosmic.regex")

local record Edit
  --- A part of a text: its first byte, and the byte after its last one.
  record Range
    from: integer
    past: integer
  end
  --- A replacement of the bytes from `from` up to `past`.
  record Change
    from: integer
    past: integer
    text: string
  end
  --- The result of a command: its changes in the order of the text, or the text to select, or a line of the shell for a part of the text.
  record Result
    changes: {Change}
    selects?: Range
    line?: string
    at?: Range
  end
end

--- A parsed command. `name` is its letter.
local record Command
  name: string
  pattern?: Regex.Pattern
  text: string
  count: integer
  all: boolean
  inner?: Command
end

--- One end of an address: `line`, `character` (the place after so many), `next` (a match), `end` or `dot`.
local record Point
  kind: string
  line: integer
  pattern?: Regex.Pattern
end

--- A parsed line. `first` and `last` are the two ends of its address.
local record Parsed
  first?: Point
  last?: Point
  command?: Command
end

--- Reads the text up to the next `mark`. Returns it with the position after the mark. A mark after a backslash is part of the text.
local function delimited(words: string, at: integer, mark: string): (string, integer)
  local out: mut {string} = {}
  local here = at
  while here <= #words do
    local one = words:sub(here, here)
    if one == mark then return table.concat(out), here + 1 end
    if one == "\\" and here < #words then
      local two = words:sub(here + 1, here + 1)
      out[#out + 1] = if two == mark then two else one .. two end
      here = here + 2
    else
      out[#out + 1] = one
      here = here + 1
    end
  end
  return table.concat(out), here
end

--- Compiles a pattern whose `^` and `$` match at each line.
local function compiled(source: string): (Regex.Pattern) | (nil, Failure)
  if source == "" then return nil, Failure.new("Edit: the regular expression is empty") end
  return Regex.compile(source, "m")
end

--- Replaces `\n`, `\t` and an escaped character in a text without groups.
local function plain(text: string): string
  return (text:gsub("\\(.)", function(one: string): string
    return if one == "n" then "\n" elseif one == "t" then "\t" else one end
  end))
end

--- Reads one end of an address at `at`. Returns nil and `at` if there is none.
local function point(words: string, at: integer): (Point | false, integer) | (nil, Failure)
  local digits = words:match("^%d+", at)
  if digits ~= nil then
    return { kind = "line", line = math.tointeger(tonumber(digits)) or 0 }, at + #digits
  end
  local characters = words:match("^#(%d+)", at)
  if characters ~= nil then
    return { kind = "character", line = math.tointeger(tonumber(characters)) or 0 }, at + 1 + #characters
  end
  local one = words:sub(at, at)
  if one == "$" then return { kind = "end", line = 0 }, at + 1 end
  if one == "." then return { kind = "dot", line = 0 }, at + 1 end
  if one == "/" then
    local source, after = delimited(words, at + 1, "/")
    local pattern, why = compiled(source)
    if pattern == nil then return nil, why end
    return { kind = "next", line = 0, pattern = pattern }, after
  end
  return false, at
end

--- Reads the command at `at`. `nested` is true inside another command.
local function command(words: string, at: integer, nested: boolean): (Command) | (nil, Failure)
  local start = words:find("%S", at) or (#words + 1)
  local name = words:sub(start, start)
  if name == "|" or name == "<" or name == ">" then
    if nested then
      return nil, Failure.new("Edit: `" .. name .. "` cannot follow x, y, g or v")
    end
    return { name = name, text = words:sub(start), count = 1, all = false }
  end
  if name == "d" then
    if words:find("%S", start + 1) ~= nil then
      return nil, Failure.new("Edit: `d` takes no text")
    end
    return { name = name, text = "", count = 1, all = false }
  end
  if name:find("^[sciaxygv]$") == nil then
    return nil, Failure.new("Edit: there is no command `" .. words:sub(start) .. "`. Write one such as s/old/new/g")
  end
  local digits = if name == "s" then words:match("^%d+", start + 1) or "" else "" end
  local open = start + 1 + #digits
  local mark = words:sub(open, open)
  if mark:find("^%p$") == nil or mark == "\\" then
    return nil, Failure.new("Edit: `" .. name .. "` needs a text such as " .. name .. "/text/")
  end
  local first, after = delimited(words, open + 1, mark)
  if name == "c" or name == "i" or name == "a" then
    if words:find("%S", after) ~= nil then
      return nil, Failure.new("Edit: there is text after " .. words:sub(start, after - 1))
    end
    return { name = name, text = plain(first), count = 1, all = false }
  end
  local pattern, why = compiled(first)
  if pattern == nil then return nil, why end
  if name == "s" then
    if words:sub(after - 1, after - 1) ~= mark or after == open + 1 then
      return nil, Failure.new("Edit: `s` needs two texts, as in s/old/new/")
    end
    local second, rest = delimited(words, after, mark)
    local flags = words:sub(rest):gsub("%s", "")
    if flags ~= "" and flags ~= "g" then
      return nil, Failure.new("Edit: after s/old/new/ only `g` can follow, not `" .. flags .. "`")
    end
    return { name = name, pattern = pattern, text = second, count = math.max(math.tointeger(tonumber(digits)) or 1, 1), all = flags == "g" }
  end
  if words:find("%S", after) == nil then
    return nil, Failure.new("Edit: `" .. name .. "/regex/` needs a command after it, such as d")
  end
  local inner, unread = command(words, after, true)
  if inner == nil then return nil, unread end
  return { name = name, pattern = pattern, text = "", count = 1, all = false, inner = inner }
end

--- Parses `words`, the text after [`Edit`].
local function parsed(words: string): (Parsed) | (nil, Failure)
  local at = words:find("%S") or 1
  local first, after = point(words, at)
  if first == nil then return nil, after end
  local left: Point? = if first == false then nil else first end
  local right: Point? = nil
  at = after
  if words:sub(at, at) == "," then
    local second, past = point(words, at + 1)
    if second == nil then return nil, past end
    left = left or { kind = "line", line = 0 }
    right = if second == false then { kind = "end", line = 0 } else second end
    at = past
  end
  if words:find("%S", at) == nil then
    if left == nil then return nil, Failure.new("Edit: write a command such as s/old/new/g") end
    return { first = left, last = right }
  end
  local its, why = command(words, at, false)
  if its == nil then return nil, why end
  return { first = left, last = right, command = its }
end

--- Returns the range of one end of an address.
local function range_of(text: string, one: Point, dot: Edit.Range): (Edit.Range) | (nil, Failure)
  if one.kind == "dot" then return dot end
  if one.kind == "end" then return { from = #text + 1, past = #text + 1 } end
  if one.kind == "next" then
    local pattern = assert(one.pattern)
    local first = pattern:find(text, dot.past)
    if first == nil then first = pattern:find(text) end
    if first == nil then
      return nil, Failure.new("Edit: there is no match for /" .. pattern.source .. "/")
    end
    return { from = first.start, past = first.stop + 1 }
  end
  if one.kind == "character" then
    local at = utf8.offset(text, one.line + 1)
    if at == nil then
      return nil, Failure.new("Edit: the text has no character " .. tostring(one.line))
    end
    return { from = at, past = at }
  end
  local from = 1
  for _ = 2, one.line do
    local stop = text:find("\n", from, true)
    if stop == nil or stop == #text then
      return nil, Failure.new("Edit: the text has no line " .. tostring(one.line))
    end
    from = stop + 1
  end
  if one.line == 0 then return { from = 1, past = 1 } end
  return { from = from, past = (text:find("\n", from, true) or #text) + 1 }
end

--- Returns the matches of `pattern` in the part `at` of `text`, with the range of each group.
local function matches(text: string, pattern: Regex.Pattern, at: Edit.Range): {{integer}}
  local out: mut {{integer}} = {}
  for start, stop, groups in pattern:spans(text:sub(at.from, at.past - 1)) do
    local one: mut {integer} = { at.from + start - 1, at.from + stop }
    for _, place in ipairs(groups or {}) do
      one[#one + 1] = if place == 0 then 0 else at.from + place - 1 end
    end
    out[#out + 1] = one
  end
  return out
end

--- Returns the replacement of a match: `&` is the whole match, and `\1` the first group.
local function replaced(text: string, with: string, match: {integer}): string
  local out: mut {string} = {}
  local at = 1
  while at <= #with do
    local one, two = with:sub(at, at), with:sub(at + 1, at + 1)
    if one == "&" then
      out[#out + 1] = text:sub(assert(match[1]), assert(match[2]) - 1)
      at = at + 1
    elseif one == "\\" and two ~= "" then
      local group = math.tointeger(tonumber(two:match("^[1-9]$") or ""))
      if group ~= nil then
        local from, to = match[2 * group + 1] or 0, match[2 * group + 2] or 0
        out[#out + 1] = if from > 0 then text:sub(from, to) else "" end
      else
        out[#out + 1] = plain(one .. two)
      end
      at = at + 2
    else
      out[#out + 1] = one
      at = at + 1
    end
  end
  return table.concat(out)
end

--- Adds the changes of `its` for the part `at` to `out`.
local function collect(text: string, its: Command, at: Edit.Range, out: mut {Edit.Change})
  local pattern = its.pattern
  if its.name == "d" or its.name == "c" then
    out[#out + 1] = { from = at.from, past = at.past, text = its.text }
  elseif its.name == "i" then
    out[#out + 1] = { from = at.from, past = at.from, text = its.text }
  elseif its.name == "a" then
    out[#out + 1] = { from = at.past, past = at.past, text = its.text }
  elseif pattern ~= nil and its.name == "s" then
    for n, one in ipairs(matches(text, pattern, at)) do
      if n == its.count or (its.all and n > its.count) then
        local change: Edit.Change = { from = assert(one[1]), past = assert(one[2]), text = replaced(text, its.text, one) }
        out[#out + 1] = change
      end
    end
  elseif pattern ~= nil and its.inner ~= nil then
    local inner = its.inner!
    if its.name == "x" then
      for _, one in ipairs(matches(text, pattern, at)) do
        collect(text, inner, { from = assert(one[1]), past = assert(one[2]) }, out)
      end
    elseif its.name == "y" then
      local from = at.from
      for _, one in ipairs(matches(text, pattern, at)) do
        collect(text, inner, { from = from, past = assert(one[1]) }, out)
        from = assert(one[2])
      end
      collect(text, inner, { from = from, past = at.past }, out)
    elseif (#matches(text, pattern, at) > 0) == (its.name == "g") then
      collect(text, inner, at, out)
    end
  end
end

--- Returns true if `words` are a command, or an address.
function Edit.is_command(words: string): boolean
  return parsed(words) ~= nil
end

--- Runs `words` on `text`. `dot` is the selection, or an empty range at the cursor.
function Edit.run(text: string, words: string, dot: Edit.Range): (Edit.Result) | (nil, Failure)
  local line, why = parsed(words)
  if line == nil then return nil, why end
  local its = line.command
  local at = dot
  if line.first ~= nil then
    local first, gone = range_of(text, line.first!, dot)
    if first == nil then return nil, gone end
    at = first
    if line.last ~= nil then
      local last, lost = range_of(text, line.last!, first)
      if last == nil then return nil, lost end
      if last.past < first.from then
        return nil, Failure.new("Edit: the address ends before it starts")
      end
      at = { from = first.from, past = last.past }
    end
  elseif dot.from == dot.past and its ~= nil and its.name:find("[ia<]") == nil then
    at = { from = 1, past = #text + 1 }
  end
  if its == nil then return { changes = {}, selects = at } end
  if its.name:find("[|<>]") ~= nil then return { changes = {}, line = its.text, at = at } end
  local out: mut {Edit.Change} = {}
  collect(text, its, at, out)
  if #out == 0 then return nil, Failure.new("Edit: there is no match") end
  return { changes = out }
end

--- Returns `text` with `changes`.
function Edit.apply(text: string, changes: {Edit.Change}): string
  local out: mut {string} = {}
  local at = 1
  for _, one in ipairs(changes) do
    out[#out + 1] = text:sub(at, one.from - 1)
    out[#out + 1] = one.text
    at = one.past
  end
  out[#out + 1] = text:sub(at)
  return table.concat(out)
end

return Edit
