--- A point in a text, with the words that it is about. The point is a number of bytes, and it is true only for the text of that moment. The words find the
--- place again in a text that has changed.
---
--- There are always words, also if a person only clicks: those are the word at the point, or else the nearest line with words.

local Lines = require("lib.lines")

local record Quote
  record Point
    --- The number of bytes before the point.
    offset: integer
    --- The line of the point, from 1.
    line?: integer
    --- The words that the point is about.
    quote: string
    --- A few words right before the quote and right after it, with the spaces between them.
    before: string
    after: string
    --- The rectangle of the quote on the screen, `x y width height`, for a mark that was drawn there.
    box?: {number}
  end
  --- What a program says of a point: the number of bytes before it, its line, its words, and those around them. Each of these can be missing.
  record Spot
    offset?: integer
    line?: integer
    quote?: string
    before?: string
    after?: string
    box?: {number}
  end
  --- The bytes from `from` to before `past`. If only the words around the quote are left, both are the place between them.
  record Found
    from: integer
    past: integer
  end
end

--- A letter or a digit. A byte above 127 is a part of a letter, but for the characters that [`words_of`] takes away.
local LETTER <const> = "[%w\128-\255]"
--- The maximum number of words on each side of a quote, and of the bytes in which they are looked for.
local WORDS <const>, NEAR <const> = 5, 200
--- The number of letters that must be the same beside a quote, so that it counts as the same place.
local SAME <const> = 3
--- The number of bytes that can stand where the quote was, beside those of the quote itself.
local GAP <const> = 40

--- Returns `at`, or the start of the character that has the byte `at` inside.
local function whole(body: string, at: integer): integer
  while at > 1 and (body:byte(at) or 0) // 64 == 2 do at = at - 1 end
  return at
end

--- Returns the number of bytes from `at` to the nearest of the bytes from `from` to `past`. The byte right after a word is still at the word.
local function distance(at: integer, from: integer, past: integer): integer
  return math.max(from - at, at - past, 0)
end

--- Returns the last words of `text`, and what follows them.
local function last_words(text: string): string
  local from, count = #text + 1, 0
  while count < WORDS do
    local head = text:sub(1, from - 1)
    local at = head:match("()" .. LETTER .. "+[^%w\128-\255]*$")
    if at == nil then break end
    from, count = math.tointeger(at) or 1, count + 1
  end
  return if count > 0 then text:sub(from) else text end
end

--- Returns the first words of `text`, and what is before them.
local function first_words(text: string): string
  local to = 0
  for _ = 1, WORDS do
    local _, last = text:find("^[^%w\128-\255]*" .. LETTER .. "+", to + 1)
    if last == nil then break end
    to = last
  end
  return if to > 0 then text:sub(1, to) else text end
end

