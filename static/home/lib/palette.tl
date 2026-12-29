--- Finds what a person means with a few letters: the list below `Go` and `Do` in a tag.

local Fs = require("cosmic.fs")
local String = require("cosmic.string")

local record Palette
  --- One line of the list.
  record Item
    --- What the letters are compared with, and what the line shows.
    text: string
    --- The words at its right end, such as a key.
    note?: string
    --- What it does: a line for `control`, or an id of a window, or a name of a file.
    does: string
  end
end

--- Returns how well the lowercase `word` fits `text`, where 0 is best. Returns nil if it does not fit.
local function fit(word: string, text: string): number?
  local low = text:lower()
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

--- Returns the names of at most `most` files below `folder`, those of the upper folders first. Hidden ones are left out.
function Palette.files(folder: string, most: integer): {string}
  local out: mut {string} = {}
  local folders: mut {string} = { "" }
  local at = 1
  while at <= #folders and #out < most do
    local here = folders[at]!
    -- A folder that cannot be read has no files here.
    local names, _ = Fs.list(folder .. "/" .. here)
    for _, name in ipairs(names or {}) do
      if name:sub(1, 1) == "." or utf8.len(name) == nil or name:find("%c") ~= nil then continue end
      local there, _ = Fs.lstat(folder .. "/" .. here .. name)
      if there ~= nil and there.kind == "dir" then
        folders[#folders + 1] = here .. name .. "/"
      elseif #out < most then
        out[#out + 1] = here .. name
      end
    end
    at = at + 1
  end
  return out
end

return Palette
