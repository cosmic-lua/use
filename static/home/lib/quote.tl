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
  --- The bytes from `from` to before `past`. If only the words around the quote are left, both are the place between them.
  record Found
    from: integer
    past: integer
  end
end

--- A letter or a digit. A byte above 127 is a part of a letter.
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
  local at = whole(body, math.max(1, math.min(offset + 1, #body + 1)))
  if past ~= nil then
    local first, last = trimmed(body, at, math.min(past, #body + 1))
    if first ~= nil and last ~= nil then return made(body, first, first, last) end
  end
  local start = at
  while start > 1 and body:byte(start - 1) ~= 10 do start = start - 1 end
  local ends = body:find("\n", at, true) or (#body + 1)
  local best, best_past, least = 0, 0, math.huge
  local from = start
  while true do
    local first, last = body:find(LETTER .. "+", from)
    if first == nil or last == nil or first >= ends then break end
    local far = if at < first then first - at elseif at > last + 1 then at - last - 1 else 0 end
    -- Between two words, the point is at the second one.
    if far <= least then best, best_past, least = first, last + 1, far end
    from = last + 1
  end
  if best > 0 then return made(body, at, best, best_past) end
  local first, last = trimmed(body, start, ends)
  if first == nil then
    local before, after = at - 1, body:find("%S", at)
    while before > 0 and body:find("^%s", before) ~= nil do before = before - 1 end
    local near = if after ~= nil and (before == 0 or after - at < at - before) then after else before end
    if near == 0 then return nil end
    start = near
    while start > 1 and body:byte(start - 1) ~= 10 do start = start - 1 end
    first, last = trimmed(body, start, body:find("\n", near, true) or (#body + 1))
  end
  return made(body, at, first!, last!)
end

--- Returns the point at the words `quote` of `body`: the place nearest to `offset`, or the first one. Returns nil if `body` does not have them.
function Quote.of(body: string, quote: string, offset?: integer): Quote.Point?
  local near = (offset or 0) + 1
  local best: integer? = nil
  local at = body:find(quote, 1, true)
  while at ~= nil do
    if best ~= nil and at - near >= math.abs(near - best) then break end
    if best == nil or math.abs(at - near) < math.abs(best - near) then best = at end
    at = body:find(quote, at + 1, true)
  end
  return if best ~= nil then made(body, best, best, best + #quote) else nil end
end

--- Returns the number of letters that `a` and `b` have in common at their end, or at their start if `forward` is true.
local function common(a: string, b: string, forward: boolean): integer
  local count = 0
  for i = 1, math.min(#a, #b) do
    local x = if forward then a:sub(i, i) else a:sub(-i, -i) end
    if x ~= (if forward then b:sub(i, i) else b:sub(-i, -i) end) then break end
    if x:find(LETTER) ~= nil then count = count + 1 end
  end
  return count
end

--- Returns the place between the words around the quote, where the quote was.
local function between(body: string, point: Quote.Point): Quote.Found?
  local before, after = (point.before:gsub("%s+$", "")), (point.after:gsub("^%s+", ""))
  if before:find(LETTER) == nil and after:find(LETTER) == nil then return nil end
  local best: integer? = nil
  local function take(at: integer)
    if best == nil or math.abs(at - 1 - point.offset) < math.abs(best! - 1 - point.offset) then
      best = at
    end
  end
  local from = 1
  while true do
    -- One side is empty at the start or at the end of a text.
    local first, last = body:find(if before ~= "" then before else after end, from, true)
    if first == nil or last == nil then break end
    if before == "" then
      take(first)
    elseif after == "" then
      take(last + 1)
    else
      local next_one = body:sub(last + 1, last + #point.quote + GAP + #after):find(after, 1, true)
      if next_one ~= nil then take(last + 1) end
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
  local _, left_letters = point.before:gsub(LETTER, "")
  local _, right_letters = point.after:gsub(LETTER, "")
  local enough = math.min(SAME, math.max(left_letters, right_letters))
  local best, most, count = 0, -1, 0
  local at = body:find(quote, 1, true)
  while at ~= nil do
    local past = at + #quote
    local left = common(body:sub(math.max(1, at - #point.before), at - 1), point.before, false)
    local right = common(body:sub(past, past + #point.after - 1), point.after, true)
    -- Without the words beside it, `cup` is not the start of `cups`.
    local apart = (quote:find("^" .. LETTER) == nil or at == 1 or body:find("^" .. LETTER, at - 1) == nil) and (quote:find(LETTER .. "$") == nil or body:find("^" .. LETTER, past) == nil)
    if apart or (math.max(left, right) >= enough and enough > 0) then
      count = count + 1
      local same = left + right
      if same > most or (same == most and math.abs(at - 1 - point.offset) < math.abs(best - 1 - point.offset)) then
        best, most = at, same
      end
    end
    at = body:find(quote, at + 1, true)
  end
  if best > 0 and (count == 1 or most >= enough) then
    return { from = best, past = best + #quote }
  end
  return between(body, point)
end

return Quote
