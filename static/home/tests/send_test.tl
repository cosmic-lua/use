--- A text without a program, which the person sends to an agent.

local Desk = require("tests.desk")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- An agent that repeats what it hears.
local ECHO <const> = [[
local State = require("lib.state")
local Win = require("lib.win")
assert(Win.write(Win.own .. "/consctl", "rawon"))
assert(Win.write(Win.own .. "/ctl", "view"))
State.idle()
for text in Win.texts() do print("heard " .. text:sub(1, -2)) end
]]

local function test_the_name_after_the_bar_links_a_text_without_a_program()
  Desk.run(function(desk)
    desk:line("page", "Echo")
    desk:status("+Echo", "idle")
    desk:line("page", "Echo")
    desk:status("+Echo2", "idle")
    desk:line("home.md", "New +Plan")
    desk.focused = ""
    desk:line("+Plan", "+Echo")
    desk:status("+Plan", "to +Echo")
    assert(desk.focused == desk:window("+Plan").id, desk:picture())
    desk:type("+Plan", "hi")
    desk:press("+Plan", "Send")
    desk:text("+Echo", "heard hi\n")
    assert(desk:window("+Echo2").body == "", desk:picture())
    -- Another line still runs there.
    desk:line("+Plan", "New s.md")
    desk:window("s.md")
  end, { files = { ["apps/Echo/main.tl"] = ECHO, ["s.md"] = "two cups\n" } })
end
