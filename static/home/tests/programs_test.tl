--- Programs and their windows: who gets a line or a press, and how programs talk to one another.

local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- An app that repeats what it hears, and answers.
local ECHO <const> = [[
local Clock = require("cosmic.clock")
local State = require("lib.state")
local String = require("cosmic.string")
local Win = require("lib.win")
assert(Win.write(Win.own .. "/consctl", "rawon"))
assert(Win.write(Win.own .. "/ctl", "view"))
State.idle()
for said in Win.texts() do
  State.working()
  local name, id, rest = Win.sender(said)
  local text = String.trim(rest or said)
  assert(Clock.sleep(Clock.ms(100)))
  if text == "die" then require("cosmic.proc").exit(3) end
  print((name or "you") .. ": " .. text)
  if id ~= nil and text == "ask" then assert(Win.say(id, "what?")) end
  State.idle()
end
]]

--- Runs a line in the window of home.md, and returns what `+win` shows when the program has ended.
local function said(desk: Desk, words: string): string
  desk:line("home.md", words)
  return desk:over("+win").body
end

--- An app starts in the home folder, so it finds the modules in lib/ and its own ones. With lib/link.tl it works in the folder where it was run. A
--- line in Shell that starts such a program without its name does not get the folder where Shell was run.
local function test_an_app_finds_its_modules_from_the_home_folder()
  Desk.run(function(desk)
    desk:line("home.md", "cd proj; Parts; Plain")
    desk:text("proj/+Parts", "part " .. desk.home .. "/proj\nplain " .. desk.home .. "\n")
    desk:line("home.md", "cd proj; Shell")
    desk:text("proj/+Shell", "$ ")
    desk:types("proj/+Shell", "cd; cosmic $HOME/apps/Parts/main.tl\n")
    desk:text("+Shell", "part " .. desk.home .. "\n")
    assert(Fs.lstat(desk.home .. "/apps/Parts/lib") == nil and Fs.lstat(desk.home .. "/apps/windows/lib") == nil)
  end, { files = {
    ["proj/a.txt"] = "", ["apps/Parts/part.tl"] = 'local record Part\n  word: string\nend\nPart.word = "part"\nreturn Part\n',
    ["apps/Parts/main.tl"] = 'local type _ = require("lib.link")\nlocal Part = require("apps.Parts.part")\nprint(Part.word .. " " .. assert(require("cosmic.sys").getcwd()))\n',
    ["apps/Plain/main.tl"] = 'print("plain " .. assert(require("cosmic.sys").getcwd()))\n',
  } })
end

local function test_programs_write_to_one_another()
  Desk.run(function(desk)
    -- The first one compiles the program. A second one that starts at the same time can wait for that, and says so in its window.
    desk:line("home.md", "win run -i Echo")
    -- Two that compile the app at the same time wait for one another, and say so in the window.
    desk:status("+Echo", "idle")
    desk:line("home.md", "win run -i Echo")
    desk:wait("both programs", function(): true?
      local one, two = desk:has("+Echo"), desk:has("+Echo2")
      return if one ~= nil and two ~= nil and one.says == "idle" and two.says == "idle" then true else nil end
    end)
    local list = said(desk, "win ls | cut -c7-")
    assert(list:find("+Echo idle\n", 1, true) ~= nil and list:find("+Echo2 idle\n", 1, true) ~= nil, list)
    assert(said(desk, "win say +Echo2 hi; sleep 0.05; win wait +Echo2; win cat +Echo2/body") == "idle\n+win: hi\n", desk:picture())
    desk:line("+Echo2", "mine")
    desk:text("+Echo2", "+win: hi\nyou: mine\n")
    -- An answer goes to the text of the window that sent the message.
    desk:line("home.md", "win say +Echo2 ask; sleep 100")
    desk:text("+win", "From +Echo2 (window " .. desk:id_of("+Echo2") .. "):\nwhat?\n")
    -- That window keeps the answer, so the next lines get another one.
    desk:press("+win", "Stop")
    desk:text("+win", "exit 130")
    desk:press("+win", "Del")
    desk:wait("the end of the window", function(): true?
      return if desk:has("+win") == nil then true else nil end
    end)
    -- A program that has failed starts again for the next text.
    desk:line("home.md", "win say +Echo die")
    desk:text("+Echo", "exit 3")
    desk:line("home.md", "win say +Echo back")
    desk:text("+Echo", "+win: back")
    desk:line("home.md", "win say home.md x")
    desk:text("+win", "win: home.md/say: the program of that window does not take lines\nexit 1\n")
  end, { files = { ["apps/Echo/main.tl"] = ECHO } })
