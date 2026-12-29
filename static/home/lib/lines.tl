--- Finds positions in a text: lines, bytes and UTF-16 units.

local record Lines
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

--- Returns the lines of `text` as one line of the shell. Empty lines and comments are left out.
function Lines.joined(text: string): string
  local out = ""
  for one in text:gmatch("[^\r\n]+") do
    local line = one:match("^%s*(.-)%s*$") or ""
    if line == "" or line:sub(1, 1) == "#" then continue end
    -- After some words and signs the command goes on in the next line.
    local word = out:match("([%w_]+)$") or ""
    local on = out:find("[|&;({]$") ~= nil or word == "do" or word == "then" or word == "else" or word == "in"
    if out:sub(-1) == "\\" then out, on = out:sub(1, -2):gsub("%s+$", ""), true end
    out = if out == "" then line else out .. (if on then " " else "; " end) .. line end
  end
  return out
end

return Lines
