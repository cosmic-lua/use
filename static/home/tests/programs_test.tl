--- Programs and their windows: who gets a line or a press, and how programs talk to one another.

local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Help = require("lib.help")
local String = require("cosmic.string")
local Test = require("cosmic.test")

local Words = require("lib.words")
Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- An app that repeats what it hears, and answers.
local ECHO <const> = [[
local Clock = require("cosmic.clock")
local State = require("lib.state")
local String = require("cosmic.string")
local Win = require("lib.win")
assert(Win.write(Win.own .. "/consctl", "fieldon"))
assert(Win.write(Win.own .. "/ctl", "view"))
Win.resumes()
State.idle()
for said in Win.texts() do
  State.works()
  local name, id, rest = Win.sender(said)
  local text = String.trim(rest or said)
  assert(Clock.sleep(Clock.ms(100)))
  if text == "die" then require("cosmic.proc").exit(3) end
  print((name or "you") .. ": " .. text)
  if id ~= nil and text == "ask" then assert(Win.say(id, "what?")) end
  State.idle()
end
]]

--- Runs a line in the window of home.md, and returns what it printed.
local function said(desk: Desk, words: string): string
  desk:line("home.md", "(" .. words .. ") > said.part 2>&1; mv said.part said")
  local text = desk:wait("the end of " .. words, function(): string? return desk:file("said") end)
  assert(Fs.remove(desk.home .. "/said"))
  desk:settle()
  return text
end

--- An app that sends its words to a window, and shows what it hears.
local SAY <const> = [[
local Win = require("lib.win")
assert(Win.write(Win.own .. "/consctl", "fieldon"))
assert(Win.say(arg[1]!, arg[2]!))
for text in Win.texts() do
  if text:find("^die") ~= nil then require("cosmic.proc").exit(3) end
  print(text)
end
]]

--- An app starts in /use, so it finds the modules in lib/ and its own ones. With lib/win.tl it works in the folder where it was run. A
--- line in a shell that starts such a program without its name does not get the folder where the shell was run.
local function test_an_app_finds_its_modules_from_use()
  Desk.run(function(desk)
    desk:line("home.md", "cd proj; Parts; Plain")
    desk:text("proj/+Parts", "part " .. desk.home .. "/proj\nplain /use\n")
    desk:line("home.md", "cd proj; win")
    desk:text("proj/+win", "$ ")
    desk:types("proj/+win", "cd /use; cosmic apps/Parts/main.tl\n")
    desk:text("/use/+win", "part /use\n")
    assert(Fs.lstat(desk.home .. "/apps/Parts/lib") == nil and Fs.lstat(desk.home .. "/apps/windows/lib") == nil)
  end, { files = {
    ["proj/a.txt"] = "", ["apps/Parts/part.tl"] = 'local record Part\n  word: string\nend\nPart.word = "part"\nreturn Part\n',
    ["apps/Parts/main.tl"] = 'local type _ = require("lib.win")\nlocal Part = require("apps.Parts.part")\nprint(Part.word .. " " .. assert(require("cosmic.sys").getcwd()))\n',
    ["apps/Plain/main.tl"] = 'print("plain " .. assert(require("cosmic.sys").getcwd()))\n',
  } })
end

local function test_programs_write_to_one_another()
  Desk.run(function(desk)
    -- The first one compiles the program. A second one that starts at the same time can wait for that, and says so in its window.
    desk:line("home.md", "Echo")
    -- Two that compile the app at the same time wait for one another, and say so in the window.
    desk:status("+Echo", "idle")
    desk:line("home.md", "Echo")
    desk:wait("both programs", function(): true?
      local one, two = desk:has("+Echo"), desk:has("+Echo2")
      return if one ~= nil and two ~= nil and one.says == "idle" and two.says == "idle" then true else nil end
    end)
    local list = said(desk, "grep idle /mnt/acme/index")
    assert(list:find('"name":"+Echo"', 1, true) ~= nil and list:find('"name":"+Echo2"', 1, true) ~= nil, list)
    said(desk, "echo hi >> " .. desk:at("+Echo2") .. "/body")
    desk:text("+Echo2", "you: hi\n")
    desk:line("+Echo2", "mine")
    desk:text("+Echo2", "you: hi\nyou: mine\n")
    -- An answer goes to the text of the window that sent the message.
    desk:line("home.md", "Tell " .. desk:id_of("+Echo2") .. " ask")
    desk:text("+Echo2", "+Tell: ask")
    desk:text("+Tell", "From +Echo2 (window " .. desk:id_of("+Echo2") .. "):\nwhat?\n")
    -- A program that has failed starts again for the next text.
    desk:line("home.md", "echo die >> " .. desk:at("+Echo") .. "/body")
    desk:text("+Echo", "exit 3")
    desk:line("home.md", "echo back >> " .. desk:at("+Echo") .. "/body")
    desk:text("+Echo", "you: back")
    -- One that has not said how it goes on leaves a plain text.
    desk:line("+Tell", "die")
    desk:over("+Tell")
    assert(desk:window("+Tell").state!.input ~= true, desk:picture())
  end, { files = { ["apps/Echo/main.tl"] = ECHO, ["apps/Tell/main.tl"] = SAY } })
