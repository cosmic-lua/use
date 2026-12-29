--- What the words in the bar of a tag are for (lib/line.tl): which line returns, and when a search begins and ends.

local Line = require("lib.line")
local Test = require("cosmic.test")

Test.policy{ timeout = 60 }

--- Types the lines one after the other, and returns what the last one means and the line that returns.
local function typed(line: Line.Line, lines: {string}): string
  local change: string? = nil
  for _, now in ipairs(lines) do
    change = line:typed(now, false)
  end
  return (change or "") .. "|" .. line.kept
end

local function test_a_search_keeps_the_line_that_it_replaces()
  local line = Line.new("make test")
  assert(typed(line, { "L", "Lo", "Loo", "Look", "Look " }) == "begin|make test")
  -- The search waits for the place from which it goes.
  assert(typed(line, { "Look a" }) == "|make test")
  line:look("Look a", 0)
  assert(typed(line, { "Look ab" }) == "search|make test")
  assert(line:back() == "make test")
  assert(typed(Line.new(""), { "l", "ls", "Look " }) == "begin|ls")
  -- A line that the person has deleted does not return.
  assert(typed(Line.new("make"), { "ma", "", "L", "Look " }) == "begin|")
  -- Other words in its place end it, and are the new line.
  assert(typed(line, { "Look a", "ls" }) == "end|ls" and line.how == nil)
  -- A line that begins with the same letters is no search.
  assert(typed(Line.new(""), { "Looking " }) == "|Looking")
  -- In the tag of an agent, the words are a message.
  assert(Line.new(""):typed("Look ", true) == nil)
end

local function test_a_list_keeps_the_line_that_it_replaces()
  local line = Line.new("make")
  assert(typed(line, { "G", "Go", "Go " }) == "|make")
  line:list()
  -- Without its list, the word is still in the place of the line.
  assert(typed(line, { "Go x", "Go", "", "D" }) == "|make" and line.how == "list" and line:back() == "make")
  line:list()
  assert(typed(line, { "Go x", "foo", "", "Do " }) == "|" and line.how == nil)
end

local function test_words_for_the_text_keep_the_line()
  local line = Line.new("make")
  line:ask("make", false)
  assert(line:typed("Look at", false) == nil and line:leave("Look at") == nil and line.how == "words")
  -- A search after them returns to the same line.
  line:look("Look at", 4)
  assert(line:leave("") == nil and line:back() == "make" and line.how == nil)
  line:ask("make", true, "c1")
  line:ask("", false)
  assert(line.comment and line.answers == "c1" and line:leave("") == "make" and line.how == nil)
  line:ask("make", false)
  assert(not line.comment and line.answers == nil)
end