--- Returns the point at the byte `at` of `body`, with the bytes from `from` to before `past` as its quote.
local function made(body: string, at: integer, from: integer, past: integer): Quote.Point
  local start = whole(body, math.max(1, from - NEAR))
  return {
    offset = at - 1, line = Lines.at(body, at), quote = body:sub(from, past - 1), before = last_words(body:sub(start, from - 1)),
    after = first_words(body:sub(past, whole(body, math.min(past + NEAR, #body + 1)) - 1)),
  }
end

--- Returns `text` with a space for each byte of a no-break space.
local function spaced(text: string): string
  return (text:gsub("\u{a0}", "  "))
end
--- Returns `text` with a space for each byte of the signs that are not ASCII, such as a dash or a quotation mark. Its words are where they were.
local function words_of(text: string): string
  return (text:gsub("\xC2[\x80-\xBF]", "  "):gsub("\xE2[\x80\x81][\x80-\xBF]", "   "))
end

--- Returns the bytes `from` to before `past` without the spaces at both ends, or nil if nothing is left.
local function trimmed(body: string, from: integer, past: integer): (integer?, integer?)
  local first = body:find("%S", from)
  if first == nil or first >= past then return nil, nil end
  while body:find("^%s", past - 1) ~= nil do past = past - 1 end
  return first, past
end

--- Returns the point after `offset` bytes of `body`. With `past`, the quote is the text from there to before the byte `past`, as a person selected it.
--- Without `past`, or if that text has only spaces, the quote is the word at the point, or the nearest one in its line, or else the nearest line that is
--- not empty. Returns nil if `body` has only spaces.
function Quote.at(body: string, offset: integer, past?: integer): Quote.Point?
  local at = whole(body, math.max(1, math.min(offset, #body) + 1))
  local plain = spaced(body)
  if past ~= nil then
    local ends = math.min(past, #body + 1)
    while (body:byte(ends) or 0) // 64 == 2 do ends = ends + 1 end
    local first, last = trimmed(plain, at, ends)
    if first ~= nil and last ~= nil then return made(body, first, first, last) end
  end
  local start = at
  while start > 1 and body:byte(start - 1) ~= 10 do start = start - 1 end
  local ends = body:find("\n", at, true) or (#body + 1)
  local line = words_of(body:sub(start, ends - 1))
  local best, best_past, least = 0, 0, math.huge
  local from = 1
  while true do
    local first, last = line:find(LETTER .. "+", from)
    if first == nil or last == nil then break end
    local far = distance(at, start + first - 1, start + last)
    if far < least then best, best_past, least = start + first - 1, start + last, far end
    from = last + 1
  end
  if best > 0 then return made(body, at, best, best_past) end
  local first, last = trimmed(plain, start, ends)
  if first == nil then
    local before, after = at - 1, plain:find("%S", at)
    while before > 0 and plain:find("^%s", before) ~= nil do before = before - 1 end
    local near = if after ~= nil and (before == 0 or after - at < at - before) then after else before end
    if near == 0 then return nil end
    start = near
    while start > 1 and body:byte(start - 1) ~= 10 do start = start - 1 end
    first, last = trimmed(plain, start, body:find("\n", near, true) or (#body + 1))
  end
  return made(body, at, first!, last!)
end

--- The bytes of [`words_of`] that belong to a word.
local LETTERS <const>: mut {integer: boolean} = {}
for byte = 0, 255 do
  LETTERS[byte] = string.char(byte):find(LETTER) ~= nil
end

--- Returns the number of letters that `text` has in common with `letters`, going back from the byte `at` and from the end of `letters`, or going on from
--- `at` and from their start. The spaces and signs between them do not count.
local function common(text: string, at: integer, letters: string, back: boolean): integer
  local count, step = 0, if back then -1 else 1 end
  local from = if back then #letters else 1 end
  -- The words beside a quote are from so many bytes.
  for _ = 1, NEAR do
    local byte = text:byte(at)
    if byte == nil or at < 1 then break end
    if LETTERS[byte] == true then
      if byte ~= letters:byte(from + count * step) then break end
      count = count + 1
    end
    at = at + step
  end
  return count
end

--- Returns whether the bytes `from` to before `past` do not begin or end in the middle of a word of `text`, which is one of [`words_of`].
local function is_apart(text: string, from: integer, past: integer): boolean
  local function letter(at: integer): boolean
    return at > 0 and LETTERS[text:byte(at) or 0] == true
  end
  return not (letter(from) and letter(from - 1)) and not (letter(past - 1) and letter(past))
end

--- Returns the first byte of the place with `quote` that is most like the one between `before` and `after`, from the byte `first` of `body` on. A whole word
--- is better than a part of one, unless the words on both sides are the same, or `glued` says that the quote was a part of one. The second result is true
--- if the words beside it say that it is the same place. The third one is the number of places where the quote is not a part of a word.
local function most_like(body: string, quote: string, before: string, after: string, offset: integer, first: integer, glued: boolean): (integer?, boolean, integer)
  local near = math.min(offset, #body) + 1
  local best: integer? = nil
  local least = math.huge
  -- In most texts nothing has changed there, and this is fast.
  if before .. after ~= "" then
    local all = before .. quote .. after
    local at = body:find(all, math.max(1, first - #before), true)
    while at ~= nil do
      local from = at + #before
      local start = math.max(1, from - 3)
      local far = distance(near, from, from + #quote)
      if from >= first and far < least and (glued or is_apart(words_of(body:sub(start, from + #quote + 2)), from - start + 1, from - start + 1 + #quote)) then
        best, least = from, far
      end
      if from > near and best ~= nil then break end
      at = body:find(all, at + 1, true)
    end
    if best ~= nil then return best, true, 1 end
  end
  local text = words_of(body)
  local left_letters, right_letters = words_of(before):gsub("[^%w\128-\255]", ""), words_of(after):gsub("[^%w\128-\255]", "")
  local enough = math.max(1, math.min(SAME, math.max(#left_letters, #right_letters)))
  local most, best_whole, count = -1, false, 0
  local at = body:find(quote, first, true)
  while at ~= nil do
    local past = at + #quote
    -- If the quote is now a part of a longer word, the words beside that one count.
    local start, ends = at, past
    if not glued then
      if LETTERS[text:byte(at) or 0] == true then
        while start > 1 and LETTERS[text:byte(start - 1) or 0] == true do start = start - 1 end
      end
      if LETTERS[text:byte(past - 1) or 0] == true then
        while LETTERS[text:byte(ends) or 0] == true do ends = ends + 1 end
      end
    end
    local left, right = common(text, start - 1, left_letters, true), common(text, ends, right_letters, false)
    local apart, far = is_apart(text, at, past), distance(near, at, past)
    if apart then count = count + 1 end
    -- With the same words on both sides, it is the place, also if `cup` became `cups`.
    local good = apart or glued or (#left_letters > 0 and #right_letters > 0 and left >= math.min(SAME, #left_letters) and right >= math.min(SAME, #right_letters))
    local same = if good and math.max(left, right) >= enough then left + right else 0 end
    if best == nil or (good and not best_whole) or (good == best_whole and (same > most or (same == most and far < least))) then
      best, most, best_whole, least = at, same, good, far
    end
    at = body:find(quote, at + 1, true)
  end
  return best, most > 0, count
end

--- Returns the place between the words around the quote, where the quote was.
local function between(body: string, point: Quote.Point): Quote.Found?
  local before, after = (point.before:gsub("%s+$", "")), (point.after:gsub("^%s+", ""))
  if before:find(LETTER) == nil and after:find(LETTER) == nil then return nil end
  local best: integer? = nil
  local least = math.huge
  --- Takes the place at the byte `at`, unless it is in the middle of a word and the quote was not.
  local function take(at: integer)
    local split = at > 1 and body:find("^" .. LETTER, at - 1) ~= nil and body:find("^" .. LETTER, at) ~= nil
    if split and (before ~= point.before or after ~= point.after) then return end
    local far = distance(math.min(point.offset, #body) + 1, at, at)
    if far < least then best, least = at, far end
  end
  local from = 1
  while true do
    -- One side is empty at the start or at the end of a text.
    local first, last = body:find(if before ~= "" then before else after end, from, true)
    if first == nil or last == nil then break end
    if before == "" then
      take(first)
    elseif after == "" or body:sub(last + 1, last + #point.quote + GAP + #after):find(after, 1, true) ~= nil then
      take(last + 1)
    end
    from = first + 1
  end
  if best == nil then return nil end
  return { from = best!, past = best! }
end

--- Returns the place of `point` in `body`, which can have changed since. Of several places with the quote, it is the one with the most of the same words
--- beside it. A place with other words on both sides counts only if the quote is nowhere else. Returns nil if neither the quote nor the words around it
--- are there.
function Quote.find(body: string, point: Quote.Point): Quote.Found?
  local quote = point.quote
  if quote == "" then return nil end
  local all = words_of(point.before .. quote .. point.after)
  local glued = not is_apart(all, #point.before + 1, #point.before + #quote + 1)
  local best, sure, count = most_like(body, quote, point.before, point.after, point.offset, 1, glued)
  local alone = point.before:find(LETTER) == nil and point.after:find(LETTER) == nil
  if best ~= nil and (sure or (is_apart(words_of(body), best, best + #quote) and (count == 1 or alone))) then
    return { from = best, past = best + #quote }
  end
  return between(body, point)
end

--- Returns the point in `body` that `spot` means. The quote can be at several places. Then this is the one with the words `before` and `after`, or the
--- first one from the line `line` on, or the one that is nearest to `offset`, and rather a whole word than a part of one. A line without a quote is its
--- own quote. Returns nil if `body` does not have the quote, or if it has only spaces.
function Quote.from(body: string, spot: Quote.Spot): Quote.Point?
  local offset, quote = spot.offset, spot.quote
  local first = if spot.line ~= nil then Lines.start(body, spot.line!) else 1 end
  if quote == nil then
    if offset ~= nil then return Quote.at(body, offset) end
    return Quote.at(body, first - 1, body:find("\n", first, true) or (#body + 1))
  end
  local before, after = spot.before or "", spot.after or ""
  local best: integer? = nil
  if offset == nil and first > 1 then
    best = most_like(body, quote, before, after, first - 1, first, false)
  end
  if best == nil then
    best = most_like(body, quote, before, after, offset or (first - 1), 1, false)
  end
  if best == nil then return nil end
  return made(body, best, best, best + #quote)
end

return Quote