end

local function test_a_program_reads_what_the_person_selected()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:window("s.md")
    local count = 0
    --- Returns the place and the text of what is selected.
    local function selected(): string
      count = count + 1
      local name = "out" .. tostring(count)
      desk:line("home.md", "cd " .. desk:at("s.md") .. "; echo addr=dot > ctl; cat addr xdata > ~/part; mv ~/part ~/" .. name)
      return desk:wait("the file " .. name, function(): string? return desk:file(name) end)
    end
    assert(selected():find("^#%d+\n$") ~= nil, selected())
    -- The window of the person is another one, and the program has not heard of the selection.
    desk:select("s.md", "two cups")
    local its = selected()
    assert(its == "#12,#20\ntwo cups", its)
    desk:line("home.md", "printf 'New\\n\\n# Soup\\n\\nBuy two cups.\\n' > " .. desk:at("s.md") .. "/body")
    desk:text("s.md", "New")
    desk:select("s.md", "two cups")
    assert(selected() == "#17,#25\ntwo cups", selected())
    desk:select("s.md", "")
    assert(selected():find("^#%d+\n$") ~= nil, selected())
  end, { files = { ["s.md"] = "# Soup\n\nBuy two cups.\n" } })
end

--- An app that opens each of its words, and prints the ids of the windows.
local OPENS <const> = [[
local Win = require("lib.win")
for _, name in ipairs(arg) do
  local id, why = Win.open(name)
  print(id or tostring(why))
end
]]

