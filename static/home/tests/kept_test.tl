--- The stored state of the windows.

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Waits until the text of the window `id` is stored, and returns the number of its file.
local function stored(desk: Desk, id: string, text: string): integer
  local path = desk.home .. "/.windows/" .. id .. ".text"
  return desk:wait("the stored text", function(): integer?
    local now, _ = Fs.read(path)
    return if now == text then assert(Fs.stat(path)).ino else nil end
  end)
end

local function test_output_adds_to_the_stored_text()
  Desk.run(function(desk)
    desk:line("home.md", "seq 1 9000; while ! test -e go; do sleep 0.05; done; echo more")
    local window = desk:text("+seq", "9000\n")
    local body = window.body
    local first = stored(desk, window.id, body)
    desk:put("go", "")
    desk:text("+seq", "more\n")
    assert(stored(desk, window.id, body .. "more\n") == first, "the text is written again as a whole")
    local again = Desk.again(desk)
    assert(again:text("+seq", "more\n").body == body .. "more\n")
    -- The files of a window go with it.
    again:press("+seq", "Del")
    again:wait("the end of the files", function(): true?
      return if Fs.stat(desk.home .. "/.windows/" .. window.id .. ".json") == nil then true else nil end
    end)
    again:close()
    again:close()
  end)
end

--- What a version before the folder `.windows` stored: a window of output in a column.
local BEFORE <const> = [[{"began":"with Draw","tag":"Back Newcol Tidy | ","layout":"[{\"id\":\"aaaaa\",\"size\":1,\"windows\":[{\"id\":\"bbbbb\",\"size\":1}]}]",
"parts":[{"id":"aaaaa","column":true,"tag":"New | ","size":1,"body":""},{"id":"bbbbb","tag":"+echo Del | ","size":1,"ran":"echo stays","body":"stays\n"}]}]]

local function test_a_state_in_one_file_comes_back()
  Desk.run(function(desk)
    assert(desk:text("+echo", "stays\n").id == "bbbbb")
    desk:line("+echo", "echo more")
    stored(desk, desk:text("+echo", "more\n").id, "more\n")
    desk:wait("the end of the old file", function(): true?
      return if Fs.stat(desk.home .. "/.windows.json") == nil then true else nil end
    end)
  end, { files = { [".windows.json"] = BEFORE } })
end
