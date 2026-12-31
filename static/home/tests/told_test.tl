--- The text of a window from the log of a conversation (lib/told.tl).

local Told = require("lib.told")

local function test_the_log_as_text()
  local told = Told.new()
  local function shows(lines: {string}, want: string)
    for _, line in ipairs(lines) do
      told:take(line)
    end
    assert(told:text() == want, told:text())
  end
  shows({ '{"line":1,"kind":"ask","text":"What is\\nhere?"}' }, "> What is\n> here?")
  assert(told.works)
  shows({ '{"kind":"reply","text":"Let me "}', '{"kind":"reply","text":"look."}' }, "> What is\n> here?\n\nLet me look.")
  -- The steps between two texts are one block.
  shows({
    '{"kind":"call","id":"c1","name":"run","input":{"line":"ls"}}', '{"kind":"result","id":"c1","text":"two\\nfiles","is_error":false}',
    '{"kind":"reply","text":"\\n"}',
    '{"kind":"call","id":"c2","name":"run","input":"rm"}', '{"kind":"question","id":"c2","name":"run","input":"rm"}',
  }, '> What is\n> here?\n\nLet me look.\n\n```steps\nran run {"line":"ls"}\nran run "rm"\n```\n\n**May the agent do this?** `` run "rm" ``\n\n[Allow](<!allow c2>) [Deny](<!deny c2>)')
  local before = '> What is\n> here?\n\nLet me look.\n\n```steps\nran run {"line":"ls"}\nran run "rm"\n'
  shows({ '{"kind":"decision","id":"c2","allowed":false}' }, before .. "```")
  shows({ '{"kind":"result","id":"c2","text":"not now\\nor later","is_error":true}', '{"kind":"usage","model":"tiny"}', '{"kind":"reply","text":"No."}' }, before .. "failed: not now\n```\n\nNo.")
  before = told:text()
  shows({ '{"kind":"end","why":"stopped"}' }, before .. "\n\n*stopped*")
  assert(not told.works and told.why == "stopped")
  shows({ '{"kind":"ask","text":"Again"}', '{"kind":"end"}' }, before .. "\n\n*stopped*\n\n> Again")
  assert(not told.works and told.why == nil)
end

--- The time of an answer is that of its first line, and does not change.
local function test_the_times()
  local told = Told.new()
  told:take('{"at":"2026-12-31T19:29:37.123Z","kind":"ask","text":"foo"}')
  told:take('{"at":"2026-12-31T19:29:38.001Z","kind":"reply","text":"You "}')
  local early = told:text()
  assert(early == "2026-12-31T19:29:37Z\n\n> foo\n\n2026-12-31T19:29:38Z\n\nYou", early)
  told:take('{"at":"2026-12-31T19:29:39.001Z","kind":"reply","text":"said"}')
  told:take('{"at":"2026-12-31T19:29:40.001Z","kind":"call","name":"run","id":"c1"}')
  told:take('{"at":"2026-12-31T19:29:41.001Z","kind":"end"}')
  assert(told:text() == early .. " said\n\n```steps\nran run \n```", told:text())
end