--- An app that types its last word in the tag of the window of its first one.
local TYPES <const> = [[
local Win = require("lib.win")
assert(Win.type(assert(Win.find(arg[1]!)).id, arg[#arg]!, arg[2] == "--slowly"))
]]

local function test_a_program_gets_the_id_of_what_it_opens()
  Desk.run(function(desk)
    local id = String.trim(said(desk, "Opens ~/practice/plan.md"))
    assert(id == desk:window("practice/plan.md").id, desk:picture())
    -- A file that is on the page already, and one that is not there.
    assert(String.trim(said(desk, "Opens ~/practice/plan.md")) == id, desk:picture())
    assert(said(desk, "Opens ~/none.md"):find("none.md", 1, true) ~= nil and desk:has("none.md") == nil, desk:picture())
    -- A new window for a file, and a program in a column by its id.
    said(desk, "printf 'name ~/fresh.md\\n' > /mnt/acme/new/ctl")
    desk:window("fresh.md")
    local column: string = desk.column_ids[#desk.column_ids]!
    local program = String.trim(said(desk, "exec 3<> /mnt/acme/new/ctl; printf 'column " .. column .. "\\nrun echo there\\n' >&3; read -r id <&3; echo $id"))
    assert(program == desk:text("+echo", "there").id, desk:picture())
    -- Words in a tag do not run.
    said(desk, "Types fresh.md 'echo typed'; Types practice/plan.md --slowly 'a é b'")
    assert(said(desk, "cat " .. desk:at("fresh.md") .. "/tag"):find("| echo typed", 1, true) ~= nil, desk:picture())
    assert(said(desk, "cat " .. desk:at("practice/plan.md") .. "/tag"):find("| a é b", 1, true) ~= nil, desk:picture())
    said(desk, "Types fresh.md \"$(printf 'one\\ndel')\"")
    assert(said(desk, "cat " .. desk:at("fresh.md") .. "/tag"):find("| one del", 1, true) ~= nil, desk:picture())
    -- A comment on the first place of a text.
    local plan = desk:at("practice/plan.md")
    said(desk, [[echo 'comment {"text":"snacks","words":"which ones?"}' > ]] .. plan .. "/ctl")
    assert(desk:commented("practice/plan.md", "which ones?") == "snacks")
    assert(said(desk, [[echo 'comment {"text":"no such words","words":"x"}' > ]] .. plan .. "/ctl"):find("does not contain", 1, true) ~= nil, desk:picture())
  end, { files = { ["apps/Opens/main.tl"] = OPENS, ["apps/Types/main.tl"] = TYPES } })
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
    desk:line("home.md", "Comments list; echo end")
    assert(desk:text("+Comments", "end").body == "end\n", desk:picture())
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
    desk:line("home.md", "plumb b.md")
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
    desk:line("home.md", "echo '[Third](<!date; echo g:h>)' > " .. desk:at("b.md") .. "/status")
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
    desk:write(id .. "/tag", "home.md Source Get ls Del | ")
    desk:press("home.md", "ls")
    desk:text("+ls", "hello.sh")
    desk:press("home.md", "Source")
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
  end, { files = { ["in.sh"] = "echo '{\"dir\":\"'$PWD'\",\"argv\":[\".\",\"./in.sh\"]}' > /prog/resume/$winid\ncd /mnt/acme/$winid\necho fieldon > consctl\nwhile cat cons; do :; done\n" } })
end

local function test_a_program_that_only_looks_takes_no_line()
  Desk.run(function(desk)
    desk:line("home.md", "cat /mnt/acme/event")
    desk:wait("the program that looks", function(): true?
      desk:line("home.md", "echo seen")
      return if desk:has("+cat") ~= nil then true else nil end
    end)
    desk:text("+echo", "seen")
    desk:text("+cat", "+echo")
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
local Win = require("lib.win")
assert(Win.write(Win.own .. "/consctl", "fieldon"))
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

--- Returns whether the program in the file `path`, or a module that it requires, answers `--help`.
local function answers(path: string): boolean
  local source = assert(Fs.read(path))
  if source:find("\n *Help%.answer%(%)") ~= nil then return true end
  for module in source:gmatch('require%("(lib%.[%w_]+)"%)') do
    if answers(module:gsub("%.", "/") .. ".tl") then return true end
  end
  return false
end

local function test_each_app_has_help_and_is_in_the_list_of_commands()
  local list = assert(Fs.read("guide/commands.md"))
  for _, name in ipairs(assert(Fs.list("apps"))) do
    local help = assert(Help.of(assert(Fs.read("apps/" .. name .. "/main.tl"))), name .. " has no comment at its start")
    assert(answers("apps/" .. name .. "/main.tl"), name .. " does not answer --help: require lib.win")
    -- The list of `Do` shows the first sentence, so it says what the app does.
    assert(help:find("^%u") ~= nil, name .. ": " .. help)
    -- These are the page, and what does the words of the tags.
    assert(name == "windows" or name == "word" or list:find("`" .. name .. "%f[^%w]") ~= nil, name .. " is not in guide/commands.md")
  end
  for _, one in ipairs(Words.ALL) do
    assert(one.name == "New" or one.about ~= nil, one.name .. " has no help")
    assert(list:find("`" .. one.name .. "%f[^%w]") ~= nil, one.name .. " is not in guide/commands.md")
  end
end

local function test_help_is_the_comment_at_the_start()
  assert(Help.of("local x = 1\n--- Later.\n") == nil)
  assert(Help.of("--- Rolls\n--- a die.\n---\n---     Dice 6   rolls\n---     Dice     asks\n--- After it.\n---\n--- - one\n---   more\n--- - two\n\n--- Not this.\n") ==
      "Rolls a die.\n\n    Dice 6   rolls\n    Dice     asks\nAfter it.\n\n- one more\n- two\n")
end

local function test_help_of_an_app_in_a_tag_a_script_and_a_shell()
  Desk.run(function(desk)
    -- These are words that the page does itself, and some take any words.
    for _, one in ipairs({ { "Del", "Closes the window" }, { "Edit", "Changes the text" }, { "New", "Opens files" }, { "Move", "Moves the window" } }) do
      desk:line("home.md", one[1]! .. " --help")
      desk:text("+" .. one[1]!, one[2]!)
      desk:over("+" .. one[1]!)
    end
    desk:line("page", "Map --help")
    desk:text("+Map", "Shows all windows")
    desk:line("home.md", "Comments --help")
    desk:text("+Comments", "\n    Comments answer ID WORDS ")
    desk:line("home.md", "Bare --help")
    desk:text("+Bare", "Bare has no help.")
    desk:line("home.md", "Mine --help | tr a-z A-Z")
    desk:text("+Mine", "ROLLS A DIE.")
    -- In a shell it prints there, also for an app that has a window of its own.
    desk:line("home.md", "win")
    desk:text("+win", "$ ")
    desk:types("+win", "Mine --help; Look --help\n")
    desk:text("+win", "Rolls a die.\nFinds words in the text")
  end, { files = { ["apps/Bare/main.tl"] = 'local Win = require("lib.win")\nprint(Win.own)\n', ["apps/Mine/main.tl"] = '--- Rolls\n--- a die.\n\nlocal Win = require("lib.win")\nprint(Win.own)\n' } })
end
