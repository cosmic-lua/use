--- What the words in the bar of a tag are for (lib/line.tl): which line returns, and when a search begins and ends.

local Line = require("lib.line")
local Test = require("cosmic.test")

Test.policy{ timeout = 60 }

--- Types the lines one after the other, and returns what the last one means and the line that returns.
local function typed(line: Line.Line, was: string, lines: {string}): string
  local change, last: string?, string = nil, was
  for _, now in ipairs(lines) do
    change = line:typed(last, now, false)
    last = now
  end
  return (change or "") .. "|" .. line.kept
end

local function test_a_search_keeps_the_line_that_it_replaces()
  local line = Line.new("make test")
  assert(typed(line, "make test", { "L", "Lo", "Loo", "Look", "Look " }) == "begin|make test")
  -- The search waits for the place from which it goes.
  assert(typed(line, "Look ", { "Look a" }) == "|make test")
  line:look("Look a", 0)
  assert(typed(line, "Look a", { "Look ab" }) == "search|make test")
  assert(line:back() == "make test")
  -- Also when the person deletes the line first, or types another one before.
  assert(typed(Line.new("make"), "make", { "mak", "ma", "m", "", "L", "Look " }) == "begin|make")
  assert(typed(Line.new(""), "", { "l", "ls", "Look " }) == "begin|ls")
  -- Other words in its place end it, and are the new line.
  assert(typed(line, "make test", { "Look a", "ls" }) == "end|ls" and line.how == nil)
  -- A line that begins with the same letters is no search.
  assert(typed(Line.new(""), "", { "Looking " }) == "|Looking")
  -- In the tag of an agent, the words are a message.
  assert(Line.new(""):typed("Look", "Look ", true) == nil)
end

local function test_words_for_the_text_keep_the_line()
  local line = Line.new("make")
  line:ask("make", false)
  assert(line:typed("", "Look at", false) == nil and line:leave("Look at") == nil and line.how == "words")
  -- A search after them returns to the same line.
  line:look("Look at", 4)
  assert(line:leave("") == nil and line:back() == "make" and line.how == nil)
  line:ask("make", true, "c1")
  line:ask("", false)
  assert(line.comment and line.answers == "c1" and line:leave("") == "make" and line.how == nil)
  line:ask("make", false)
  assert(not line.comment and line.answers == nil)
end
