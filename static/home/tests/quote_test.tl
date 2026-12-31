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

--- Returns the offset at which `spot` is in `body`.
local function spotted(body: string, spot: Quote.Spot): integer
  return assert(Quote.from(body, spot)).offset
end

local function test_a_spot_chooses_among_equal_words()
  local body = "another cupboard\nthe cup and the cup\nthe end\n"
  assert(spotted(body, { quote = "cup" }) == 21, "a whole word is better than a part of one")
  assert(spotted(body, { quote = "the" }) == 17)
  assert(spotted(body, { quote = "the", line = 3 }) == 37)
  assert(spotted(body, { quote = "the", before = "and " }) == 29)
  assert(spotted(body, { quote = "cup", offset = 40 }) == 33)
  -- A part of a word, and a line that is not right, are better than nothing.
  assert(spotted(body, { quote = "board" }) == 11 and spotted(body, { quote = "board", line = 3 }) == 11)
  assert(assert(Quote.from(body, { line = 2 })).quote == "the cup and the cup")
  assert(Quote.from(body, { quote = "tea" }) == nil)
end

local function test_a_text_that_did_not_change_has_each_point_where_it_was()
  for _, body in ipairs({ ("hello\n"):rep(30), ("a b a b "):rep(20), "one — two “yes” ä\u{a0}ö\n\n\u{a0}\nend", PLAN }) do
    for at = 0, #body do
      local point = assert(Quote.at(body, at))
      local found = assert(Quote.find(body, point))
      assert(body:sub(found.from, found.past - 1) == point.quote)
      -- A click in or right after a word has that word.
      if at > 0 and body:find("^%w", at) ~= nil then
        assert(found.from <= at + 1 and at < found.past, ("%d: %d to %d"):format(at, found.from, found.past))
      end
    end
  end
end

local function test_a_dash_is_not_a_word()
  assert(assert(Quote.at("one — two", 4)).quote == "one")
  assert(assert(Quote.at("words\n\n\u{a0}\n\nmore", 7)).quote == "words")
  assert(assert(Quote.at("aé b", 0, 3)).quote == "aé")
end

local function test_a_few_equal_letters_are_not_the_same_place()
  assert(Quote.find("Buyers beware of this", assert(Quote.at("Buy milk", 4))) == nil)
  assert(assert(Quote.find("Buy ", assert(Quote.at("Buy milk", 4)))).from == 4)
end

local function test_the_words_around_a_quote_can_be_written_as_a_person_says_them()
  local body = "a cup and the cup of tea"
  assert(spotted(body, { quote = "cup", before = "and the" }) == 14)
  assert(spotted(body, { quote = "cup", after = "of tea" }) == 14)
  assert(spotted("the cupboard, the cup", { quote = "cup", before = "the " }) == 18)
  assert(spotted("a cupboard—“cup”", { quote = "cup" }) == 16)
  assert(spotted("x\ncup y\nx\ncup y", { quote = "cup", line = 2, before = "x\n" }) == 2)
  assert(spotted(body, { quote = "cup", offset = math.maxinteger }) == 14)
end

local function test_a_whole_word_is_not_found_in_a_longer_one()
  assert(Quote.find("Others say “nobody came”", assert(Quote.at("He said “no” then", 11))) == nil)
  local body = "Look at the cupboard. A cup was here"
  assert(assert(Quote.find(body, assert(Quote.at("Look at the cup now", 12)))).from == 25)
  assert(assert(Quote.find("my—cup, new", assert(Quote.at("tea cup here", 4)))).from == 6)
  -- With the same words on both sides, it is the same place.
  local plural = "Please bring one cups to the big table. Then buy a cup"
  assert(assert(Quote.find(plural, assert(Quote.at("Please bring one cup to the big table. Then buy a cup", 18)))).from == 18)
  local ruled = "Kitchen\n" .. ("-"):rep(80) .. "\ncup is here now ok yes. Garden cup was lost"
  assert(assert(Quote.find((ruled:gsub("is here", "stands there")), assert(Quote.at(ruled, 90)))).from == 90)
  -- A part of a word that was selected is found in that word.
  assert(assert(Quote.find("One cup. The cupboards", assert(Quote.at("The cupboards", 4, 8)))).from == 14)
end
