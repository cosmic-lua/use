--- The windows as files (lib/acme.tl): each line of the shell here is one that a program or an agent runs.

local Desk = require("tests.desk")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- The number of the last line that a test ran.
local ran = 0

--- Runs lines of the shell in the folder /mnt/acme without a window, and returns what they printed, once the page shows what they did.
local function sh(desk: Desk, lines: string): string
  ran = ran + 1
  local name = "ran" .. tostring(ran)
  desk:put(name .. ".sh", "cd /mnt/acme || exit\n" .. lines .. "\n")
  -- The first word names the window of this line. The line can still run when its output is there, and a test expects the name +sh to be free.
  desk:line("page", ("true && sh %s.sh > %s.part 2>&1; mv %s.part %s.out"):format(name, name, name, name))
  local out = desk:wait("the end of: " .. lines, function(): string?
    return desk:file(name .. ".out")
  end)
  -- The page hears of a change a moment after the program that made it goes on.
  desk:settle()
  return out
end

local function is(got: string, want: string)
  assert(got == want, "got " .. got .. "\nwant " .. want)
end

--- Waits until the text of a window is `text`.
local function reads(desk: Desk, name: string, text: string)
  desk:wait(name .. " with exactly: " .. text, function(): true?
    local part = desk:has(name)
    return if part ~= nil and part.body == text then true else nil end
  end)
end

