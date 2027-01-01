--- Finds what a person means with a few letters: the list below `Go` and `Do` in a tag.

local Fs = require("cosmic.fs")
local Own = require("lib.own")
local String = require("cosmic.string")
local Able = require("lib.able")
local Words = require("lib.words")

local record Palette
  --- One line of the list.
  record Item
    --- What the letters are compared with, and what the line shows.
    text: string
    --- The words at its right end, such as a key.
    note?: string
    --- What it does: a line for `control`, or an id of a window, or a name of a file.
    does: string
    --- The id of the window, the column or the page that has this command in its tag.
    on?: string
  end
  --- A tag, and the commands in it that have something to do now.
  record Near
    id: string
    words: {string}
  end
  --- The list that the person sees now.
  record Going
    --- The id of the window of the tag, or `page`.
    id: string
    --- `Go` or `Do`.
    word: string
    --- All that can be chosen, what the page shows of it, and the number of the chosen one.
    items: {Palette.Item}
    mut shown: {Palette.Item}
    mut at: integer
    --- What the person typed after the word.
    mut query: string
  end
end

--- Returns how well the lowercase `word` fits `text`, where 0 is best. Returns nil if it does not fit.
local function fit(word: string, text: string): number?
  local low = text:lower()
  if low == word then return -1 end
  local base = low:match("([^/]+)/?$") or low
  -- The start of the name, the start of a word in it, inside the name, and inside the path.
  if String.starts_with(base, word) then return if #base == #word then 0 else 1 end end
  local at = base:find(word, 1, true)
  if at ~= nil then return if base:sub(at - 1, at - 1):find("%w") == nil then 2 else 3 end end
  if low:find(word, 1, true) ~= nil then return 4 end
  -- Else its letters, in the same order. The nearer they are, the better.
  local from, first = 1, 0
  for letter in word:gmatch(utf8.charpattern) do
    local there = low:find(letter, from, true)
    if there == nil then return nil end
    if first == 0 then first = there end
    from = there + #letter
  end
  return 5 + (from - first - #word) / 100
end

--- Returns at most `most` of `items` that fit all words of `query`, the best first. Equal ones keep their order.
function Palette.best(query: string, items: {Palette.Item}, most: integer): {Palette.Item}
  local record Scored
    item: Palette.Item
    score: number
    n: integer
  end
  local all: mut {Scored} = {}
  for n, item in ipairs(items) do
    local score: number? = 0
    for word in query:lower():gmatch("%S+") do
      local one = fit(word, item.text)
      score = if one ~= nil and score ~= nil then score + one else nil end
    end
    -- In `show 1 w`, the last letter is the start of a word, although `Show` has one too.
    if score ~= nil and item.text:lower():find(String.trim(query:lower()), 1, true) ~= nil then
      score = score - 1
    end
    if score ~= nil then all[#all + 1] = { item = item, score = score, n = n } end
  end
  table.sort(all, function(a: Scored, b: Scored): boolean
    if a.score ~= b.score then return a.score < b.score end
    return a.n < b.n
  end)
  local out: mut {Palette.Item} = {}
  for n = 1, math.min(most, #all) do
    out[n] = all[n]!.item
  end
  return out
end

--- Returns the names of all files below `folder`, those of the upper folders first. Hidden ones are left out, and so are the originals below /use, which has
--- the same files.
function Palette.files(folder: string): {string}
  local out: mut {string} = {}
  local folders: mut {string} = { "" }
  local at = 1
  while at <= #folders do
    local here = folders[at]!
    -- A folder that cannot be read has no files here.
    local names, _ = Fs.list(folder .. "/" .. here)
    for _, name in ipairs(names or {}) do
      if name:sub(1, 1) == "." or folder .. "/" .. here .. name == Own.CAME .. "/original" or utf8.len(name) == nil or name:find("%c") ~= nil then
        continue
      end
      local there, _ = Fs.lstat(folder .. "/" .. here .. name)
      if there ~= nil and there.kind == "dir" then
        folders[#folders + 1] = here .. name .. "/"
      else
        out[#out + 1] = here .. name
      end
    end
    at = at + 1
  end
  return out
end

--- Returns the first sentence of what the program at `path` says about itself, or "".
local function about(path: string): string
  local text, _ = Fs.read(path)
  local first = (text or ""):match("^%-%-%- ([^\n]*)") or ""
  return first:match("^(.-)[.:]%s") or first:match("^(.-)[.:]?$") or ""
end

--- Returns the commands: those in the tags `near`, all words of the tags, the columns, and the programs `apps`, of which `path` returns the path. `keys`
--- has the line of each key.
function Palette.commands(near: {Palette.Near}, apps: {string}, path: function(name: string): string, keys: {string: string}, columns: integer): {Palette.Item}
  local key_of: mut {string: string} = {}
  for key, line in pairs(keys) do
    local shown = key:gsub(" $", "space"):gsub("%a+", function(one: string): string
      return one:sub(1, 1):upper() .. one:sub(2)
    end)
    -- The shortest of several keys, and else the first one.
    local was = key_of[line]
    if was == nil or #shown < #was or (#shown == #was and shown < was) then key_of[line] = shown end
  end
  local out: mut {Palette.Item} = {}
  local known: mut {string: boolean} = { Go = true, Do = true }
  local function add(line: string, name: string, on?: string)
    if Able.lacks(line) then return end
    known[line] = true
    local item: Palette.Item = { text = line, note = key_of[line] or (if name == "" then "" else about(path(name)) end), does = line, on = on }
    out[#out + 1] = item
  end
  for _, one in ipairs(near) do
    for _, word in ipairs(one.words) do
      if known[word] ~= true then add(word, word, one.id) end
    end
  end
  for _, word in ipairs(Words.ALL) do
    if word.takes ~= "must" and known[word.name] ~= true then add(word.name, word.name) end
  end
  for n = 1, columns do
    add("Column " .. tostring(n), "Column")
    add("Swap " .. tostring(n), "Swap")
  end
  -- The last one is a new column.
  for n = 1, columns + 1 do
    add("Move " .. tostring(n), "Move")
  end
  for n = 1, 3 do
    add("Show " .. tostring(n) .. (if n == 1 then " Column" else " Columns" end), "Show")
    add("Show " .. tostring(n) .. (if n == 1 then " Window" else " Windows" end), "Show")
  end
  -- What the person's own keys do.
  local lines: mut {string} = {}
  for line in pairs(key_of) do
    if known[line] ~= true and line:match("^Column %d+$") == nil then lines[#lines + 1] = line end
  end
  table.sort(lines)
  for _, line in ipairs(lines) do
    add(line, "")
  end
  for _, name in ipairs(apps) do
    -- Words such as `Column` need a number.
    if known[name] ~= true and name ~= "windows" and not Words.has(name) then add(name, name) end
  end
  return out
end

return Palette
