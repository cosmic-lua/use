--- The services that the program of the windows starts (lib/served.tl), without a browser (tests/desk.tl).

local Desk = require("tests.desk")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- /mnt/agent is there soon after the start, and again after its program has ended. The person gets the reason.
local function test_a_service_starts_again()
  Desk.run(function(desk)
    -- Each try is a program of its own, as one that has no answer yet can end the line.
    local function answers(name: string)
      desk:line("home.md", "until cat /mnt/agent/new/ctl 2> /dev/null; do sleep 0.1; done; echo " .. name)
      desk:text("+until", name)
    end
    answers("first")
    desk:line("home.md", "kill $(cat ~/pid)")
    desk:text("+Errors", "/mnt/agent ended")
    desk:text("+Errors", "exit 0")
    answers("second")
  end, { files = { ["services/agent.tl"] = [[
local Fs = require("cosmic.fs")
local Own = require("lib.own")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
assert(Fs.write(Own.HOME .. "/pid", tostring(Proc.pid())))
assert(Service.run("agent", function(): Service.At
  return Service.folder({ new = Service.folder({ ctl = Service.file({ read = function(): string return "id one\n" end }) }) })
end))
]] } })
end

--- The conversations with agents, by the program that comes with the page. Without a service on the computer, a text has a clear refusal.
local function test_the_conversations_are_files()
  Desk.run(function(desk)
    desk:line("home.md", "until ls /mnt/agent 2> /dev/null; do sleep 0.1; done; cd /mnt/agent; exec 3<> new/ctl; echo model claude/opus >&3; read -r id <&3; echo \"$id\"; ls ${id#id }")
    desk:text("+until", "archive\nconfirm\nindex\nnew\n")
    desk:text("+until", "cons\n")
  end)
end
