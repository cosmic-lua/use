--- Points in a text with their words (lib/quote.tl).

local Quote = require("lib.quote")
local Test = require("cosmic.test")

Test.policy{}

local PLAN <const> = "# Plan\n\nBring two cups and the beans.\n\n\nThen find the oven: it is hot.\n"

--- Returns the offset of `words` in `body`.
local function offset(body: string, words: string): integer
  return assert(body:find(words, 1, true)) - 1
end

local function test_a_click_has_the_word_there()
  -- At its start, inside it and right after it.
  for more = 0, 4 do
    local point = assert(Quote.at(PLAN, offset(PLAN, "cups") + more))
    assert(point.quote == "cups" and point.line == 3 and point.offset == offset(PLAN, "cups") + more, point.quote)
  end
  local point = assert(Quote.at(PLAN, offset(PLAN, "cups")))
  assert(point.before == "Plan\n\nBring two ", point.before)
  assert(point.after == " and the beans.\n\n\nThen find", point.after)
end

local function test_a_selection_is_the_quote_without_its_spaces()
  local from = offset(PLAN, " two cups ")
  local point = assert(Quote.at(PLAN, from, from + 11))
  assert(point.quote == "two cups" and point.offset == from + 1, point.quote)
end

local function test_a_line_without_words_has_the_nearest_text()
  -- The empty line below the beans, and the one above the oven.
  assert(assert(Quote.at(PLAN, offset(PLAN, "beans.") + 7)).quote == "Bring two cups and the beans.")
  assert(assert(Quote.at(PLAN, offset(PLAN, "Then") - 1)).quote == "Then find the oven: it is hot.")
  assert(assert(Quote.at(PLAN, #PLAN + 90)).quote == "Then find the oven: it is hot.")
  assert(assert(Quote.at("a\n---\nb", 3)).quote == "---")
  assert(Quote.at(" \n\n ", 1) == nil)
  assert(Quote.at("", 0) == nil)
end

local function test_a_character_of_several_bytes_stays_whole()
  local body = "Ein Stück Käse"
  for at = 0, #body do
    local point = assert(Quote.at(body, at))
    assert(utf8.len(point.quote) ~= nil and utf8.len(body:sub(1, point.offset)) ~= nil, tostring(at))
  end
end

--- Checks that the word `word` of `PLAN` is `now` in `body`; "" if only its place is known.
local function finds(body: string, word: string, now: string)
  local at = offset(PLAN, word)
  local found = assert(Quote.find(body, assert(Quote.at(PLAN, at, at + #word + 1))))
  assert(body:sub(found.from, found.past - 1) == now, body:sub(found.from, found.past - 1))
end

local function test_the_words_are_found_after_a_change()
  finds("New first line, two spoons\n" .. PLAN, "two cups", "two cups")
  -- The other `the` is not the one that the mark is on.
  local body = "Buy the bread.\n" .. PLAN:gsub("and the beans", "and all the beans")
  local at = offset(PLAN, "the oven")
  local found = assert(Quote.find(body, assert(Quote.at(PLAN, at, at + 4))))
  assert(body:sub(found.from, found.from + 7) == "the oven")
end

local function test_deleted_words_leave_their_place()
  local body = PLAN:gsub("two cups ", "")
  local at = offset(PLAN, "two cups")
  local found = assert(Quote.find(body, assert(Quote.at(PLAN, at, at + 9))))
  assert(found.from == found.past and body:sub(1, found.from - 1):find("Bring%s*$") ~= nil, body:sub(1, found.from - 1))
  finds(PLAN:gsub("two cups", "three mugs"), "two cups", "")
end

local function test_a_point_without_its_words_is_stale()
  local at = offset(PLAN, "cups")
  local point = assert(Quote.at(PLAN, at))
  assert(Quote.find("Another text, with cupsize and no plan", point) == nil)
  assert(Quote.find("", point) == nil)
  -- The word is there more than once, and nothing beside it is the same.
  assert(Quote.find("cups are here. Other cups there", point) == nil)
  assert(Quote.find("My cups.", point) ~= nil)
  -- The words are back.
  assert(assert(Quote.find(PLAN, point)).from == at + 1)
end

local function test_the_place_nearest_to_the_offset_is_chosen()
  local body = "cup cup cup cup"
  assert(assert(Quote.of(body, "cup", 9)).offset == 8)
  assert(assert(Quote.of(body, "cup")).offset == 0)
  assert(Quote.of(body, "tea") == nil)
  local point = assert(Quote.of(body, "cup", 8))
  assert(assert(Quote.find(body, point)).from == 9)
end
