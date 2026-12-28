--- Corrects what speech recognition writes: names on the page, such as `parse_line` or `home.md`, and what the file `words` of the person says.
--- A change here is taken when the page loads again.

local String = require("cosmic.string")

local record Heard
  --- What is written for what is heard, by the letters and digits of that in small letters.
  type Names = {string: string}
end

--- Words that are said for a mark between the parts of a name.
local MARKS <const>: {string: boolean} = { dot = true, underscore = true, slash = true, dash = true, hyphen = true, point = true }
--- The most words of what is said that one name takes.
local LONGEST <const> = 8

local function key_of(text: string): string
  return (text:lower():gsub("[^%w\128-\255]", ""))
end

--- Adds the names in `text`, which are the words that no one types by accident: with a mark or a capital letter inside.
function Heard.add(names: mut {string: string}, text: string)
  for word in text:gmatch("[%w_][%w_%-./]*[%w_]") do
    if word:find("%a[_%-./]+%w") ~= nil or word:find("%l%u") ~= nil then
      local key = key_of(word)
      -- One that stands for two names stays the first one.
      if #key >= 4 and names[key] == nil then names[key] = word end
    end
  end
end

--- Adds the lines of the file `words`: what is heard, a colon, and what to write. A line without a colon is a word as it is to be written.
function Heard.own(names: mut {string: string}, text: string)
  for line in String.lines(text) do
    local bare = String.trim(line)
    if bare == "" or bare:sub(1, 1) == "#" then continue end
    local said, meant = bare:match("^(.-)%s*:%s+(.+)$")
    names[key_of(said or bare)] = meant or bare
  end
end

--- Writes the names in `text` as they are. `prose` is false for a line of the shell, which has no capital letter at its start and no full stop.
function Heard.mend(text: string, names: Heard.Names, prose: boolean): string
  --- Each word: its first byte, its last one, and what counts of it.
  local froms: mut {integer} = {}
  local lasts: mut {integer} = {}
  local keys: mut {string} = {}
  for from, word, past in text:gmatch("()([%w_\128-\255][%w_%-'\128-\255]*)()") do
    froms[#froms + 1], lasts[#lasts + 1] = from, past - 1
    keys[#keys + 1] = key_of(word)
  end
  local out: mut {string} = {}
  local at, n = 1, 1
  while n <= #froms do
    local found, last = "", n
    -- The longest name that begins here.
    local joined = ""
    for m = n, math.min(#froms, n + LONGEST - 1) do
      -- A name does not go on past the end of a sentence, but `home.md` may be heard with its point.
      if m > n and text:sub(lasts[m - 1]! + 1, froms[m]! - 1):find("[,;:!?]") ~= nil then break end
      if MARKS[keys[m]!] ~= true or m == n then joined = joined .. keys[m]! end
      local name = names[joined]
      if name ~= nil and MARKS[keys[m]!] ~= true then found, last = name, m end
    end
    if found ~= "" then
      out[#out + 1] = text:sub(at, froms[n]! - 1) .. found
      at = lasts[last]! + 1
    end
    n = last + 1
  end
  local said = table.concat(out) .. text:sub(at)
  if prose then return said end
  said = said:gsub("[.,?!]+%s*$", "")
  local first = said:match("^%u%l*%f[^%w]")
  if first ~= nil and names[key_of(first)] ~= first then
    said = said:sub(1, 1):lower() .. said:sub(2)
  end
  return said
end

return Heard