local function test_a_program_makes_a_window_and_changes_its_text()
  Desk.run(function(desk)
    local home = desk:window("home.md").id
    is(sh(desk, "ls -d new index event columns screens"), "columns\nevent\nindex\nnew\nscreens\n")
    -- To look around makes no window, and nothing is left of what is refused.
    local before = #desk:ids()
    sh(desk, "ls new; cat new/*; : > new/body")
    assert(sh(desk, "echo nonsense > new/ctl || echo refused"):find("refused\n$") ~= nil)
    assert(#desk:ids() == before, desk:picture())
    is(sh(desk, "exec 3<> new/body; echo mine >&3; read id <&3; cat $id/body; echo del > $id/ctl"), "mine\n")
    sh(desk, "echo hello > new/body")
    local id = desk:wait("the new window", function(): string?
      for _, one in ipairs(desk:ids()) do
        if desk:window(one).body == "hello\n" then return one end
      end
      return nil
    end)
    assert(id:find("^%l%w%w%w%w%w%w%w$") ~= nil and id:find("%d") ~= nil, id)
    is(sh(desk, ("echo two >> %s/body; echo name notes.md > %s/ctl; cat %s/body"):format(id, id, id)), "hello\ntwo\n")
    desk:window("notes.md")
    local index = sh(desk, "cat index")
    assert(index:find('{"id":"' .. id .. '","name":"notes.md","place":"%d%l","characters":10,"changed":true,"tag":"notes.md ') ~= nil, index)
    assert(index:find('{"id":"' .. home .. '","name":"home.md","place":"1[ab]"') ~= nil, index)
    is(sh(desk, ("cd %s; echo -n 2 > addr; cat addr; cat xdata; echo -n zwei > data; cat addr; cat body"):format(id)), "#6,#10\ntwo\n#10\nhello\nzwei")
    -- One write of `edit` holds the place and the text.
    is(sh(desk, ("cd %s; printf '/l+/\\nLL' > edit; printf '$\\n!\\n' > edit; cat body; printf '/nope/\\nx' > edit"):format(id)):match("^heLLo\nzwei!\n") or "", "heLLo\nzwei!\n")
    sh(desk, ("echo clean > %s/ctl"):format(id))
    -- A file that is not there is named, and its window does not stay. A name in the home folder is short.
    assert(sh(desk, "printf 'name no.md\nget\n' > new/ctl"):find("no.md: ", 1, true) ~= nil and desk:has("no.md") == nil)
    sh(desk, "printf \"name $HOME/home.md\nget\n\" > columns/2/new/ctl")
    assert(sh(desk, "cat index"):find("/home.md", 1, true) == nil)
    sh(desk, "echo list.md > new/tag")
    desk:window("list.md")
    is(sh(desk, ("cut -d '\"' -f 4 %s/ctl; grep -c changed %s/ctl"):format(id, id)), id .. "\n0\n")
    -- The person can undo what a program changed.
    desk:press(id, "Undo")
    reads(desk, id, "heLLo\nzwei")
    is(sh(desk, ("echo works 40%% Pushing > %s/status; cat %s/status"):format(id, id)), "works 40% Pushing\n")
    -- No text for `data` deletes what is there.
    is(sh(desk, ("cd %s; echo '#5' > addr; echo -n , > data; echo '#5,#6' > addr; : > data; cat body"):format(id)), "heLLo\nzwei")
    -- `edit` takes commands too, all in one step, or says what it needs.
    is(sh(desk, ("cd %s; printf ',s/L/m/g\n/zwei/d\n' > edit; cat body"):format(id)), "hemmo\n")
    assert(sh(desk, ("echo , > %s/edit"):format(id)):find("this address needs the new text", 1, true) ~= nil)
    assert(sh(desk, ("echo some words > %s/edit"):format(id)):find("write an address", 1, true) ~= nil)
    -- `>` replaces the text and `>>` adds to it.
    is(sh(desk, ("cd %s; echo a > body; echo b >> body; tr a-z A-Z < body > ~/up; cat ~/up > body; sed -i s/B/c/ body; cat body; : > body; cat body"):format(id)), "A\nc\n")
    sh(desk, ("echo del > %s/ctl"):format(id))
    assert(desk:has(id) == nil, desk:picture())
    assert(sh(desk, ("cat %s/body"):format(id)):find("No such file", 1, true) ~= nil)
  end)
end

local function test_a_shell_reads_what_the_person_types_and_what_programs_append()
  Desk.run(function(desk)
    desk:line("home.md", "win")
    reads(desk, "+win", "$ ")
    local id = desk:window("+win").id
    assert(desk:window("+win").state!.console, desk:picture())
    desk:types("+win", "echo one\n")
    reads(desk, "+win", "$ echo one\none\n$ ")
    -- A text of another program runs before the draft, which stays.
    desk:types("+win", "echo dra")
    sh(desk, ("echo 'echo two' >> %s/body"):format(id))
    reads(desk, "+win", "$ echo one\none\n$ echo two\ntwo\n$ echo dra")
    is(sh(desk, ("cat %s/outpoint"):format(id)), "#32\n")
    desk:types("+win", "ft\n")
    reads(desk, "+win", "$ echo one\none\n$ echo two\ntwo\n$ echo draft\ndraft\n$ ")
    -- A change of the text on both sides of the output point keeps its place.
    desk:types("+win", "echo two")
    sh(desk, ("echo ',s/two/2/g' > %s/edit"):format(id))
    reads(desk, "+win", "$ echo one\none\n$ echo 2\n2\n$ echo draft\ndraft\n$ echo 2")
    is(sh(desk, ("cat %s/outpoint"):format(id)), "#47\n")
    desk:types("+win", "\n")
    reads(desk, "+win", "$ echo one\none\n$ echo 2\n2\n$ echo draft\ndraft\n$ echo 2\n2\n$ ")
    -- Several lines at once run one after the other.
    sh(desk, ("printf 'echo a\\necho b\\n' >> %s/body"):format(id))
    -- The second line can come in before or after the answer to the first, as in a terminal.
    desk:text("+win", "b\n$ ")
    desk:types("+win", "exit\n")
    desk:wait("the end of the window", function(): true?
      return if desk:has("+win") == nil then true else nil end
    end)
    -- A single line gets what the person types too, and its window is a plain one after that.
    desk:line("home.md", "win head -n 1 'my file' -")
    desk:types("+win", "typed\n")
    desk:over("+win")
    assert(desk:window("+win").body:find("\ntyped\n", 1, true) ~= nil and not desk:window("+win").state!.console, desk:picture())
  end)
end

--- One write of `edit` is one change, however many places it changes, so the program of the window goes on.
local function test_a_large_edit_is_one_change()
  Desk.run(function(desk)
    desk:line("home.md", "win")
    reads(desk, "+win", "$ ")
    local id = desk:window("+win").id
    desk:types("+win", "seq 3000 | sed 's/.*/x/' | tr -d '\\n'; echo\n")
    desk:text("+win", "x\n$ ")
    desk:types("+win", "echo x")
    is(sh(desk, ("(timeout 2 cat %s/event 2> /dev/null | wc -l > ~/events.txt) & sleep 0.5; echo ',s/x/yy/g' > %s/edit; wait; cat ~/events.txt"):format(id, id)), "1\n")
    local body = desk:window("+win").body
    assert(body:sub(-#"y\n$ echo yy") == "y\n$ echo yy", body:sub(-40))
    desk:types("+win", "\n")
    desk:text("+win", "yy\n$ echo yy\nyy\n$ ")
    -- What replaces the end of the output is output, also the prompt.
    desk:types("+win", "echo hi")
    sh(desk, ("echo ',s/\\$ /# /g' > %s/edit"):format(id))
    desk:types("+win", "\n")
    desk:text("+win", "# echo hi\nhi\n$ ")
    desk:types("+win", "echo ho")
    sh(desk, ("echo ',s/\\$ /%%/g' > %s/edit"):format(id))
    desk:types("+win", "\n")
    desk:text("+win", "%echo ho\nho\n$ ")
    -- The address that the programs share is not for `edit`, and a command without one is for the whole text.
    local made = sh(desk, "exec 3<> new/body; printf 'one\\ntwo\\n' >&3; read id <&3; echo $id"):match("%S+") or ""
    is(sh(desk, ("cd %s; echo 2 > addr; echo s/o/0/g > edit; cat body"):format(made)), "0ne\ntw0\n")
  end)
end

--- What an agent does: it reads one whole text, and answers.
local ANSWERS <const> = [[
cd /mnt/acme/$winid
echo holdon > consctl
echo ready > cons
while text=$(cat cons); do
  printf 'You said: %s\n' "$text" > cons
done
]]

local function test_an_agent_reads_whole_texts_and_two_of_them_write_to_each_other()
  Desk.run(function(desk)
    desk:line("home.md", "sh answers.sh")
    reads(desk, "+sh", "ready\n")
    local id = desk:window("+sh").id
    -- Enter only breaks the line.
    desk:types("+sh", "first\n")
    desk:types("+sh", "second")
    desk:settle()
    is(desk:window("+sh").body, "ready\nfirst\nsecond")
    sh(desk, ("printf 'From +B (window b2):\\nWhat fails?\\n' >> %s/body"):format(id))
    reads(desk, "+sh", "ready\nFrom +B (window b2):\nWhat fails?\nYou said: From +B (window b2):\nWhat fails?\nfirst\nsecond")
    desk:press("+sh", "Send")
    desk:text("+sh", "You said: first\nsecond\n")
    -- Texts that come while the program is busy wait in their order.
    sh(desk, ("echo a >> %s/body; echo b >> %s/body"):format(id, id))
    desk:text("+sh", "You said: a\n")
    desk:text("+sh", "You said: b\n")
  end, { files = { ["answers.sh"] = ANSWERS } })
end

local function test_a_window_out_of_view_works_and_the_view_stays()
  Desk.run(function(desk)
    desk:ctl("page", "newcol")
    desk:ctl("page", "newcol")
    desk:ctl("page", "newcol")
    local last = desk.column_ids[4]!
    sh(desk, "echo column 1 > screens/main/ctl")
    local view = sh(desk, "cat screens/main/view")
    is(view:match("^.-,\"top\"") or "", '{"show":{"columns":2,"windows":3},"first":"' .. desk.column_ids[1]! .. '","top"')
    sh(desk, ("for n in 1 2 3 4 5; do echo $n > columns/%s/new/body; done"):format(last))
    desk:wait("the five windows", function(): true?
      return if #desk.columns[4]! == 5 then true else nil end
    end)
    is(sh(desk, "cat screens/main/view"), view)
    is(sh(desk, "tail -n 1 columns/index"), '{"name":"' .. last .. '","windows":["' .. table.concat(desk.columns[4]!, '","') .. '"]}\n')
    local id = desk.columns[4]![5]!
    is(sh(desk, ("echo more >> %s/body; echo works > %s/status; tail -n 1 columns/%s/%s/body"):format(id, id, last, id)), "more\n")
    is(sh(desk, "cut -d '\"' -f 8 columns/index | tail -n 1"), "works\n")
    is(sh(desk, ("echo move 4 1 > %s/ctl; cat screens/main/view"):format(id)), view)
    is(desk.columns[4]![1]!, id)
    sh(desk, ("echo window %s > screens/main/ctl"):format(desk.columns[4]![5]!))
    is(desk.seen, "3,4")
    assert(sh(desk, "cat screens/main/view"):find('"' .. last .. '":"' .. desk.columns[4]![3]! .. '"', 1, true) ~= nil)
    sh(desk, ("echo move %s 1 > columns/ctl"):format(last))
    is(desk.column_ids[1]!, last)
  end)
end

--- A program that starts within the files reads them there.
local function test_start_within_the_files()
  Desk.run(function(desk)
    desk:line("home.md", "cd /mnt/acme; ls screens")
    reads(desk, "/mnt/acme/+ls", "main/\n")
  end)
end

local function test_columns_are_directories_with_names()
  Desk.run(function(desk)
    local view = sh(desk, "cat screens/main/view")
    sh(desk, "mkdir columns/work; echo one > columns/work/new/body; echo two > columns/work/new/body")
    -- The command can end before the page hears of its windows.
    local work = desk:wait("the two windows", function(): {string}?
      local last = desk.columns[#desk.columns]!
      return if #last == 2 then last else nil end
    end)
    local n = #desk.columns
    is(sh(desk, "tail -n 1 columns/index"), '{"name":"work","windows":["' .. table.concat(work, '","') .. '"]}\n')
    -- The person still sees the same column first.
    is(assert(sh(desk, "cat screens/main/view"):match('"first":"%w+"')), assert(view:match('"first":"%w+"')))
    -- A window moves with `mv`, and keeps its id.
    local home = desk:window("home.md").id
    assert(sh(desk, ("mv columns/1/%s columns/work/; ls columns/work"):format(home)):find(home, 1, true) ~= nil)
    is(desk.columns[n]![3]!, home)
    local moved = sh(desk, ("mv columns/1/%s columns/work/; ls columns/work; cat columns/index"):format(home))
    assert(moved:find(home, 1, true) ~= nil and #desk.columns[n]! == 3, moved)
    is(sh(desk, "mv columns/work columns/play; ls -d columns/play; echo 'move play 1' > columns/ctl; head -n 1 columns/index | cut -d '\"' -f 4"), "columns/play\nplay\n")
    -- A name that is a number or a file here would mean something else.
    assert(sh(desk, "mkdir columns/7"):find("begins with a letter", 1, true) ~= nil)
    assert(sh(desk, "mkdir columns/play"):find("exists", 1, true) ~= nil)
    assert(sh(desk, "mkdir columns/other; mv -T columns/play columns/other"):find("there is a column with this name", 1, true) ~= nil)
    sh(desk, "rmdir columns/other")
    -- A column with the name `page` takes nothing that is for the page.
    sh(desk, "mkdir columns/page; echo 'do page newcol' > screens/main/ctl; rmdir columns/page")
    assert(#desk.columns == n + 1, desk:picture())
    sh(desk, "rmdir columns/" .. tostring(n + 1))
    -- As with `Delcol`, the windows go to the column beside it.
    is(sh(desk, "rmdir columns/play; ls columns | grep play; ls columns/1 | wc -l"), "4\n")
    assert(desk:has(home) ~= nil and #desk.columns == n - 1, desk:picture())
  end)
end

local function test_a_program_gets_the_acts_and_gives_them_back()
  Desk.run(function(desk)
    desk:put("a.txt", "a\n")
    desk:line("home.md", "sh takes.sh")
    desk:text("+sh", "ready")
    local id = desk:window("+sh").id
    desk:press(id, "Fetch")
    desk:text("+sh", "Fetch\n")
    -- It gives this one back, and the window closes.
    desk:press(id, "Del")
    desk:wait("the end of the window", function(): true?
      return if desk:has(id) == nil then true else nil end
    end)
  end, { files = { ["takes.sh"] = [[
cd /mnt/acme/$winid
exec 3< event
echo ready
while read -r event <&3; do
  case $event in
    *Fetch*) echo Fetch ;;
    *) echo "$event" > event ;;
  esac
done
]] } })
end

local function test_a_text_reaches_each_kind_of_window_whole()
  Desk.run(function(desk)
    -- A shell reads lines, and the draft stays.
    desk:line("home.md", "win")
    reads(desk, "+win", "$ ")
    local shell = desk:window("+win").id
    desk:types("+win", "echo dra")
    sh(desk, ("echo 'echo two' >> %s/body"):format(shell))
    reads(desk, "+win", "$ echo two\ntwo\n$ echo dra")
    desk:types("+win", "ft\n")
    reads(desk, "+win", "$ echo two\ntwo\n$ echo draft\ndraft\n$ ")
    desk:line("home.md", "sh answers.sh")
    reads(desk, "+sh", "ready\n")
    local id = desk:window("+sh").id
    -- One redirection is one message, and no text is none.
    sh(desk, ("true >> %s/body; { echo a; echo b; } >> %s/body"):format(id, id))
    reads(desk, "+sh", "ready\na\nb\nYou said: a\nb\n")
    sh(desk, ("echo hello >> %s/body"):format(id))
    desk:text("+sh", "hello\nYou said: ")
    -- What was refused leaves no empty window.
    local before = #desk:ids()
    assert(sh(desk, "printf '\\377' > new/body || echo refused"):find("refused\n$") ~= nil, desk:picture())
    assert(#desk:ids() == before, desk:picture())
    -- A message that the program cannot get any more fails at the end of the writer.
    assert(sh(desk, ("exec 3>> %s/body; echo x >&3; echo del > %s/ctl; exec 3>&-; echo $?"):format(id, id)):find("is closed\n1\n", 1, true) ~= nil)
    -- A character is not cut where a long text is.
    is(sh(desk, [[
head -c 50000 /dev/zero | tr '\0' x | sed 's/x/€/g' > ~/long.txt
wc -c < ~/long.txt
cat ~/long.txt > new/body
for id in $(cut -d '"' -f 4 index); do cat $id/body | cmp -s - ~/long.txt && echo same; done]]), "150000\nsame\n")
  end, { files = { ["answers.sh"] = ANSWERS } })
end

--- A window with `fieldon` has no output point, and `fieldoff` ends the read that waits.
local function test_fieldoff_ends_the_read()
  Desk.run(function(desk)
    desk:put("field.sh", "cd /mnt/acme/$winid; echo fieldon > consctl; echo '#0' > outpoint; (sleep 0.3; echo fieldoff > consctl) & cat cons; echo ended\n")
    desk:line("home.md", "sh field.sh")
    desk:text("+sh", "no output point")
    desk:text("+sh", "ended")
  end)
end

local function test_a_file_window_is_a_file_again_after_the_last_read()
  Desk.run(function(desk)
    local id = desk:window("home.md").id
    sh(desk, ("timeout 0.3 cat %s/cons; echo holdoff > %s/consctl; echo -n '$' > %s/outpoint"):format(id, id, id))
    assert(not desk:window(id).state!.console and desk:window(id).state!.rendered, desk:picture())
    -- In hold mode, a program can read text after text.
    is(sh(desk, ("cd %s; echo holdon > consctl; echo a >> body; echo b >> body; cat cons; cat cons; cat consctl; echo holdoff > consctl"):format(id)), "a\nb\nholdon\nfieldoff\n")
    assert(not desk:window(id).state!.console, desk:picture())
    -- A window cannot show a file that waits, and the page goes on.
    desk:line("home.md", "/mnt/acme/event")
    is(sh(desk, "echo on"), "on\n")
    is(sh(desk, "echo name x.md > new/ctl; grep x.md index | sed 's/.*,\"tag/\"tag/'"), '"tag":"x.md Get Del Undo Redo Put | "}\n')
    assert(sh(desk, ("echo focus > %s/ctl"):format(id)):find("screens/main/ctl", 1, true) ~= nil)
    -- New columns change neither the view nor the active window.
    is(sh(desk, "cat screens/main/view > ~/v; echo newcol > columns/ctl; echo newcol > columns/ctl; diff ~/v screens/main/view && echo same"), "same\n")
  end)
end

local function test_a_program_takes_the_place_that_the_person_selected()
  Desk.run(function(desk)
    desk:line("home.md", "list.md")
    desk:select("list.md", "the hall")
    local id = desk:window("list.md").id
    -- The selection has a file of its own, which leaves the address that the programs share as it is.
    is(sh(desk, ("cd %s; echo '#2' > addr; cat rdsel; echo; cat addr; echo no > rdsel || echo refused"):format(id)):gsub("\n[^\n]*rdsel[^\n]*", ""), "the hall\n#2\nrefused\n")
    is(sh(desk, ("cd %s; echo addr=dot > ctl; cat addr; cat xdata; echo -n it > data; cat body"):format(id)), "#5,#13\nthe hallBook it now\n")
    desk:select("list.md", "")
    is(sh(desk, ("cat %s/rdsel"):format(id)), "")
    sh(desk, ("echo '𝄞 é **zwei Brötchen** ü' > %s/body"):format(id))
    desk:text("list.md", "zwei")
    desk:select("list.md", "zwei Brötchen")
    is(sh(desk, ("cat %s/rdsel"):format(id)), "zwei Brötchen")
  end, { files = { ["list.md"] = "Book the hall now\n" } })
end

local function test_the_selection_of_a_host_that_is_behind_or_refuses()
  Desk.run(function(desk)
    desk:line("home.md", "list.md")
    local id = desk:window("list.md").id
    desk:type("list.md", "Book the hall now\nor later\n")
    desk:select("list.md", "the hall")
    local part = desk:window("list.md")
    desk.late = { dot = part.held!, on = part.on! }
    is(sh(desk, ("cd %s; echo 0 > addr; echo 'two cups' > data; cat rdsel"):format(id)), "the hall")
    desk.late = { error = "this window is not on the page" }
    local said = sh(desk, ("cat %s/rdsel || echo refused"):format(id))
    assert(said:find("this window is not on the page", 1, true) ~= nil and said:find("refused", 1, true) ~= nil, said)
  end, { files = { ["list.md"] = "Book the hall now\n" } })
end

local function test_a_program_reads_texts_and_acts()
  Desk.run(function(desk)
    -- The window comes into view before the program prints.
    desk:line("home.md", "sh both.sh")
    local id = desk:window("+sh").id
    desk:types("+sh", "hi\n")
    desk:text("+sh", "read hi\n")
    desk:press(id, "Fetch")
    desk:text("+sh", '"text":"Fetch"')
  end, { files = { ["both.sh"] = "cd /mnt/acme/$winid\nexec 3< event\nread -r line < cons\necho read $line\ngrep -m 1 press <&3\n" } })
end

local function test_the_event_file_tells_what_opens_and_closes()
  Desk.run(function(desk)
    desk:line("home.md", "sh logs.sh")
    desk:text("+sh", "ready")
    -- The first line is about this window itself.
    desk:text("+sh", '"op":"new","name":"+sh"}\n')
    local id = sh(desk, "exec 3<> new/ctl; echo name x.md >&3; cat <&3"):gsub("\n", "")
    desk:text("+sh", '{"id":"' .. id .. '","op":"new"')
    sh(desk, ("echo del > %s/ctl"):format(id))
    desk:text("+sh", '{"id":"' .. id .. '","op":"del","name":"x.md"}')
    local other = sh(desk, "exec 3<> new/ctl; echo name y.md >&3; cat <&3"):gsub("\n", "")
    is(sh(desk, ("rm -r %s; ls -d %s"):format(other, other)):gsub("^.*: ", ""), "No such file or directory\n")
    desk:text("+sh", '{"id":"' .. other .. '","op":"del","name":"y.md"}')
  end, { files = { ["logs.sh"] = "exec 3< /mnt/acme/event\necho ready\ncat <&3\n" } })
end

--- Each word of `ctl` has one meaning in all files: `show` returns a window that `hide` took away, and `dot=addr` selects.
local function test_one_word_has_one_meaning()
  Desk.run(function(desk)
    sh(desk, "echo 'sleep 60' > ~/long.sh; echo 'run sh long.sh' > new/ctl; exec 3<> new/body; echo one two >&3; read id <&3; echo name two.md > $id/ctl")
    local id = desk:window("two.md").id
    sh(desk, ("echo hide > %s/ctl"):format(id))
    desk:wait("the window is away", function(): true?
      return if desk:has("two.md") == nil then true else nil end
    end)
    sh(desk, ("echo show > %s/ctl"):format(id))
    desk:window("two.md")
    -- The view of the person stays where it is.
    local view = sh(desk, "cat screens/main/view")
    sh(desk, ("echo show > %s/ctl"):format(id))
    assert(sh(desk, "cat screens/main/view") == view)
    sh(desk, ("echo '/two/' > %s/addr; echo dot=addr > %s/ctl"):format(id, id))
    desk:heard("show", function(said): boolean
      return said.id == id and said.from == 4 and said["to"] == 7
    end)
    -- A word of the tags works in each `ctl`, and in `do ID LINE`.
    sh(desk, ("echo 'do New made.md' > %s/ctl; echo 'do %s Del' > screens/main/ctl"):format(id, id))
    desk:window("made.md")
    desk:wait("the window is gone", function(): true?
      return if desk:has("two.md") == nil then true else nil end
    end)
    -- So does one with other words, for the page.
    sh(desk, "echo 'do New there.md' > screens/main/ctl")
    desk:window("there.md")
    sh(desk, "mkdir columns/Next; echo 'do Next delcol' > screens/main/ctl; until [ ! -e columns/Next ]; do sleep 0.05; done")
    assert(sh(desk, "echo 'do Foo' > screens/main/ctl"):find("there is no such word", 1, true) ~= nil)
    -- The numbers of columns and windows are two lines, here as in the tags.
    sh(desk, "printf 'columns 1\\nwindows 2\\n' > screens/main/ctl; until grep -q '\"columns\":1,\"windows\":2' screens/main/view; do sleep 0.05; done")
    assert(sh(desk, "echo 'columns two' > screens/main/ctl"):find("write a line such as columns 3", 1, true) ~= nil)
  end)
end
