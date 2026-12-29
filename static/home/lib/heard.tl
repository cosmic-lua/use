--- Corrects the output of speech recognition: names on the page, such as `parse_line` or `home.md`, and the entries of the person's file `words.tl`. A
--- change to this file applies after the page loads again.

local Data = require("lib.data")
local Shape = require("cosmic.shape")

local record Heard
  --- Maps what is heard, reduced to lower-case letters and digits, to what is written.
  type Names = {string: string}
  --- The words for each state of a speech, which a host reports as `hears STATE`. With `loud`, the wave of the sound says enough.
  STATES: {string: string}
end
Heard.STATES = { starting = "starting", listening = "listening", silent = "no sound", loud = "", writing = "writing" }

--- Spoken words that stand for a character between the parts of a name.
local MARKS <const>: {string: boolean} = { dot = true, underscore = true, slash = true, dash = true, hyphen = true, point = true }
--- The maximum number of spoken words that one name matches.
local LONGEST <const> = 8

local function key_of(text: string): string
  return (text:lower():gsub("[^%w\128-\255]", ""))
end

--- Adds the names in `text`: the words that contain a separator or a capital letter inside.
function Heard.add(names: mut {string: string}, text: string)
  for word in text:gmatch("[%w_][%w_%-./]*[%w_]") do
    if word:find("%a[_%-./]+%w") ~= nil or word:find("%l%u") ~= nil then
      local key = key_of(word)
      -- If two names have the same key, the first one stays.
      if #key >= 4 and names[key] == nil then names[key] = word end
    end
  end
end

--- Adds the entries of the file `words.tl` with the content `text`. Returns the errors in it. If there is one, no entry counts.
function Heard.own(names: mut {string: string}, text: string): {string}
  local file = Data.file("words.tl", text, Shape.map(Shape.string))
  if #file.faults > 0 then return file:sorted() end
  for _, said in ipairs(file:names()) do
    local meant = file.values[said]
    if meant is string then names[key_of(said)] = meant end
  end
  return {}
end

--- Replaces the spoken names in `text` with their written form. If `prose` is false, `text` is a line of the shell, and the capital letter at its
--- start and the period at its end are removed.
function Heard.mend(text: string, names: Heard.Names, prose: boolean): string
  --- For each word: its first byte, its last byte, and its key.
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
    -- Look for the longest name that starts at this word.
    local joined = ""
    for m = n, math.min(#froms, n + LONGEST - 1) do
      -- A name does not cross the end of a clause. A period is allowed, because `home.md` can be heard with one.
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
