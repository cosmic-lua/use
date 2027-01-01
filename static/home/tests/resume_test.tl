--- How programs go on after the page loads again (/prog/self/resume).

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Returns what the program of the window `id` has said of how it goes on, or nil.
local function record(id: string): string?
  local text, _ = Fs.read("/prog/resume/" .. id)
  return text
end

--- Waits until the program of `id` has said that it goes on with `words`.
local function says(desk: Desk, id: string, words: string)
  desk:wait("the record " .. words, function(): true?
    return if (record(id) or ""):find(words, 1, true) ~= nil then true else nil end
  end)
end

local function test_a_program_goes_on_with_its_own_words()
  Desk.run(function(desk)
    desk:line("home.md", "Counter 3 2")
    desk:drawn("+Counter", "Count: 3")
    local id = desk:id_of("+Counter")
    desk:press("+Counter", "more")
    desk:drawn("+Counter", "Count: 5")
    says(desk, id, '["Counter","5","2"]')
    local again = Desk.again(desk)
    again:drawn("+Counter", "Count: 5")
    assert(again:id_of("+Counter") == id)
    again:press("+Counter", "more")
    again:drawn("+Counter", "Count: 7")
    -- A closed window does not come back.
    again:press("+Counter", "Del")
    again:wait("the end of the record", function(): true?
      return if record(id) == nil then true else nil end
    end)
    again:close()
  end)
end

local function test_a_shell_goes_on_in_its_folder()
  Desk.run(function(desk)
    desk:line("home.md", "win")
    desk:text("+win", "$ ")
    desk:types("+win", "cd proj\n")
    desk:text("proj/+win", "$ cd proj\n$ ")
    says(desk, desk:id_of("proj/+win"), desk.home .. "/proj")
    local again = Desk.again(desk)
    again:types("proj/+win", "pwd\n")
    again:text("proj/+win", "$ cd proj\n$ pwd\n" .. desk.home .. "/proj\n$ ")
    -- A command that the end of the page stopped does not run again.
    again:types("proj/+win", "echo once; sleep 100\n")
    again:text("proj/+win", "sleep 100\nonce\n")
    local last = Desk.again(again)
    last:text("proj/+win", "sleep 100\nonce\n$ ")
    last:close()
  end, { files = { ["proj/a.txt"] = "" } })
end

local function test_a_program_in_a_shell_goes_on_in_its_window()
  Desk.run(function(desk)
    desk:line("home.md", "win")
    desk:text("+win", "$ ")
    local id = desk:id_of("+win")
    desk:types("+win", "sh talk.sh one\n")
    desk:text("+win", "hears one\n")
    says(desk, id, '"on"')
    local again = Desk.again(desk)
    again:text("+win", "hears on\n")
    again:types("+win", "words\n")
    again:text("+win", "heard words\n$ ")
    again:types("+win", "echo after\n")
    again:text("+win", "$ echo after\nafter\n$ ")
    again:close()
  end, { files = { ["talk.sh"] = "echo '{\"dir\":\"'$PWD'\",\"argv\":[\"sh\",\"talk.sh\",\"on\"]}' > /prog/self/resume\necho hears $1\nread it\necho heard $it\n" } })
end

local function test_a_program_without_a_record_has_ended()
  Desk.run(function(desk)
    desk:line("home.md", "echo first; sleep 100")
    local id = desk:text("+echo", "first\n").id
    assert(record(id) == nil)
    local again = Desk.again(desk)
    local part = again:text("+echo", "first\n")
    again:over("+echo")
    assert(part.body == "first\n", again:picture())
    again:close()
  end)
end

local function test_a_clock_goes_on_without_its_window()
  Desk.run(function(desk)
    desk:wait("the clock", function(): true?
      return if desk.page_status:find("%d:%d%d") ~= nil then true else nil end
    end)
    local again = Desk.again(desk)
    again:wait("the clock", function(): true?
      return if again.page_status:find("%d:%d%d") ~= nil then true else nil end
    end)
    assert(again:has("+Clock") == nil, again:picture())
    -- The line in start.sh has not started another one.
    local ids = assert(Fs.list("/prog/resume"))
    assert(#ids == 1, table.concat(ids, " "))
    again:write(ids[1]! .. "/ctl", "stop")
    again:wait("the end of the record", function(): true?
      return if record(ids[1]!) == nil then true else nil end
    end)
    again:settle()
    again:close()
  end, { files = { ["start.sh"] = "echo run Clock > /mnt/acme/new/ctl\n" } })
end

local function test_words_with_spaces_and_quotes_stay_words()
  Desk.run(function(desk)
    desk:line("home.md", "sh each.sh")
    desk:text("+sh", "waits\n")
    local again = Desk.again(desk)
    again:text("+sh", "<a b><it's><>waits\n")
    again:close()
  end, { files = { ["each.sh"] = [[
echo '{"dir":"'$PWD'","argv":["sh","each.sh","a b","it'"'"'s",""]}' > /prog/self/resume
for one in "$@"; do printf '<%s>' "$one"; done
echo waits
sleep 100
]] } })
end

local function test_a_shell_shown_as_a_page_keeps_its_text()
  Desk.run(function(desk)
    desk:line("home.md", "win")
    desk:text("+win", "$ ")
    desk:types("+win", "echo precious; echo view > /mnt/acme/$winid/ctl; echo end\n")
    desk:text("+win", "precious\nend\n$ ")
    assert(desk:window("+win").state!.rendered, desk:picture())
    local again = Desk.again(desk)
    again:text("+win", "precious\nend\n$ ")
    again:close()
  end)
end

local function test_a_hidden_program_that_takes_texts()
  Desk.run(function(desk)
    -- Its name has the name of the shell in it, and it goes on without one.
    desk:line("home.md", "sh win.sh")
    local function its(one: Desk, text: string): string
      return one:wait("the program " .. text, function(): string?
        local id = one:file("id")
        return if id == text then assert(Fs.list("/prog/resume"))[1]! else nil end
      end)
    end
    its(desk, "first\n")
    local again = Desk.again(desk)
    local id = its(again, "again\n")
    assert(again:has("+sh") == nil, again:picture())
    again:write(id .. "/ctl", "stop")
    again:wait("the end of the record", function(): true?
      return if record(id) == nil then true else nil end
    end)
    again:settle()
    assert(again:has("+sh") == nil, again:picture())
    again:close()
  end, { files = { ["win.sh"] = [[
echo '{"dir":"'$PWD'","argv":["sh","win.sh","again"]}' > /prog/self/resume
echo fieldon > /mnt/acme/$winid/consctl
echo hide > /mnt/acme/$winid/ctl
echo ${1:-first} > id
while :; do sleep 1; done
]] } })
end
