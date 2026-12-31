--- What a person says: words from the recognition of the page go where typed ones would.

local Desk = require("tests.desk")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Sends what the page heard so far.
local function heard(desk: Desk, name: string, text: string, last: boolean)
  desk:ctl(name, string.format('heard {"text":%q,"last":%s}', text, tostring(last)))
end

--- Returns the line after the bar of a tag.
local function line_of(desk: Desk, name: string): string
  return desk:window(name).tag:match("| (.*)$") or ""
end

local function test_a_spoken_line_waits_for_enter()
  Desk.run(function(desk)
    desk:ctl("home.md", 'talk {"body":false,"fresh":true}')
    desk:status("home.md", "starting ■ ►")
    desk:ctl("home.md", "hears silent")
    desk:status("home.md", "no sound ■ ►")
    desk:ctl("home.md", "hears loud")
    desk:status("home.md", "■ ►")
    local html = desk:window("home.md").status
    assert(html:find('title="Stop"', 1, true) ~= nil and html:find('title="Run"', 1, true) ~= nil, html)
    heard(desk, "home.md", "Echo hello", false)
    assert(line_of(desk, "home.md") == "echo hello", desk:picture())
    -- After the end, there is nothing to stop.
    desk:ctl("home.md", "hears writing")
    desk:status("home.md", "writing")
    heard(desk, "home.md", "Echo hello world.", true)
    assert(line_of(desk, "home.md") == "echo hello world", desk:picture())
    desk:status("home.md", "►")
    desk:line("home.md", line_of(desk, "home.md"))
    desk:text("+echo", "hello world")
    assert(desk:window("home.md").status == "", desk:picture())
  end)
end

local function test_spoken_words_go_to_the_cursor_as_one_change()
  Desk.run(function(desk)
    desk:line("home.md", "plumb b.txt")
    desk:window("b.txt")
    desk:ctl("b.txt", 'talk {"body":true,"start":3,"end":3}')
    heard(desk, "b.txt", "and", false)
    heard(desk, "b.txt", "and a half", true)
    local said = desk:heard("said", function(): boolean return true end)
    assert(desk:window("b.txt").body == "one and a half two" and said.to == 14, desk:picture())
    desk:press("b.txt", "Undo")
    assert(desk:window("b.txt").body == "one two", desk:picture())
    -- Who types ends it.
    desk:ctl("b.txt", 'talk {"body":true,"start":7,"end":7}')
    heard(desk, "b.txt", "wrong", false)
    desk:type("b.txt", "one two X")
    heard(desk, "b.txt", "wrong again", false)
    desk:heard("hush", function(): boolean return true end)
    assert(desk:window("b.txt").body == "one two X", desk:picture())
  end, { files = { ["b.txt"] = "one two" } })
end

local function test_a_spoken_comment_keeps_the_names_of_the_page()
  Desk.run(function(desk)
    desk:select("home.md", "text windows")
    desk:ctl("home.md", "words {}")
    desk:ctl("home.md", 'talk {"body":false,"fresh":true}')
    heard(desk, "home.md", "This is nice, see home dot md.", true)
    desk:comment("home.md", line_of(desk, "home.md"))
    desk:commented("home.md", "This is nice, see home.md.")
    -- A program can start it.
    desk:select("home.md", "")
    desk:line("home.md", "echo talk > " .. desk:at("home.md") .. "/ctl")
    local id = desk:window("home.md").id
    desk:heard("talk", function(said): boolean return said.id == id end)
  end)
end
