--- The lines that ran from the bar of a tag come back with Up and Down.

local Desk = require("tests.desk")
local Past = require("lib.past")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local function test_a_history_goes_back_and_forward()
  local past = Past.new({ "a" })
  Past.add(past, "b")
  Past.add(past, "b")
  assert(Past.step(past, "new", true) == "b" and Past.step(past, "b", true) == "a" and Past.step(past, "a", true) == nil)
  assert(Past.step(past, "a", false) == "b" and Past.step(past, "b", false) == "new" and Past.step(past, "new", false) == nil)
  -- A line that the person changed is not lost.
  assert(Past.step(past, "new", true) == "b" and Past.step(past, "b2", true) == "a")
  assert(Past.step(past, "a", false) == "b" and Past.step(past, "b", false) == "b2")
  -- An empty bar starts at the last line again.
  assert(Past.step(past, "b2", true) == "b" and Past.step(past, "b", true) == "a" and Past.step(past, "", true) == "b")
end

local function test_a_bar_is_empty_after_enter_and_up_brings_the_line_back()
  Desk.run(function(desk)
    local function tag(name: string, wanted: string)
      local id = desk:id_of(name)
      local is = if id == "page" then desk.page_tag else desk.parts[id]!.tag end
      assert(is:match("|.*$") == wanted, name .. ": " .. is .. "\n" .. desk:picture())
    end
    desk:line("home.md", "echo hello")
    desk:text("+echo", "hello")
    tag("home.md", "| ")
    tag("+echo", "| ")
    -- The oldest line of a window of output is the one that made it.
    desk:ctl(desk:id_of("+echo"), "past up")
    tag("+echo", "| echo hello")
    desk:ctl(desk:id_of("+echo"), "past down")
    tag("+echo", "| ")
    desk:ctl(desk:id_of("home.md"), "past up")
    tag("home.md", "| echo hello")
    -- Another line in the window of output gives it another name.
    desk:line("+echo", "printf two")
    desk:text("+printf", "two")
    desk:ctl(desk:id_of("+printf"), "past up")
    desk:ctl(desk:id_of("+printf"), "past up")
    tag("+printf", "| echo hello")
    assert(desk:has("+echo") == nil, desk:picture())
    -- The page has a history too.
    desk:line("page", "echo page")
    desk:text("+echo", "page")
    tag("page", "| ")
    desk:ctl("page", "past up")
    tag("page", "| echo page")
  end)
end
