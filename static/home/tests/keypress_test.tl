--- What the keys Run, Now and Comment do in each state of a window (lib/keypress.tl).

local Keypress = require("lib.keypress")
local Test = require("cosmic.test")

Test.policy{ timeout = 60 }

--- Checks what `what` does in a state: words for each field that is true.
local function is(what: string, words: string, wanted: string): boolean
  local function has(name: string): boolean
    return (" " .. words .. " "):find(" " .. name .. " ", 1, true) ~= nil
  end
  local act = Keypress.of(what, { here = has("here"), asking = has("asking"), words = has("words"), selected = has("selected"), shown = has("shown"), sends = has("sends"), free = has("free"), rendered = has("rendered"), console = has("console") })
  return tostring(act) == wanted or error(what .. " with " .. words .. " is " .. tostring(act), 2)
end

local function test_a_selection_runs_unless_its_text_can_only_be_sent()
  assert(is("Run", "", "run"))
  assert(is("Run", "selected", "run"))
  assert(is("Run", "selected rendered", "run"))
  assert(is("Run", "selected sends", "run"))
  assert(is("Run", "selected sends free", "send"))
  assert(is("Run", "sends", "send"))
  assert(is("Now", "selected", "now"))
  -- There is no line at the cursor.
  assert(is("Run", "rendered", "nil"))
  assert(is("Run", "here", "nil"))
  assert(is("Run", "here selected", "nil"))
end

local function test_the_words_of_a_comment_come_first()
  for _, what in ipairs({ "Run", "Now", "Comment" }) do
    assert(is(what, "here asking words selected", "comment"))
  end
  assert(is("Run", "here asking selected", "run"))
  assert(is("Comment", "selected", "comment"))
  -- Without a selection, or after a comment was shown, it shows the next one.
  assert(is("Comment", "", "answer"))
  assert(is("Comment", "selected shown", "answer"))
end

local function test_a_console_takes_the_line_at_the_cursor()
  assert(is("Run", "console", "enter"))
  assert(is("Run", "console selected", "run"))
  assert(is("Run", "console rendered", "nil"))
  assert(is("Run", "console here sends", "send"))
end
