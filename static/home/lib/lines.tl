--- Finds positions in a text: lines, bytes and UTF-16 units.

local record Lines
  --- A place on the page that a person names in a command.
  record Spot
    --- The number of a column.
    column?: integer
    --- The number of the window in its column.
    at?: integer
  end
  --- The distance of the tab stops in a text without columns.
  TAB: integer
end
Lines.TAB = 8

--- Returns the distance of the tab stops, in letters, at which the columns of `text` line up: a little more than the widest cell before a tab. It looks only
--- at the start of a long text. If half of the lines with a tab begin with one, the text is code, and keeps 8. Stops that are too far apart would break the
--- lines, so the distance is at most 40, and less for a text with many columns. It is a multiple of 4, so that few letters that a person types move the
--- columns. A letter of double width, as in Chinese, counts as one.
function Lines.tab(text: string): integer
  local head = text:sub(1, 16384)
  if head:find("\t", 1, true) == nil then return Lines.TAB end
  local widest, most, lines, code = 0, 1, 0, 0
  for line in head:gmatch("[^\n]*\t[^\n]*") do
    lines = lines + 1
    if line:sub(1, 1) == "\t" then code = code + 1 end
    local count = 0
    for cell in line:gmatch("([^\t]*)\t") do
      count = count + 1
      widest = math.max(widest, utf8.len(cell) or #cell)
    end
    most = math.max(most, count)
  end
  if widest < Lines.TAB or code * 2 >= lines then return Lines.TAB end
  return math.max(Lines.TAB, math.min(((widest + 5) // 4) * 4, 40, ((96 // most) // 4) * 4))
end

--- Returns the number of UTF-16 code units in the first `bytes` bytes of `text`. The page counts UTF-16 units, and a program counts bytes.
function Lines.units(text: string, bytes: integer): integer
  local _, most = text:sub(1, bytes):gsub("[\xF0-\xF7]", "")
  local _, rest = text:sub(1, bytes):gsub("[\128-\xBF]", "")
  return bytes - rest + most
end

--- Returns the byte position of the UTF-16 unit `units` in a text.
function Lines.byte(text: string, units: integer): integer
  if text:find("[\128-\255]") == nil then return math.min(units, #text) end
  -- First find the chunk of the text that contains the position, then the position in the chunk.
  local at, left = 0, units
  while at < #text do
    local its = Lines.units(text:sub(at + 1, at + 4096), 4096 - math.max(at + 4096 - #text, 0))
    if its >= left then break end
    at, left = at + 4096, left - its
  end
  local piece = text:sub(at + 1, at + 4096)
  local low, high = 0, #piece
  while low < high do
    local middle = (low + high) // 2
    if Lines.units(piece, middle) < left then low = middle + 1 else high = middle end
  end
  -- A character of several bytes counts at its first byte, so skip its remaining bytes.
  local past = math.min(at + low, #text)
  while (text:byte(past + 1) or 0) // 64 == 2 do
    past = past + 1
  end
  return past
end

--- Returns the line number of the byte `at` in `text`.
function Lines.at(text: string, at: integer): integer
  local _, breaks = text:sub(1, at - 1):gsub("\n", "")
  return breaks + 1
end

--- Returns the first byte of the line number `line`.
function Lines.start(text: string, line: integer): integer
  local at = 1
  for _ = 2, line do
    local _, past = text:find("\n", at, true)
    if past == nil then break end
    at = past + 1
  end
  return at
end

--- Returns the numbers of the lines from the byte `from` to the byte `to`, such as `3` or `3,5`.
function Lines.between(text: string, from: integer, to: integer): string
  local first, last = Lines.at(text, from), Lines.at(text, to)
  return tostring(first) .. (if last > first then "," .. tostring(last) else "" end)
end

--- Returns the address at the start of `text` that a program printed, such as `plan.md:8` for `plan.md:8:- a map`. A compiler adds a column after the
--- line. If `whole` is true, `text` is a whole line, and can also have the form `plan.md-8-text` of `grep`. `exists` tells whether a name is that of a
--- file. Returns nil if there is no address.
function Lines.address(text: string, exists: function(name: string): boolean, whole?: boolean): string?
  local found: string? = nil
  for past, sign, line, after in text:gmatch("()([:%-])(%d+)%f[%D]()") do
    local name, next_one = text:sub(1, past - 1), text:sub(after, after)
    local ends = if sign == ":" then next_one:find("[%w_]") == nil else whole == true and next_one == "-" end
    -- The longest name counts, because the name of one file can be the start of another.
    if ends and name ~= "" and exists(name) then found = name .. ":" .. line end
  end
  return found
end

--- Returns the line of the shell that runs `line`. If the line is only an `ls`, the output marks each folder with a slash. `ls` in a longer line
--- stays as it is, because another program can read its output.
function Lines.listing(line: string): string
  local words = (line .. " "):match("^%s*ls(%s.*)$")
  if words == nil or words:find("[|&;<>()`$#\n]") ~= nil then return line end
  -- `-F` also marks links and programs, and a name with such a mark opens nothing.
  return "set -o pipefail; ls -F" .. words .. " | sed 's/[*@]$//'"
end

--- Returns the absolute `path` without `.`, `..` and doubled slashes, as `cd` of the shell reads it. A link stays in it.
function Lines.path(path: string): string
  local out: mut {string} = {}
  for name in path:gmatch("[^/]+") do
    if name == ".." then
      out[#out] = nil
    elseif name ~= "." then
      out[#out + 1] = name
    end
  end
  return "/" .. table.concat(out, "/")
end

--- Splits a line such as `cd DIR && ls` or `cd DIR; ls` into the folder and the rest. Returns nil for any other line, and if only the shell can tell
--- the name of the folder or a tag cannot hold it.
function Lines.moved(line: string): (string, string) | (nil)
  local folder, rest = line:match("^%s*cd%s+([^%s&;|]+)%s*&&%s*(.+)$")
  if folder == nil then
    folder, rest = line:match("^%s*cd%s+([^%s&;|]+)%s*;%s*(.+)$")
  end
  if folder == nil or rest == nil then return nil end
  local bare = folder:match("^'([^~'-][^']*)'$") or folder:match('^"([^~"-][^"]*)"$') or folder
  if bare:find("^[-+]") ~= nil or bare:find("^~[^/]") ~= nil or bare:find("[$`*?%[%]{}<>()\\'\"!#=]") ~= nil then
    return nil
  end
  return bare, rest
end

--- Returns the place of the window with the letter `name` in its column: `a` is 1, `z` is 26, `aa` is 27. Returns nil if it is no such letter.
function Lines.place(name: string): integer?
  if name:find("^%l%l?$") == nil then return nil end
  local n = 0
  for i = 1, #name do
    n = n * 26 + name:byte(i)! - 96
  end
  return n
end

--- Returns the letter of the window at the place `n` of its column.
function Lines.letter(n: integer): string
  return (if n > 26 then Lines.letter((n - 1) // 26) else "" end) .. string.char(97 + (n - 1) % 26)
end

--- Returns the column and the place in it that `words` name, as in `3`, `b`, `3b` and `3 before b`. What is not there is nil.
function Lines.spot(words: string): Lines.Spot
  local n, name = words:match("^%s*(%d*)%s*(%l?%l?)%s*$")
  if n == nil then n, name = words:match("^%s*(%d*)%s*before%s+(%l%l?)%s*$") end
  local column = math.tointeger(tonumber(n or ""))
  local at = Lines.place(name or "")
  -- A line with something else in it has no meaning.
  if column == 0 or (n ~= nil and n ~= "" and column == nil) or (name ~= nil and name ~= "" and at == nil) then
    return {}
  end
  return { column = column, at = at }
end

--- The first words of lines that belong together.
local BLOCK <const>: {string: boolean} = { ["if"] = true, ["then"] = true, ["elif"] = true, ["else"] = true, fi = true, ["for"] = true, ["while"] = true,
  ["until"] = true, ["do"] = true, done = true, case = true, esac = true, ["function"] = true }

--- Returns one line of the shell that runs the lines of `text`: `a; b` if each line is a command of its own, or else `eval` and the text in quotes.
function Lines.joined(text: string): string
  local parts: mut {string} = {}
  for one in text:gmatch("[^\r\n]+") do
    local line = one:match("^%s*(.-)%s*$") or ""
    if line == "" or line:sub(1, 1) == "#" then continue end
    local _, single = line:gsub("'", "")
    local _, double = line:gsub('"', "")
    local _, code = line:gsub("`", "")
    local _, opened = line:gsub("%(", "")
    local _, closed = line:gsub("%)", "")
    if single % 2 + double % 2 + code % 2 ~= 0 or opened ~= closed or line:find("[#\\{}]") ~= nil or line:find("<<", 1, true) ~= nil or
        line:find("[|&;]$") ~= nil or line:find("^[|&;]") ~= nil or line:find("%(%)$") ~= nil or BLOCK[line:match("^%l+") or ""] == true then
      parts = {}
      break
    end
    parts[#parts + 1] = line
  end
  local whole = text:match("^%s*(.-)%s*$") or ""
  if #parts > 0 or whole:find("\n", 1, true) == nil then
    return if #parts > 0 then table.concat(parts, "; ") else whole end
  end
  return "eval $'" .. whole:gsub("\r", ""):gsub("[\\']", "\\%0"):gsub("\n", "\\n"):gsub("\t", "\\t") .. "'"
end

return Lines
