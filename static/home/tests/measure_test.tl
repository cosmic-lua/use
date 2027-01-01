--- The records of what runs, and the report of the app Measure.

local Desk = require("tests.desk")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local function test_measure_reports_what_ran()
  Desk.run(function(desk)
    desk:line("home.md", "ls | wc -l")
    desk:over("+ls")
    desk:line("home.md", "false")
    desk:text("+false", "exit 1")
    desk:line("home.md", "echo waits; sleep 60")
    desk:text("+echo", "waits")
    desk:press("+echo", "Stop")
    desk:over("+echo")
    desk:line("home.md", "echo stays; sleep 60")
    desk:text("+echo", "stays")
    -- The records are written every few seconds, and at the end.
    local again = Desk.again(desk)
    again:line("home.md", "Measure \"SELECT kind, name, count, failed FROM summary WHERE kind = 'command'\"")
    again:text("+Measure", "command\tfalse\t1\t1\n")
    again:text("+Measure", "command\tls\t1\t0\n")
    -- What the person stops, or what ends with the page, has not failed.
    again:text("+Measure", "command\techo\t2\t0\n")
    -- A line uses the window of the one before it only when that one has ended.
    again:over("+Measure")
    again:line("home.md", "Measure nonsense")
    again:text("+Measure", "syntax error")
    again:over("+Measure")
    again:line("home.md", "Measure")
    local its = again:drawn("+Measure", "<h2>The last start</h2>")
    -- The charts come first, and each kind of work is a section.
    again:drawn("+Measure", 'class="chart"')
    assert(its.body:find("^# Speed\n\n[^\n]+\n\n```chart\nthe slowest work, in ms\n%l+ [^\n]- [%d.]+ [%d.]+ [%d.]+\n") ~= nil, its.body)
    assert(its.body:find("### command\n\nFrom the start of a command to its end.\n\n| name |", 1, true) ~= nil, its.body)
    again:close()
  end)
end
