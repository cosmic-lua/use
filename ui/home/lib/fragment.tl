--- Finds a selected text again after the text around it has changed. It uses the text fragments of Chrome's "Copy link to highlight"
--- (https://wicg.github.io/scroll-to-text-fragment/), and [`Fragment.make`] follows the steps that Chrome uses to make one:
---
---     home.md:9#:~:text=[before-,]first words[,last words][,-after]
---
--- A long text that occurs once needs no context. A short text, or a text that occurs again, gets three words of context on each side. One more word
--- is added on each side until the fragment is unique. A long text, or a text of several lines, is given by its first and last words.
---
--- Only letters and digits count, so a fragment matches both the Markdown source and the rendered text. `markdown` says that a text is Markdown, in
--- which link targets do not count.

local record Fragment
  --- A range of a text, by its first and last byte.
  record Place
    from: integer
    to: integer
  end
end

--- The limits that Chrome uses: the maximum number of letters in a text that is given in full, the minimum number of letters that needs no context,
--- and the number of context words to start with.
local WHOLE_MOST <const>, ALONE_LEAST <const>, WORDS_FIRST <const> = 300, 20, 3
local WORD <const> = "[%w\128-\255]+"

--- The parts of a fragment, as they are in the text.
local record Parts
  before: string
  first: string
  last: string
  after: string
end

--- Returns `text` with a space in place of each byte that does not count.
local function plain(text: string, markdown: boolean): string
  if not markdown then return text end
  return (text:gsub("%]%b()", function(link: string): string return "]" .. (" "):rep(#link - 1) end))
end

--- Returns the letters and digits of `text` without anything between them, in lower case.
local function letters(text: string): string return (text:gsub("[^%w\128-\255]", ""):lower()) end

--- Returns the byte position in `text` of its letter number `n`.
local function byte_at(text: string, n: integer): integer
  local seen = 0
  for from, word in text:gmatch("()(" .. WORD .. ")") do
    local first = math.tointeger(from) or 0
    local size = #tostring(word)
    if seen + size >= n then return first + n - seen - 1 end
    seen = seen + size
  end
  return #text
end

--- Returns up to `most` places in `bare` (the letters of a text) that match the parts. Each place is the index of its first and last letter.
local function places(bare: string, parts: Parts, most: integer): {{integer}}
  local before, first, last, after = letters(parts.before), letters(parts.first), letters(parts.last), letters(parts.after)
  local out: mut {{integer}} = {}
  if first == "" then return out end
  local from, to = bare:find(before .. first, 1, true)
  while from ~= nil and to ~= nil and #out < most do
    local ends = to
    local whole = true
    if last ~= "" then
      local _, last_end = bare:find(last .. after, to + 1, true)
      whole = last_end ~= nil
      if last_end ~= nil then ends = last_end - #after end
    elseif after ~= "" then
      whole = bare:sub(to + 1, to + #after) == after
    end
    if whole then out[#out + 1] = { from + #before, ends } end
    from, to = bare:find(before .. first, from + 1, true)
  end
  return out
end

--- Percent-encodes `text` for a fragment, including the characters that end a part or a link.
local function encoded(text: string): string
  return (text:gsub("%s+", " "):gsub("[^%w%._~!%*'\128-\255]", function(one: string): string
    return ("%%%02X"):format(one:byte()!)
  end))
end
local function decoded(text: string): string
  return (text:gsub("%%(%x%x)", function(hex: string): string
    return string.char(math.tointeger(tonumber(hex, 16)) or 32)
  end))
end

local function written(parts: Parts): string
  return "#:~:text=" .. (if parts.before ~= "" then encoded(parts.before) .. "-," else "" end) .. encoded(parts.first) ..
    (if parts.last ~= "" then "," .. encoded(parts.last) else "" end) .. (if parts.after ~= "" then ",-" .. encoded(parts.after) else "" end)
end

local function parsed(fragment: string): Parts
  local text = fragment:gsub("^#:~:text=", "")
  local before, rest = text:match("^([^,]*)%-,(.*)$")
  if rest ~= nil then text = rest end
  local head, after = text:match("^(.*),%-([^,]*)$")
  if head ~= nil then text = head end
  local first, last = text:match("^([^,]*),(.*)$")
  return { before = decoded(before or ""), first = decoded(first or text), last = decoded(last or ""), after = decoded(after or "") }
end

--- Returns the first `count` words of `text` with the characters between them.
local function first_words(text: string, count: integer): string
  local ends = 0
  local n = 0
  for past in text:gmatch(WORD .. "()") do
    n = n + 1
    if n > count then break end
    ends = (math.tointeger(past) or 1) - 1
  end
  return (text:sub(1, ends):gsub("^[^%w\128-\255]+", ""))
end
--- Returns the last `count` words of `text` with the characters between them.
local function last_words(text: string, count: integer): string
  local starts: mut {integer} = {}
  for from in text:gmatch("()" .. WORD) do
    starts[#starts + 1] = math.tointeger(from) or 1
  end
  if #starts == 0 then return "" end
  return (text:sub(starts[math.max(#starts - count + 1, 1)] or 1):gsub("[^%w\128-\255]+$", ""))
end

--- Returns the last line of `text` that contains a word.
local function last_line(text: string): string
  return text:match("([^\n]*[%w\128-\255][^\n]*)[^%w\128-\255]*$") or ""
end
local function first_line(text: string): string
  return text:match("^[^%w\128-\255]*([^\n]*)") or ""
end

--- Returns the fragment for the bytes `from` to `to` of `body`, extended to whole words. Returns "" if the range contains no letter or digit.
function Fragment.make(body: string, from: integer, to: integer, markdown: boolean): string
  local text = plain(body, markdown)
  while from > 1 and text:find("^[%w\128-\255][%w\128-\255]", from - 1) ~= nil do
    from = from - 1
  end
  while text:find("^[%w\128-\255][%w\128-\255]", to) ~= nil do to = to + 1 end
  local chosen = text:sub(from, to):gsub("^[^%w\128-\255]+", ""):gsub("[^%w\128-\255]+$", "")
  if chosen == "" then return "" end
  local bare = letters(text)
  local first_letter = #letters(text:sub(1, from - 1)) + 1
  local last_letter = first_letter + #letters(chosen) - 1
  -- Returns true if the parts match this place and no other. A range ends at the nearest match after its first words.
  local function alone(one: Parts): boolean
    local found = places(bare, one, 2)
    local place = found[1]
    return #found == 1 and place ~= nil and place[1] == first_letter and place[2] == last_letter
  end
  local before, after = last_line(text:sub(math.max(1, from - 2000), from - 1)), first_line(text:sub(to + 1, to + 2000))
  local whole = #chosen <= WHOLE_MOST and not chosen:find("\n", 1, true)
  local parts: Parts = { before = "", first = chosen, last = "", after = "" }
  if whole and #chosen >= ALONE_LEAST and alone(parts) then
    return written(parts)
  end
  local head, tail = first_line(chosen), last_line(chosen)
  local old = ""
  for round = 0, 200 do
    local words = WORDS_FIRST + round
    local context = whole or round > 0 or #head + #tail < ALONE_LEAST
    local first, last = chosen, ""
    if not whole then
      first, last = first_words(head, words), last_words(tail, words)
      -- The first and the last words must not overlap.
      if not chosen:find("\n", 1, true) then
        local _, count = chosen:gsub(WORD, "")
        first, last = first_words(chosen, math.min(words, count - 1)), last_words(chosen, math.min(words, math.max(count - words, 1)))
      end
    end
    parts = { before = if context then last_words(before, words) else "" end, first = first, last = last, after = if context then first_words(after, words) else "" end }
    local now = written(parts)
    if alone(parts) or now == old then return now end
    old = now
  end
  return written(parts)
end

--- Returns the range of `body` that `fragment` matches. If several places match, it returns the one nearest to byte `near`. If the words changed, it
--- returns the part that remains, or nil if too little remains.
function Fragment.find(body: string, fragment: string, near: integer, markdown: boolean): Fragment.Place?
  local text = plain(body, markdown)
  local bare, parts = letters(text), parsed(fragment)
  local near_letter = #letters(text:sub(1, near - 1)) + 1
  local function nearest(one: Parts): Fragment.Place?
    local best: {integer}? = nil
    for _, place in ipairs(places(bare, one, 10000)) do
      if best == nil or math.abs((place[1] or 0) - near_letter) < math.abs((best[1] or 0) - near_letter) then
        best = place
      end
    end
    if best == nil then return nil end
    return { from = byte_at(text, best[1] or 1), to = byte_at(text, best[2] or 1) }
  end
  local exact = nearest(parts)
  if exact ~= nil then return exact end
  -- The context on one or both sides can have changed.
  local long = #letters(parts.first) >= ALONE_LEAST
  for _, one in ipairs({
      { before = parts.before, first = parts.first, last = parts.last, after = "" }, { before = "", first = parts.first, last = parts.last, after = parts.after },
  }) do
    local less: Parts = one
    if less.before ~= "" or less.after ~= "" or long or less.last ~= "" then
      local found = nearest(less)
      if found ~= nil then return found end
    end
  end
  -- Look for the line that contains the most of its words, and require at least half of them.
  local wanted: mut {string: boolean} = {}
  local count = 0
  for word in (parts.first .. " " .. parts.last):lower():gmatch(WORD) do
    if wanted[word] == nil then
      wanted[word] = true
      count = count + 1
    end
  end
  local best_from, best_to, most = 0, 0, 0
  local at = 1
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local seen: mut {string: boolean} = {}
    local has = 0
    for word in line:lower():gmatch(WORD) do
      if wanted[word] == true and seen[word] == nil then
        seen[word] = true
        has = has + 1
      end
    end
    if has > most or (has == most and has > 0 and math.abs(at - near) < math.abs(best_from - near)) then
      best_from, best_to, most = at, at + #line - 1, has
    end
    at = at + #line + 1
  end
  if count < 2 or most * 2 < count then return nil end
  return { from = best_from, to = best_to }
end

return Fragment