end

local function test_a_program_reads_what_the_person_selected()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb s.md")
    desk:window("s.md")
    local count = 0
    --- Returns what `win cat s.md/sel` prints.
    local function selected(): string
      count = count + 1
      local name = "out" .. tostring(count)
      desk:line("home.md", "win cat s.md/sel > part; mv part " .. name)
      return desk:wait("the file " .. name, function(): string? return desk:file(name) end)
    end
    assert(selected() == "", selected())
    -- The window of the person is another one, and the program has not heard of the selection.
    desk:select("s.md", "two cups")
    local its = selected()
    assert(its:find("[s.md:3](<./s.md:3", 1, true) == 1 and its:find("\n\n> two cups\n", 1, true) ~= nil, its)
    desk:line("home.md", "printf 'New\\n\\n# Soup\\n\\nBuy two cups.\\n' | win write s.md/body")
    desk:text("s.md", "New")
    desk:select("s.md", "two cups")
    assert(selected():find("[s.md:5](", 1, true) == 1, selected())
    desk:select("s.md", "")
    assert(selected() == "", selected())
  end, { files = { ["s.md"] = "# Soup\n\nBuy two cups.\n" } })
end

local function test_a_program_gets_the_id_of_what_it_opens()
  Desk.run(function(desk)
    local id = String.trim(said(desk, "win write -i ctl 'open ~/practice/plan.md'"))
    assert(id == desk:window("practice/plan.md").id, desk:picture())
    -- A file that is on the page already, a file with no window yet, and a write that opens nothing.
    assert(String.trim(said(desk, "win write -i ctl 'open ~/practice/plan.md'")) == id, desk:picture())
    assert(String.trim(said(desk, "win write -i ctl 'new ~/fresh.md'")) == desk:window("fresh.md").id, desk:picture())
    -- A window whose file is gone.
    assert(String.trim(said(desk, "win write fresh.md/ctl put; rm ~/fresh.md; win write -i ctl 'new ~/fresh.md'")) == desk:window("fresh.md").id, desk:picture())
    assert(said(desk, "win write -i fresh.md/tag 'fresh.md |'") == "\n", desk:picture())
    -- A new column, and a program in it by its id.
    local column = String.trim(said(desk, "win write -i page/ctl newcol"))
    assert(column == desk.column_ids[#desk.column_ids], desk:picture())
    local program = String.trim(said(desk, "win run -i --column " .. column .. " echo there"))
    assert(program == desk:text("+echo", "there").id and desk.columns[#desk.columns]![1] == program, desk:picture())
    assert(said(desk, "win run --column x echo no"):find("--column needs the number", 1, true) ~= nil, desk:picture())
    -- Words in a tag do not run.
    assert(said(desk, "win type fresh.md echo typed; win type --slowly practice/plan.md 'a é b'; win cat fresh.md/tag; echo; win cat practice/plan.md/tag"):find("| echo typed\n.*| a é b") ~= nil, desk:picture())
    assert(said(desk, "win type fresh.md \"$(printf 'one\\ndel')\"; win cat fresh.md/tag"):find("| one del", 1, true) ~= nil, desk:picture())
    -- A window without a file, and a program that runs again in a new column.
    assert(String.trim(said(desk, "win write -i ctl 'run +Plan'")) == desk:window("+Plan").id, desk:picture())
    desk:over("+echo")
    assert(String.trim(said(desk, "win run -i --column 9 echo there")) == program, desk:picture())
    -- A comment on the first place of a text.
    said(desk, [[win write practice/plan.md/ctl 'comment {"text":"snacks","words":"which ones?"}'; echo ok]])
    assert(desk:commented("practice/plan.md", "which ones?") == "snacks")
    assert(said(desk, [[win write practice/plan.md/ctl 'comment {"text":"no such words","words":"x"}']]):find("does not contain", 1, true) ~= nil, desk:picture())
  end)
end

local function test_two_programs_of_one_pipe_use_win()
  Desk.run(function(desk)
    desk:line("home.md", "win cat page/tag | win cat page/tag")
    desk:text("+win", "Back Newcol")
  end)
end

--- An app with words of its own in its tag, which shows its events.
local TWO <const> = [[
local Json = require("cosmic.json")
local Win = require("lib.win")
local events = Win.events()
assert(Win.write(Win.own .. "/ctl", "tag +two Stop Start Del Reset |"))
for event in events do
  print(assert(Json.encode(event)))
end
]]

local function test_a_program_gets_the_presses_on_the_words_of_its_tag()
  Desk.run(function(desk)
    desk:line("home.md", "Two")
    desk:commands("+two", "Stop Start Del Reset")
    desk:press("+two", "Start")
    desk:text("+two", '"Start"')
    -- A press is no comment, also if text is selected.
    desk:select("+two", '"press"')
    desk:press("+two", "Reset")
    desk:text("+two", '"Reset"')
    assert(desk:file("+two.marks.svg") == nil, desk:picture())
    desk:select("+two", "")
    -- A line goes to the shell, which replaces the program.
    desk:line("+two", "echo shell")
    desk:text("+two", "shell\n")
    desk:over("+two")
    desk:press("+two", "Start")
    desk:text("+two", "exit 127")
  end, { files = { ["apps/Two/main.tl"] = TWO } })
end

local function test_a_button_in_a_text_runs_its_line_also_with_a_colon()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb b.md")
    desk:follow("b.md", "Say")
    desk:text("+echo", "a: b, 100% c:d\n")
    -- `%ad` is no letter, so the line stays as it is.
    desk:wait("the line with signs", function(): true?
      return if desk:window("b.md").html:find("--format=%25ad%3A%25s", 1, true) ~= nil then true else nil end
    end)
    desk:follow("b.md", "Other")
    desk:text("+printf", "e:f")
    -- The address of a link that is no button is still checked.
    assert(desk:window("b.md").html:find("about:invalid", 1, true) ~= nil, desk:window("b.md").html)
    -- A button in the tag of a window, too.
    desk:line("home.md", "win write b.md/status '[Third](<!date; echo g:h>)'")
    desk:follow("b.md", "Third")
    desk:text("+date", "g:h")
  end, { files = { ["b.md"] = "[Say](<!echo a: b, 100% c:d>)\n\n[Log](<!echo --format=%ad:%s>)\n\n- **[Other](!printf%20e:f)**\n\n[Bad](javascript:x)\n" } })
end

local function test_back_is_a_command_of_the_page()
  Desk.run(function(desk)
    local home = desk:id_of("home.md")
    desk:write("page/ctl", 'jumped {"from":{"id":"' .. home .. '","top":0},"to":{"id":"' .. home .. '","top":0}}')
    desk:line("page", "Back")
    desk:heard("back", function(_): boolean return true end)
    assert(desk:has("+Back") == nil and desk:has("+Errors") == nil, desk:picture())
  end)
end

local function test_a_word_that_a_person_writes_in_a_tag_is_a_button()
  Desk.run(function(desk)
    local id = desk:window("home.md").id
    desk:write(id .. "/tag", "home.md Edit Get ls Del | ")
    desk:press("home.md", "ls")
    desk:text("+ls", "hello.sh")
    desk:press("home.md", "Edit")
    desk:type("home.md", "changed")
    desk:commands("home.md", "View Get ls Del Undo Put")
  end, { files = { ["hello.sh"] = "echo built\n" } })
end

local function test_a_program_that_takes_lines_begins_again_for_a_line()
  Desk.run(function(desk)
    desk:line("home.md", ". ./in.sh")
    desk:wait("the program that takes lines", function(): true?
      local part = desk:has("+in.sh") or desk:has("+.")
      return if part ~= nil and part.state ~= nil and part.state!.input then true else nil end
    end)
    local id = desk:ids()[2]!
    desk:line(id, "Stop")
    desk:text(id, "Stop\n")
    desk:press(id, "Stop")
    desk:over(id)
    desk:line(id, "second")
    local part = desk:text(id, "second\n")
    assert(part.body:find("Stop\n", 1, true) ~= nil, part.body)
    -- What is typed over a selection is a comment, and does not go to the program.
    desk:select(id, "second")
    desk:comment(id, "about this")
    desk:commented(id, "about this")
    assert(part.body:find("about this", 1, true) == nil, part.body)
  end, { files = { ["in.sh"] = "cd /mnt/acme/$winid\necho rawon > consctl\nwhile cat cons; do :; done\n" } })
end

local function test_a_program_that_only_looks_takes_no_line()
  Desk.run(function(desk)
    desk:line("home.md", "win follow home.md")
    desk:wait("the program that looks", function(): true?
      desk:line("home.md", "echo seen")
      return if desk:has("+win") ~= nil then true else nil end
    end)
    desk:text("+echo", "seen")
    desk:text("+win", '"echo seen"')
  end)
end

local function test_a_failure_shows_the_exit_code()
  Desk.run(function(desk)
    desk:line("home.md", "for i in 1 2 3; do echo $i; done; false")
    desk:text("+for", "1\n2\n3\nexit 1\n")
  end)
end

local function test_the_counter_counts()
  Desk.run(function(desk)
    desk:line("home.md", "Counter")
    for n = 0, 2 do
      desk:drawn("+Counter", "Count: " .. tostring(n))
      desk:follow("+Counter", "More")
    end
    desk:drawn("+Counter", "Count: 3")
    -- The program draws this text, so there is nothing to take back.
    desk:commands("+Counter", "Del Stop")
    desk:press("+Counter", "Stop")
    desk:over("+Counter")
  end)
end

--- A program that takes lines until the file of its argument is there.
local EAR <const> = [[
local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Link = require("lib.link")
assert(Link.write(Link.own .. "/ctl", "input"))
print("ready")
while Fs.stat(arg[1]!) == nil do assert(Clock.sleep(Clock.ms(50))) end
]]

local function test_a_hidden_program_that_ends_is_no_receiver_any_more()
  Desk.run(function(desk)
    desk:line("home.md", "Ear " .. desk.home .. "/stop")
    desk:text("+Ear", "ready")
    desk:line("home.md", "New +Plan")
    desk:ctl("+Plan", "line +Ear")
    desk:ctl("+Ear", "hide")
    desk:wait("the receiver", function(): true?
      return if desk:window("+Plan").status:find("+Ear", 1, true) ~= nil then true else nil end
    end)
    -- The program of the windows is at rest, so only the end of this program can wake it.
    assert(Clock.sleep(Clock.seconds(1)))
    desk:put("stop", "x")
    desk:wait("no receiver", function(): true?
      return if desk:window("+Plan").status:find("+Ear", 1, true) == nil then true else nil end
    end)
  end, { files = { ["apps/Ear/main.tl"] = EAR } })
end
