--- The services that the program of the windows starts (lib/served.tl), without a browser (tests/desk.tl).

local Desk = require("tests.desk")
local Json = require("cosmic.json")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- /mnt/agent is there soon after the start, and again after its program was killed. The person gets the reason. A new program of the windows starts its own
--- service, and the one before is gone.
local function test_a_service_starts_again()
  Desk.run(function(desk)
    -- Each try is a program of its own, as one that has no answer yet can end the line.
    local function answers(on: Desk, name: string)
      on:line("home.md", "until cat /mnt/agent/clone 2> /dev/null; do sleep 0.1; done; echo " .. name)
      on:text("+until", name)
    end
    answers(desk, "first")
    desk:line("home.md", "kill -9 $(cat ~/pid)")
    desk:text("+Errors", "/mnt/agent ended")
    desk:text("+Errors", "exit 137")
    answers(desk, "second")
    local before = desk:file("pid")
    local again = Desk.again(desk)
    again:wait("a new service", function(): true?
      return if again:file("pid") ~= before then true else nil end
    end)
    answers(again, "third")
    again:line("home.md", "kill -0 " .. tostring(before) .. " || echo gone")
    again:text("+kill", "gone")
    local _, ends = again:window("+Errors").body:gsub("ended", "")
    assert(ends == 1, again:picture())
    again:close()
  end, { files = { ["services/agent.tl"] = [[
local Fs = require("cosmic.fs")
local Own = require("lib.own")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
assert(Fs.write(Own.HOME .. "/pid", tostring(Proc.pid())))
assert(Service.run("agent", function(): Service.At
  return Service.folder({ clone = Service.file({ read = function(): string return "id one\n" end }) })
end))
]] } })
end

--- The conversations with agents, by the program that comes with the page. Without a service on the computer, a text has a clear refusal.
local function test_the_conversations_are_files()
  Desk.run(function(desk)
    desk:line("home.md", "until ls /mnt/agent 2> /dev/null; do sleep 0.1; done; cd /mnt/agent; exec 3<> clone; echo model claude/opus >&3; read -r id <&3; echo \"$id\"; ls ${id#id }; echo hello > ${id#id }/cons")
    desk:text("+until", "archive\nclone\nconfirm\nindex\n")
    desk:text("+until", "cons\n")
    desk:text("+until", "there is no agent service claude at this machine")
  end)
end

--- The marks on texts are files too: a new one gives its id, and is in the list.
local function test_the_marks_are_files()
  Desk.run(function(desk)
    desk:line("home.md", "until ls /mnt/marks 2> /dev/null; do sleep 0.1; done; echo 'two cups' > plan.md; exec 3<> /mnt/marks/new; echo '{\"path\": \"'$PWD'/plan.md\", \"on\": {\"quote\": \"cups\"}, \"text\": \"which?\"}' >&3; read -r id <&3; cat /mnt/marks/$id/said; grep -c \"$id\" /mnt/marks/index")
    desk:text("+until", '"text":"which?"')
    desk:text("+until", "}\n1\n")
  end)
end

--- The pull requests of GitHub are files too. Their `README` needs no sign-in.
local function test_the_pull_requests_are_files()
  Desk.run(function(desk)
    desk:line("home.md", "until head -n 1 /mnt/github/README 2> /dev/null; do sleep 0.1; done")
    desk:text("+until", "The pull requests of GitHub")
  end)
end

--- A comment keeps the text that it is on. If the words are deleted, the comment leads to them, and so does the list. The history of the clipboard is in no
--- snapshot.
local function test_a_comment_opens_its_old_text()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.txt")
    desk:line("home.md", "until ls /n/dump/2*; do sleep 0.1; done 2> /dev/null; until test -e /mnt/marks/index; do sleep 0.1; done; echo ready")
    desk:text("+until", "ready")
    desk:line("home.md", "echo 'two cups of beans' > s.txt; mkdir -p .local/share/cosmic; echo hunter2 > .local/share/cosmic/snarf.db; echo written")
    desk:text("+echo", "written")
    desk:over("+echo")
    desk:line("s.txt", "Get")
    desk:text("s.txt", "two cups of beans")
    desk:ctl("s.txt", "comment " .. assert(Json.encode({ text = "beans", words = "which?" })))
    assert(desk.refused == nil, desk.refused)
    --- Returns the newest HTML of the comment.
    local function html(): string?
      for i = #desk.said, 1, -1 do
        local all = desk.said[i]!.comments
        if desk.said[i]!.kind == "drawing" and all ~= nil and all[1] ~= nil then
          return all[1]!.says[1]!.html
        end
      end
      return nil
    end
    local first = desk:wait("the comment", html)
    assert(first:find("old text", 1, true) == nil, first)
    desk:line("home.md", "echo nothing > s.txt; echo changed")
    desk:text("+echo", "changed")
    desk:line("s.txt", "Get")
    local address = desk:wait("the link to the old text", function(): string?
      return (html() or ""):match('href="[^"]-(/n/dump/[^"]+)"[^>]*>old text</a>')
    end)
    desk:line("home.md", "plumb " .. address)
    desk:text(address:match("^(.*):%d+$")!, "two cups of beans")
    desk:line("home.md", "Comments list s.txt")
    desk:text("+Comments", "old text in " .. address)
    desk:line("home.md", "grep -rE 'hunter2|two cups' /n/dump/2*; echo searched")
    local found = desk:text("+grep", "searched").body
    assert(found:find("s.txt:two cups of beans", 1, true) ~= nil and found:find("hunter2", 1, true) == nil, found)
  end, { disk = true, files = { ["s.txt"] = "" } })
end
