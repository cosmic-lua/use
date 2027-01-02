--- What a shell has bound, in the windows that it opens.

local Apps = require("lib.apps")
local Desk = require("tests.desk")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.srv")
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local type Runner = require("cosmic.agent.runner")
local Sessions = require("cosmic.agent.sessions")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local FILES <const>: {string: string | false} = {
  ["one/who.txt"] = "one\n", ["two/who.txt"] = "two\n", ["three/who.txt"] = "three\n",
  -- An app that shows what it finds, goes on after the page loads again, and opens another window.
  ["apps/Who/main.tl"] = [[
local Fs = require("cosmic.fs")
local Own = require("lib.own")
local Win = require("lib.win")
local function show(words: string)
  assert(Win.write(Win.own .. "/body", words .. assert(Fs.read(Own.HOME .. "/one/who.txt"))))
end
assert(Win.write(Win.own .. "/ctl", "view"))
Win.resumes({ "again" })
-- A press that comes before the events are open is a command.
local events = Win.events()
show((arg[1] or "first") .. " ")
for event in events do
  if event["kind"] == "press" then
    if event["text"] == "other" then assert(Win.run("cat " .. Own.HOME .. "/one/who.txt")) end
    show("pressed ")
  end
end
]],
}

local function test_a_window_has_what_its_shell_bound()
  Desk.run(function(desk)
    desk:line("home.md", "win")
    desk:text("+win", "$ ")
    desk:types("+win", "(bind two one; Who)\n")
    desk:drawn("+Who", "first two")
    desk:press("+Who", "other")
    desk:text("+cat", "two\n")
    -- Only the line in the parentheses has it.
    desk:types("+win", "cat one/who.txt\n")
    desk:text("+win", "$ cat one/who.txt\none\n$ ")
    desk:types("+win", "Who third\n")
    desk:drawn("+Who2", "third one")
    local again = Desk.again(desk)
    again:drawn("+Who", "again two")
    again:drawn("+Who2", "again one")
    again:close()
  end, { files = FILES })
end

local function test_a_line_of_a_tag_binds_for_its_own_window()
  Desk.run(function(desk)
    desk:line("home.md", "(bind two one; Who)")
    desk:drawn("+sh", "first two")
    local again = Desk.again(desk)
    again:drawn("+sh", "again two")
    -- The parentheses end with the line.
    again:press("+sh", "Stop")
    again:over("+sh")
    again:bar("+sh", "sh -c 'cat one/who.txt'")
    again:enter("+sh")
    again:text("+sh", "one\n")
    again:close()
  end, { files = FILES })
end

local function test_new_ctl_takes_binds()
  Desk.run(function(desk)
    desk:line("home.md", "printf 'binds bind %s/two %s/one\\nrun cat one/who.txt\\n' ~ ~ > /mnt/acme/new/ctl")
    desk:text("+cat", "two\n")
    desk:line("home.md", "echo 'binds bind /none /tmp/there\nrun echo ran' > /mnt/acme/new/ctl")
    desk:text("+echo", "exit ")
    assert(desk:window("+echo").body:find("ran", 1, true) == nil, desk:window("+echo").body)
  end, { files = FILES })
end

local function test_binds_has_whole_paths()
  Desk.run(function(desk)
    desk:put("show.sh", "cd two\nbind -a . ../one\nbind -c '../a b' /tmp/x\nunmount /tmp/x\nbind none nowhere 2> /dev/null\necho \"$BINDS\"\n")
    desk:line("home.md", "sh show.sh")
    desk:text("+sh", "")
    desk:text("+sh", "bind -a " .. desk.home .. "/two/. " .. desk.home .. "/two/../one && bind -c ")
    desk:text("+sh", " /tmp/x && unmount /tmp/x\n")
    assert(desk:window("+sh").body:find("nowhere", 1, true) == nil)
  end, { files = { ["one/who.txt"] = "one\n", ["two/who.txt"] = "two\n", ["a b/who.txt"] = "b\n" } })
end

