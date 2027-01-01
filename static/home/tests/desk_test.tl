--- The harness of the tests itself, and the first things that a page does.

local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local function test_a_line_runs_in_its_own_window()
  Desk.run(function(desk)
    desk:drawn("home.md", "<h1>use</h1>")
    desk:line("home.md", "echo hi")
    assert(desk:text("+echo", "hi").body == "hi\n", desk:picture())
    desk:line("home.md", "cat /mnt/acme/index")
    desk:text("+cat", "home.md")
  end)
end

local function test_cd_before_a_line_sets_the_folder()
  Desk.run(function(desk)
    desk:line("home.md", "cd sub && ls")
    desk:text("sub/+ls", "one.txt")
    assert(desk:window("sub/+ls").tag:find("| $") ~= nil, desk:picture())
    -- A line in that window runs in its folder, and `cd` there leads on to another window.
    desk:line("sub/+ls", "cd deep; cat two.txt")
    desk:text("sub/deep/+cat", "two\n")
    desk:line("sub/deep/+cat", "cd ../.. && cd 'sub' && pwd")
    desk:text("sub/+pwd", "/sub\n")
    desk:line("home.md", "cd / && cd ./bin//. && pwd")
    desk:text("/bin/+pwd", "/bin\n")
    desk:line("home.md", "cd sub && cd deep && cd - && true")
    desk:text("sub/deep/+cd", "/sub\n")
    desk:line("home.md", "cd sub && cd .. && cd - && true")
    desk:text("+cd", "/sub\n")
    desk:over("+cd")
    -- The shell reports what is missing, and what only it can read stays in the line.
    desk:line("home.md", "cd nowhere && ls")
    desk:text("+cd", "nowhere")
    desk:over("+cd")
    desk:line("home.md", "cd $HOME/sub && ls")
    desk:text("+cd", "one.txt")
  end, { files = { ["sub/one.txt"] = "one\n", ["sub/deep/two.txt"] = "two\n" } })
end

local function test_new_opens_a_window_in_the_same_folder()
  Desk.run(function(desk)
    desk:line("home.md", "New sub/one.txt")
    desk:press("sub/one.txt", "New")
    local new = desk:window("sub/")
    assert(new.body == "" and desk.focused == new.id, desk:picture())
    desk:line("sub/", "pwd")
    desk:text("sub/+pwd", "/sub\n")
    -- The empty window does not take the place of the folder.
    desk:line("home.md", "sub/")
    local list = desk:wait("the folder", function(): string?
      for _, id in ipairs(desk:ids()) do
        local part = desk:has(id)
        if part ~= nil and part.body:find("one.txt", 1, true) ~= nil then return id end
      end
      return nil
    end)
    assert(list ~= new.id, desk:picture())
    desk:line("home.md", "sub/")
    assert(#desk:ids() == 5, desk:picture())
    -- A window of the home folder gets no name, as before.
    desk:press("home.md", "New")
    assert(desk:has("Get") ~= nil, desk:picture())
    local later = Desk.again(desk)
    assert(later.parts[new.id]!.body == "", later:picture())
    later:close()
  end, { files = { ["sub/one.txt"] = "one\n" } })
end

local function test_output_replaces_the_old_output_in_one_step()
  Desk.run(function(desk)
    local id = desk:id_of("home.md")
    desk:write(id .. "/tag", "home.md Del cat |")
    desk:write(id .. "/ctl", "run echo one")
    desk:text("+echo", "one")
    local out = desk:id_of("+echo")
    desk:over("+echo")
    local before = #desk.said
    desk:write(id .. "/ctl", "run echo two")
    desk:text("+echo", "two")
    desk:over("+echo")
    for i = before + 1, #desk.said do
      local one = desk.said[i]!
      assert(not (one.kind == "body" and one.id == out and one.text == ""), "the window was empty in between")
      assert(not (one.kind == "tag" and one.id == out and (one.text or ""):find(" Stop ", 1, true) ~= nil), "Stop came for a short time")
    end
    -- A run without output still closes the window.
    desk:write(id .. "/ctl", "run echo three >/dev/null")
    desk:wait("no window", function(): true?
      return if desk:has(out) == nil then true else nil end
    end)
  end)
end

local function test_an_idle_machine_sleeps()
  Desk.run(function(desk)
    local path = "/proc/" .. tostring(desk.child.pid) .. "/status"
    -- Only Linux tells how often a program woke.
    if Fs.stat(path) == nil then return end
    local function woke(): integer
      return assert(math.tointeger(tonumber(assert(Fs.read(path)):match("\nvoluntary_ctxt_switches:%s*(%d+)"))))
    end
    -- The start can still have work, such as the text of the documentation, so one quiet second is enough.
    local least = math.maxinteger
    for _ = 1, 8 do
      local before = woke()
      assert(Clock.sleep(Clock.seconds(1)))
      least = math.min(least, woke() - before)
      if least <= 1 then return end
    end
    error("at rest, the program of the windows wakes " .. tostring(least) .. " times a second")
  end)
end

--- A program of a window ends with the windows, also when something ends them from outside and they cannot end it.
local function test_programs_end_with_the_windows()
  Desk.run(function(desk)
    desk:line("home.md", "while sleep 0.05; do echo on > beat; done")
    desk:wait("the program", function(): true?
      return if desk:file("beat") ~= nil then true else nil end
    end)
    assert(desk.child:close())
    -- The end of the program can come a moment later.
    for _ = 1, 10 do
      assert(Fs.remove(desk.home .. "/beat"))
      assert(Clock.sleep(Clock.ms(500)))
      if desk:file("beat") == nil then return end
    end
    error("the program runs on")
  end)
end
