--- What programs report about their work (lib/state.tl, OSC 7501), and the windows that show it.

local Codec = require("cosmic.codec")
local Desk = require("tests.desk")
local Json = require("cosmic.json")
local State = require("lib.state")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Returns the report `body` as a program prints it.
local function osc(body: string, last?: string): string
  return "\27]7501;" .. body .. (last or "\27\\")
end

--- Reads the output `parts` of a program, and returns its text without the reports, and the records that they leave.
local function read(parts: {string}): string, string
  local records: State.Records = {}
  local text: mut {string} = {}
  local rest = ""
  for _, part in ipairs(parts) do
    local out = State.read(rest, part)
    text[#text + 1] = out.text
    rest = out.rest
    for _, report in ipairs(out.reports) do
      State.apply(records, report)
    end
  end
  local rows: mut {string} = {}
  for _, one in ipairs(records) do
    rows[#rows + 1] = assert(Json.encode(State.plain(one)))
  end
  return table.concat(text), table.concat(rows, " ")
end

local function same(parts: {string}, text: string, records: string)
  local got, rows = read(parts)
  assert(got == text and rows == records, string.format("%q %s", got, rows))
end

local function test_what_the_protocol_says_about_odd_reports()
  local b64 = Codec.base64
  -- A report comes in parts, also through its first and its last characters.
  same({ "one\27", "]7501;state=wor", "king:msg=" .. b64("é") .. "\27", "\\two" }, "onetwo", '{"msg":"é","state":"working"}')
  same({ osc(" state = working : new=1 : progress=101", "\7") }, "", '{"state":"working"}')
  same({ osc("state=working"), osc("state=busy"), osc("state=done:msg=A"), osc("state=done:msg=" .. b64("a\nb")), osc("state=done:id=a//b") }, "", '{"state":"working"}')
  same({ osc("state=blocked:kind=auth:msg=" .. b64("Sign in")), osc("state=working:kind=auth") }, "", '{"state":"working"}')
  same({ osc("state=done:id=a/1"), osc("state=working:id=a") }, "", '{"id":"a/1","state":"done"} {"id":"a","state":"working"}')
  same({ osc("state=blocked:id=b:kind=question:title=" .. b64("Tests")) }, "", '{"id":"b","kind":"question","state":"blocked","title":"Tests"}')
  -- `clear` takes the tasks below too, and a reset of the terminal takes all.
  same({ osc("state=working:id=a"), osc("state=working:id=a/1"), osc("state=working:id=ab"), osc("state=clear:id=a") }, "", '{"id":"ab","state":"working"}')
  same({ "x\27cy", osc("state=working:id=a"), "\27c", osc("state=idle") }, "xy", '{"state":"idle"}')
  -- A wrong id does not change the program itself.
  same({ osc("state=working"), osc("state=done:id=a b") }, "", '{"state":"working"}')
  same({ "x\27]7502;a\7y", osc("state=idle") }, "x\27]7502;a\7y", '{"state":"idle"}')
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
  local records: State.Records = {}
  State.apply(records, "state=working")
  local one = assert(records[1])
  local began = assert(one.since)
  -- The time counts on through the reports of one work, and ends with it.
  State.apply(records, "state=working:progress=5")
  assert(records[1]!.since == began)
  for seconds, wanted in pairs({ [0] = "\u{a0}0s", [9] = "\u{a0}9s", [59] = "59s", [60] = "\u{a0}1m", [3599] = "59m", [7300] = "\u{a0}2h", [-5] = "\u{a0}0s" }) do
    local text, _ = State.worked(one, began + seconds * 1000000000)
    assert(text == wanted, tostring(text))
  end
  local _, left = State.worked(one, began + 61500000000)
  assert(left == 58500000000, tostring(left))
  State.apply(records, "state=done")
  local over, _ = State.worked(assert(records[1]), began)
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

--- Two works of one program report in turn, and later one of them alone goes on.
local function test_the_time_of_two_works()
  local A <const>, B <const> = "\\033]7501;state=working:id=a:msg=b25l\\033\\134", "\\033]7501;state=working:id=b:msg=dHdv\\033\\134"
  Desk.run(function(desk)
    desk:starts("sh two.sh", 3)
    desk:status("+sh", "\u{a0}2s")
    desk:status("+sh", "\u{a0}3s")
    assert(desk:window("+sh").says == "working: a, one", desk:picture())
  end, { files = { ["two.sh"] = "echo x\nfor n in 1 2 3 4 5; do printf '" .. A .. B .. "'; sleep 0.02; done\nprintf '\\033]7501;state=done:id=b\\033\\134" .. A .. "'\nsleep 100\n" } })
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
