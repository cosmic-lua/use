--- What programs report about their work (lib/state.tl), and the windows that show it.

local Desk = require("tests.desk")
local State = require("lib.state")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local function test_a_line_is_a_report()
  for line, wanted in pairs({
      ["works 40% Pushing image"] = "working 40%: Pushing image", ["works 100%"] = "working 100%", ["works 101% more"] = "working: 101% more",
      ["works 40%of it"] = "working: 40%of it", ["waits 5% Which one?\n"] = "blocked 5%: Which one?", ["done 100% of the tests pass"] = "done: 100% of the tests pass", ["failed a\n\tb\27[1m"] = "error: a b [1m",
      ["idle"] = "idle", ["workshop"] = "", ["*hi*"] = "", [""] = "", ["done \u{202e}abc\u{2066}"] = "done: abc", ["done \xff"] = "done: \u{fffd}",
  }) do
    local report = State.read(line)
    local got = if report ~= nil then State.words(report) else "" end
    assert(got == wanted, string.format("%q: %q", line, got))
  end
  local long = assert(State.read("done " .. ("é"):rep(2000)))
  assert(#long.msg! <= 2000 and utf8.len(long.msg!) ~= nil and long.msg!:find("…$") ~= nil)
end

--- A script that waits for a file before each step, so that the test sees each state.
local JOB <const> = [[
echo begins
status=/mnt/acme/$winid/status
echo 'works 40% Pushing <b>image</b>' > $status
while [ ! -e go1 ]; do sleep 0.02; done
echo 'waits Which one?' > $status
while [ ! -e go2 ]; do sleep 0.02; done
echo 'failed No room' > $status
while [ ! -e go3 ]; do sleep 0.02; done
echo idle > $status
while [ ! -e go4 ]; do sleep 0.02; done
echo done Pushed > $status
echo ends
]]

local function test_a_window_shows_what_its_program_reports()
  Desk.run(function(desk)
    desk:starts("sh job.sh", 3)
    desk:status("+sh", "working: 40% Pushing <b>image</b>")
    assert(desk:window("+sh").body == "begins\n", desk:picture())
    for i, says in ipairs({ "blocked: Which one?", "error: No room", "idle", "done: Pushed" }) do
      desk:put("go" .. tostring(i), "")
      desk:status("+sh", says)
    end
    -- The result stays when the program has ended, until the person has seen it.
    desk:over("+sh")
    assert(desk:window("+sh").body == "begins\nends\n", desk:picture())
    desk:status("+sh", "done: Pushed")
    desk:ctl("+sh", "seen")
    desk:status("+sh", "")
  end, { files = { ["job.sh"] = JOB } })
end

local function test_the_time_of_work_has_three_letters()
  local one = assert(State.read("works"))
  local began = assert(one.since)
  -- The time counts on through the reports of one work, and ends with it.
  assert(assert(State.read("works 5%", one)).since == began)
  for seconds, wanted in pairs({ [0] = "\u{a0}0s", [9] = "\u{a0}9s", [59] = "59s", [60] = "\u{a0}1m", [3599] = "59m", [7300] = "\u{a0}2h", [-5] = "\u{a0}0s" }) do
    local text, _ = State.worked(one, began + seconds * 1000000000)
    assert(text == wanted, tostring(text))
  end
  local _, left = State.worked(one, began + 61500000000)
  assert(left == 58500000000, tostring(left))
  local over, _ = State.worked(assert(State.read("done", one)), began)
  assert(over == nil)
end

local function test_a_tag_shows_how_long_its_program_works()
  Desk.run(function(desk)
    desk:starts("sh job.sh", 3)
    desk:status("+sh", "\u{a0}1s")
    desk:put("go1", "")
    desk:status("+sh", "blocked: Which one?")
    assert(desk:window("+sh").status == "", desk:picture())
  end, { files = { ["job.sh"] = JOB } })
end

--- A program in Teal writes to the same file, and prints nothing for it.
local function test_a_program_in_teal_reports()
  Desk.run(function(desk)
    desk:starts("Job", 3)
    desk:status("+Job", "working: 40% Pushing image")
    assert(desk:window("+Job").body == "begins\n", desk:picture())
    desk:put("go1", "")
    desk:status("+Job", "error: No room")
    desk:over("+Job")
    assert(desk:window("+Job").body == "begins\n", desk:picture())
  end, { files = { ["apps/Job/main.tl"] = [[
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local State = require("lib.state")
print("begins")
State.working("Pushing\nimage", 40)
while Fs.stat(Env.get("HOME")! .. "/go1") == nil do assert(Clock.sleep(Clock.ms(20))) end
State.failed("No room")
]] } })
end

--- An agent gives its programs its own window, which shows the state of the agent.
local function test_a_program_of_an_agent_does_not_report()
  Desk.run(function(desk)
    desk:starts("sh agent.sh", 3)
    desk:text("+sh", "ends")
    assert(desk:window("+sh").says == "working: thinking", desk:picture())
  end, { files = {
    ["agent.sh"] = "echo works thinking > /mnt/acme/$winid/status\nexport agentid=k3f9a2xq\nPart\necho ends\nsleep 100\n",
    ["apps/Part/main.tl"] = 'require("lib.state").done("part")\n',
  } })
end

local function test_a_report_from_inside_a_pipe()
  Desk.run(function(desk)
    desk:line("page", "List")
    desk:line("home.md", "sh early.sh")
    -- It comes before the first output, so before the window.
    desk:drawn("+List", "early")
    assert(desk:has("+sh") == nil, desk:picture())
    desk:put("go1", "")
    desk:text("+sh", "out\n")
    desk:status("+sh", "done: ready")
    assert(desk:window("+sh").body == "out\n", desk:picture())
    desk:drawn("+List", "done: ready")
    desk:ctl("+sh", "seen")
    desk:status("+sh", "idle")
    desk:drawn("+List", "idle")
  end, { files = { ["early.sh"] = "x=$(echo works 5% early > /mnt/acme/$winid/status; echo out)\nwhile [ ! -e go1 ]; do sleep 0.02; done\necho $x\necho done ready > /mnt/acme/$winid/status\nsleep 100\n" } })
end