--- `Agent` with another agent in the place of /mnt/agent.
local function test_agent_speaks_with_the_service_that_is_bound()
  Desk.run(function(desk)
    local dir <const> = assert(Fs.mkdtemp("other-"))
    local function heard(turn: Runner.Turn): (true) | (nil, Failure)
      return turn:reply("other heard " .. turn.text .. " as " .. (turn.settings["model"] or ""))
    end
    local talks = assert(Files.open({ db = assert(Sessions.open(dir .. "/sessions.db")), cwd = dir, runners = { claude = { answers = heard, tools = { "own", "machine" } } } }))
    -- The folder with the sockets of the programs of the desk.
    local socket <const> = desk.home .. "/.local/state/cosmic/srv/other.sock"
    local _other <close> = assert(Directory.listen(Net.unix(socket), talks.at))
    desk:line("home.md", "win")
    desk:text("+win", "$ ")
    desk:types("+win", "mount " .. socket .. " /n/other; (bind /n/other /mnt/agent; Agent claude/first)\n")
    desk:text("+Agent", "The conversation is /mnt/agent/")
    desk:say("+Agent", "hello")
    desk:text("+Agent", "other heard hello as first")
    desk:bar("+Agent", "Model claude/second")
    desk:enter("+Agent")
    desk:text("+Agent", "claude/second answers at other")
    desk:say("+Agent", "again")
    desk:text("+Agent", "other heard again as second")
    -- It is the same conversation with the same service after the page loads again, also if the service comes later.
    _other:close()
    local again = Desk.again(desk)
    again:text("+Agent", "mount: ")
    local _late <close> = assert(Directory.listen(Net.unix(socket), talks.at))
    again:text("+Agent", "other heard again as second")
    again:say("+Agent", "more")
    again:text("+Agent", "other heard more as second")
    -- Another window has the conversations of this machine.
    again:line("home.md", "Agent opus")
    again:text("+Agent2", "needs a key of Anthropic")
    again:close()
    talks:close()
  end)
end

local function test_the_shell_keeps_no_bind_of_a_line_in_it()
  Desk.run(function(desk)
    desk:line("home.md", "win")
    desk:text("+win", "$ ")
    desk:types("+win", "(bind two one; sh talk.sh)\n")
    desk:text("+win", "hears two\n")
    local again = Desk.again(desk)
    again:text("+win", "hears two\n$ (until { bind ")
    again:text("+win", "goes on with two\n")
    -- The page loads once more before the program says how it goes on: the record of the window still has the bind.
    again = Desk.again(again)
    again:wait("the second start", function(): true?
      local _, count = again:window("+win").body:gsub("goes on with two\n", "")
      return if count == 2 then true else nil end
    end)
    again:types("+win", "words\n")
    again:text("+win", "words\n$ ")
    again:types("+win", "cat one/who.txt\n")
    again:text("+win", "$ cat one/who.txt\none\n$ ")
    local last = Desk.again(again)
    last:types("+win", "echo; cat one/who.txt\n")
    last:text("+win", "cat one/who.txt\n\none\n$ ")
    last:close()
  end, { files = { ["one/who.txt"] = "one\n", ["two/who.txt"] = "two\n",
    ["talk.sh"] = "[ $1 ] || echo binds $BINDS > /mnt/acme/$winid/ctl\necho '{\"dir\":\"'$PWD'\",\"argv\":[\"sh\",\"talk.sh\",\"goes on with\"]}' > /prog/self/resume\necho ${1:-hears} $(cat one/who.txt)\nread it\n" } })
end

local function test_an_unmount_takes_an_old_mount_out_of_the_line()
  local quiet <const> = "{ unmount /o 2> /dev/null || :; }"
  assert(Apps.bound("") == "")
  assert(Apps.bound("mount /s /o part && bind /a /b && unmount /o") == "bind /a /b && " .. quiet)
  assert(Apps.bound("bind -b /a /o && bind /b /o && unmount /o && mount /t /o") == quiet .. " && mount /t /o")
  assert(Apps.bound(quiet .. " && mount /s /o && unmount /o") == quiet and Apps.bound("mount /s /o && unmount /o && mount /s /o && unmount /o") == quiet)
  assert(Apps.bound("mount -l /s /o && unmount /o") == quiet)
  -- Another line needs it, or it is from before.
  for _, line in ipairs({ "mount /s /o && bind /o/x /b && unmount /o", "unmount /o && bind /a /b" }) do
    assert(Apps.bound(line) == line, line)
  end
end
