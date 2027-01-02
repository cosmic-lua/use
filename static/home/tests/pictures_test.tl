--- The pictures of the page and of windows as files (lib/pictures.tl). The desk is the host, and its pictures are texts.

local Codec = require("cosmic.codec")
local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local type Host = require("lib.host")
local Model = require("tests.model")
local Pictures = require("lib.pictures")
local Poll = require("cosmic.poll")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- The smallest PNG: one pixel.
local PNG <const> = assert(Codec.unbase64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="))

local function test_programs_read_pictures()
  Desk.run(function(desk)
    desk.pictures[""] = "\137PNG the page"
    desk.pictures[desk:id_of("home.md")] = "\137PNG home"
    desk:line("home.md", "cp /dev/screen page.png; cp /mnt/acme/" .. desk:id_of("home.md") .. "/window home.png; echo copied")
    desk:text("+cp", "copied")
    assert(desk:file("page.png") == "\137PNG the page", desk:file("page.png"))
    assert(desk:file("home.png") == "\137PNG home", desk:file("home.png"))
  end)
end

--- /dev/window is the window of the program that reads it, also if a shell of that window started the program.
local function test_a_program_reads_its_own_window()
  Desk.run(function(desk)
    desk:put("own.sh", "echo ready; until test -e go; do sleep 0.05; done; (sh -c 'cat /dev/window; echo'); echo ended\n")
    desk:line("home.md", "sh own.sh")
    desk:text("+sh", "ready")
    desk.pictures[desk:id_of("home.md")] = "another window"
    desk.pictures[desk:id_of("+sh")] = "my window"
    desk:put("go", "")
    local body = desk:text("+sh", "ended").body
    assert(body:find("my window", 1, true) ~= nil, body)
  end)
end

local function test_a_failure_says_what_to_do()
  Desk.run(function(desk)
    desk:line("home.md", "cat /mnt/acme/" .. desk:id_of("home.md") .. "/window")
    desk:text("+cat", "this window is not on the page")
    desk:line("home.md", "plumb /dev/screen")
    desk:text("+Errors", "a window cannot show this file")
  end)
end

--- A service, for example, has no window.
local function test_a_program_without_a_window()
  Poll.run(function()
    local served = assert(Pictures.serve(function(_: Host.Message) error("the host is asked") end, function(_: integer): string?
      return nil
    end))
    local data, why = Fs.read("/dev/window")
    assert(data == nil and tostring(why):find("this program has no window. /dev/screen is the whole page", 1, true) ~= nil, tostring(why))
    served.close()
  end)
end

local function test_an_agent_sees_a_picture()
  Model.run(function(said)
    return if said:find("look", 1, true) == nil then "I see it." else Model.runs('Window.picture()\nWindow.picture("home.md")\nWindow.picture("~/a.png")') end
  end, function(desk, model)
    desk.pictures[""], desk.pictures[desk:id_of("home.md")] = PNG, PNG
    desk:put("a.png", PNG)
    desk:line("+OpenRouter", "look")
    desk:text("+OpenRouter", "I see it.")
    local want = "data:image/png;base64," .. Codec.base64(PNG)
    assert(#model.images == 3 and model.images[1] == want and model.images[2] == want and model.images[3] == want, tostring(#model.images) .. " images, " .. model.told[#model.told]!)
  end)
end
