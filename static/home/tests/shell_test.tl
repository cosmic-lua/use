--- The shell in a window that `win` starts, and the console that it uses: what the person types in the text of a program, and the output of that program.

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local String = require("cosmic.string")
local Test = require("cosmic.test")
local Words = require("lib.words")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Starts a shell from the window of home.md, and waits for its first prompt.
local function shell(desk: Desk)
  desk:line("home.md", "win")
  desk:text("+win", "$ ")
end

--- Waits until the text of a window is `text`.
local function reads(desk: Desk, name: string, text: string)
  desk:wait(name .. " with exactly: " .. text, function(): true?
    local part = desk:has(name)
    return if part ~= nil and part.body == text then true else nil end
  end)
end

local function test_one_shell_runs_each_line_and_its_folder_and_variables_last()
  Desk.run(function(desk)
    shell(desk)
    assert(desk:window("+win").state!.console, desk:picture())
    desk:types("+win", "x=5\n")
    reads(desk, "+win", "$ x=5\n$ ")
    desk:types("+win", "mkdir -p proj && cd proj\n")
    -- The name follows the folder.
    reads(desk, "proj/+win", "$ x=5\n$ mkdir -p proj && cd proj\n$ ")
    desk:types("proj/+win", "echo $x; printf é; nope\n")
    reads(desk, "proj/+win", "$ x=5\n$ mkdir -p proj && cd proj\n$ echo $x; printf é; nope\n5\nésh: nope: command not found; run `help` to list commands\n$ ")
    -- `clear` empties the window, and output without a line break gets one before the prompt.
    desk:types("proj/+win", "clear; printf '\\033[31mred\\033[0m'\n")
    reads(desk, "proj/+win", "red\n$ ")
    -- A line after the bar of the tag runs in the same shell.
    desk:line("proj/+win", "echo $x")
    reads(desk, "proj/+win", "red\n$ echo $x\n5\n$ ")
    -- `exit` closes the window.
    desk:types("proj/+win", "exit\n")
    desk:wait("the end of the window", function(): true?
      return if desk:has("proj/+win") == nil then true else nil end
    end)
  end)
end

--- The person types the next line before the host has the output of the last one, so its positions are those of an earlier text.
local function test_a_line_typed_before_the_output_runs()
  Desk.run(function(desk)
    shell(desk)
    reads(desk, "+win", "$ ")
    local id = desk:id_of("+win")
    local on = desk:window("+win").on
    desk:types("+win", "echo aaaaaaaaaaaaaaaaaaaa\n")
    reads(desk, "+win", "$ echo aaaaaaaaaaaaaaaaaaaa\naaaaaaaaaaaaaaaaaaaa\n$ ")
    local typed = "$ echo aaaaaaaaaaaaaaaaaaaa\necho b"
    desk:write(id .. "/body", typed, on)
    desk:write(id .. "/ctl", 'held {"text":"","start":' .. tostring(#typed) .. ',"end":' .. tostring(#typed) .. '}\nenter {"body":true}', on)
    reads(desk, "+win", "$ echo aaaaaaaaaaaaaaaaaaaa\naaaaaaaaaaaaaaaaaaaa\n$ echo b\nb\n$ ")
  end)
end

local function test_enter_runs_the_line_at_the_cursor()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+win", "echo one\n")
    reads(desk, "+win", "$ echo one\none\n$ ")
    -- In a line above: the changed line stays, and runs again at the end, after which the text that waits there stays.
    desk:types("+win", "ech")
    desk:type("+win", "$ echo two\none\n$ ech")
    -- The cursor is in that line, or a word of it is selected.
    desk:select("+win", "two")
    desk:ctl("+win", 'enter {"body":true}')
    reads(desk, "+win", "$ echo two\none\n$ echo two\ntwo\n$ ech")
    desk:types("+win", "o three\n")
    reads(desk, "+win", "$ echo two\none\n$ echo two\ntwo\n$ echo three\nthree\n$ ")
    -- Several lines that are pasted run one after the other, and the last one waits for Enter.
    desk:types("+win", "clear\nfor i in 1 2\ndo echo $i; done\necho w")
    -- The prompt of the second line can come before that line or after it, as in a terminal.
    desk:text("+win", "1\n2\n$ echo w")
    -- Only a line break in the last line runs something. Selected output that goes, or a new line above, runs nothing.
    desk:type("+win", "$ > 1\n\n2\n$ echo w")
    desk:type("+win", "$ \n2\n$ echo w")
    -- The text above can go.
    desk:type("+win", "echo w")
    desk:types("+win", "\n")
    reads(desk, "+win", "echo w\nw\n$ ")
  end)
end

--- A press on a word is a line for the shell, as without a program that follows the events of the window. A line that the shell passes on keeps a sign
--- that is not its own prompt.
local function test_a_press_runs_in_the_shell()
  Desk.run(function(desk)
    shell(desk)
    desk:press("+win", "echo pressed")
    reads(desk, "+win", "$ echo pressed\npressed\n$ ")
    desk:line("home.md", "win cat")
    desk:window("+win2")
    desk:types("+win2", "> quoted\n")
    reads(desk, "+win2", "> quoted\n> quoted\n")
    desk:select("+win2", "quoted")
    desk:ctl("+win2", 'enter {"body":true}')
    reads(desk, "+win2", "> quoted\n> quoted\n> quoted\n> quoted\n")
    -- A program in the shell that follows the events gets the press, and the shell does not.
    desk:put("one.sh", "exec 3< /mnt/acme/$winid/event; echo ready; read -r e <&3; echo got; exec 3<&-\n")
    desk:types("+win", "sh one.sh\n")
    desk:text("+win", "ready")
    desk:press("+win", "echo two")
    reads(desk, "+win", "$ echo pressed\npressed\n$ sh one.sh\nready\ngot\n$ ")
    desk:press("+win", "echo three")
    reads(desk, "+win", "$ echo pressed\npressed\n$ sh one.sh\nready\ngot\n$ echo three\nthree\n$ ")
    -- The end of an output can be a part of a letter.
    desk:line("home.md", "win printf 'abc\\303'")
    desk:text("+win3", "abc\u{FFFD}")
  end)
end

local function test_stop_ends_the_command_and_not_the_shell()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+win", "x=5\n")
    reads(desk, "+win", "$ x=5\n$ ")
    desk:types("+win", "echo begins; sleep 60\n")
    desk:text("+win", "begins\n")
    desk:commands("+win", "Del Stop")
    desk:press("+win", "Stop")
    reads(desk, "+win", "$ x=5\n$ echo begins; sleep 60\nbegins\n\n$ ")
    -- The commands of the tag keep their place, and are dim while they have nothing to do.
    local tag = desk:window("+win").tag
    desk:commands("+win", "Del Stop")
    desk:types("+win", "y")
    desk:commands("+win", "Del Undo Stop")
    desk:press("+win", "Undo")
    desk:commands("+win", "Del Redo Stop")
    desk:press("+win", "Redo")
    desk:types("+win", "=6\n")
    desk:commands("+win", "Del Stop")
    assert(tag:find("Del Undo Redo Stop |", 1, true) ~= nil and desk:window("+win").tag == tag, desk:picture())
    -- A command reads what the person types.
    desk:types("+win", "clear; read y; echo $x $y\n")
    reads(desk, "+win", "")
    desk:types("+win", "six\n")
    reads(desk, "+win", "six\n5 six\n$ ")
  end)
end

local function test_an_app_gets_its_own_window_and_notes_do_not_run()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+win", "Counter\n")
    desk:drawn("+Counter", "Count: 0")
    reads(desk, "+win", "$ Counter\n$ ")
    -- Text for an agent never goes to a shell.
    desk:line("home.md", "+Plan")
    desk:type("+Plan", "echo no")
    desk:press("+Plan", "Send")
    desk:text("+Errors", "there is no agent to receive this")
    assert(desk:window("+win").body == "$ Counter\n$ ", desk:picture())
  end)
end

local function test_a_word_of_the_tag_is_an_app()
  Desk.run(function(desk)
    shell(desk)
    -- In the shell, a word acts for the window of the shell, and shows no window of its own.
    desk:types("+win", "mkdir -p sub; cd sub; New a.txt && echo made\n")
    reads(desk, "sub/+win", "$ mkdir -p sub; cd sub; New a.txt && echo made\nmade\n$ ")
    assert(desk.focused == desk:window("sub/a.txt").id and desk:has("sub/+New") == nil, desk:picture())
    -- A fault shows where the word ran, and the status says it.
    desk:types("sub/+win", "clear; New /proc/none/ || echo no\n")
    desk:text("sub/+win", "no\n$ ")
    -- A window of output keeps its text, and its program goes on.
    desk:line("home.md", "echo kept; sleep 60")
    desk:text("+echo", "kept\n")
    desk:line("+echo", "New sub/b.txt")
    desk:window("sub/b.txt")
    local part = desk:window("+echo")
    assert(part.body == "kept\n" and part.state!.running, desk:picture())
    -- Quick presses keep their order, also if the window goes at once. A name can have signs that a shell reads.
    for i = 1, 5 do
      desk:line("sub/b.txt", "New " .. tostring(i) .. "é'(x)&y.txt ./" .. tostring(i))
    end
    desk:press("sub/b.txt", "Del")
    desk:window("sub/5")
    assert(table.concat(desk:names(), " "):find("sub/1é'(x)&y.txt", 1, true) ~= nil, desk:picture())
    desk:wait("the cursor in the last window", function(): true?
      return if desk.focused == desk:window("sub/5").id then true else nil end
    end)
    -- The same in a folder that is not there yet, and in a column that goes.
    desk:line("home.md", "New none/a.txt")
    desk:line("none/a.txt", "New b.txt")
    desk:line("none/a.txt", "New c.txt")
    desk:press("none/a.txt", "Del")
    desk:window("none/b.txt")
    desk:window("none/c.txt")
    desk:press("page", "Newcol")
    desk:wait("a third column", function(): true?
      return if #desk.columns == 3 then true else nil end
    end)
    desk:line(desk.column_ids[3]!, "New d.txt")
    desk:press(desk.column_ids[3]!, "Delcol")
    desk:window("d.txt")
    -- The words for one window are for the window of the shell.
    desk:line("home.md", "win")
    reads(desk, "+win", "$ ")
    desk:types("+win", "Sort size\n")
    desk:text("+win", "this window does not show a folder\n$ ")
    desk:types("+win", "echo $?\n")
    desk:text("+win", "\n1\n")
    desk:types("+win", "Del\n")
    desk:wait("the end of the shell", function(): true?
      return if desk:has("+win") == nil then true else nil end
    end)
    -- The person's own version comes first.
    desk:line("home.md", [[mkdir -p apps/Newcol; printf 'local Win = require("lib.win")\nWin.acts(Win.from(), "new mine.txt")\n' > apps/Newcol/main.tl]])
    desk:wait("the program", function(): true?
      return if #desk.columns == 2 and (desk:file("apps/Newcol/main.tl") or ""):find("mine.txt\")\n", 1, true) ~= nil then true else nil end
    end)
    desk:press("page", "Newcol")
    desk:window("mine.txt")
    assert(#desk.columns == 2, desk:picture())
  end)
end

local function test_output_with_carriage_returns_and_undo_keep_what_is_typed()
  Desk.run(function(desk)
    shell(desk)
    -- Each `\r` starts the line again. The field of the page has only `\n`, so with another text here, output would run as a line.
    desk:types("+win", "clear; sleep 0.5; printf '10%%\\r'; printf '90%%\\rtouch bad\\r'; sleep 0.2; printf '\\nab\\n'\n")
    desk:types("+win", "a")
    desk:types("+win", "b")
    reads(desk, "+win", "touch bad\nab\n$ ab")
    -- `Undo` takes back what the person typed, also when the output begins with the same words.
    desk:press("+win", "Undo")
    reads(desk, "+win", "touch bad\nab\n$ ")
    desk:press("+win", "Redo")
    reads(desk, "+win", "touch bad\nab\n$ ab")
    -- The page is many updates behind.
    desk:type("+win", "touch bad\nab\n$ for i in $(seq 1 100); do echo $i; sleep 0.002; done")
    desk:types("+win", "\n")
    desk:types("+win", "o")
    local old = desk:window("+win")
    local text, on = old.body, old.on
    local last = desk:text("+win", "\n100\n$ o").body
    desk:type("+win", text .. "k", on)
    reads(desk, "+win", last .. "k")
    desk:type("+win", text:sub(1, -2), on)
    reads(desk, "+win", last:sub(1, -2))
  end)
end

local function test_an_old_text_of_the_page_runs_nothing()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+win", "echo one; echo é > made\n")
    reads(desk, "+win", "$ echo one; echo é > made\none\n$ ")
    local text = desk:window("+win").body
    desk:types("+win", "rm made; clear; echo two\n")
    reads(desk, "+win", "two\n$ ")
    desk:type("+win", text .. "k", 0)
    desk:types("+win", "\n")
    desk:text("+win", "to list commands\n$ ")
    assert(desk:file("made") == nil, desk:picture())
    -- What replaces all selected text is typed text.
    desk:type("+win", "e")
    desk:types("+win", "cho hi\n")
    reads(desk, "+win", "echo hi\nhi\n$ ")
    -- A long text of characters of three bytes loses its first half, and no more.
    desk:types("+win", "clear; yes 日本語日本語日本語日本語 | head -30000; echo END\n")
    desk:text("+win", "END\n$ ")
    assert(#desk:window("+win").body > 400000, tostring(#desk:window("+win").body))
  end)
end

local function test_a_text_that_comes_back_runs_nothing()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+win", "echo x >> made; echo end\n")
    reads(desk, "+win", "$ echo x >> made; echo end\nend\n$ ")
    local text = desk:window("+win").body
    -- `Undo` of the tag, then that of the browser, which writes the whole text.
    desk:type("+win", "$ ")
    desk:press("+win", "Undo")
    reads(desk, "+win", text)
    desk:type("+win", "$ ")
    desk:type("+win", text)
    desk:types("+win", "cat made")
    desk:types("+win", "\n")
    reads(desk, "+win", text .. "cat made\nx\n$ ")
  end)
end

--- Presses a key of the completion with the cursor `back` letters before the end of the last line, and returns that line and the matches.
local function tab(desk: Desk, how: string, back?: integer): string
  desk:settle()
  local part = desk:window("+win")
  local line = part.body:match("[^\n]*$") or ""
  desk:write(part.id .. "/ctl", "complete " .. assert(Json.encode({ at = #line - (back or 0), how = how, tag = line, body = true })))
  desk:settle()
  local matches = part.status:gsub("<a[^>]*>(.-)</a>", "%1")
  return (part.body:match("[^\n]*$") or "") .. "[" .. matches .. "]"
end

local function test_tab_completes_the_line()
  Desk.run(function(desk)
    shell(desk)
    local function is(got: string, wanted: string)
      assert(got == wanted, "is " .. got .. ", not " .. wanted .. "\n" .. desk:picture())
    end
    desk:types("+win", "mkdir d; touch d/plan.md d/plane.md 'my file'; clear\n")
    reads(desk, "+win", "$ ")
    desk:types("+win", "ls d/p")
    is(tab(desk, "next"), "$ ls d/plan[plan.md plane.md]")
    is(tab(desk, "next"), "$ ls d/plan.md[<b>plan.md</b> plane.md]")
    is(tab(desk, "last"), "$ ls d/plane.md[<b>plane.md</b> plan.md]")
    is(tab(desk, "back"), "$ ls d/p[]")
    is(tab(desk, "next"), "$ ls d/plan[plan.md plane.md]")
    desk:follow("+win", "plane.md")
    is(tab(desk, "end"), "$ ls d/plane.md []")
    -- Typing ends the list. The line then runs, and nothing before did.
    desk:types("+win", "d/pl")
    is(tab(desk, "next"), "$ ls d/plane.md d/plan[plan.md plane.md]")
    desk:types("+win", "e")
    is(tab(desk, "next"), "$ ls d/plane.md d/plane.md []")
    desk:types("+win", "\n")
    reads(desk, "+win", "$ ls d/plane.md d/plane.md \nd/plane.md\nd/plane.md\n$ ")
    -- `Undo` takes back the completion and ends the list.
    desk:types("+win", "ls d/p")
    is(tab(desk, "next"), "$ ls d/plan[plan.md plane.md]")
    desk:press("+win", "Undo")
    desk:wait("the text before the completion", function(): true?
      local its = desk:window("+win")
      return if its.status == "" and String.ends_with(its.body, "$ ls d/p") then true else nil end
    end)
    -- Output and the prompt that come before the line leave the list as it is.
    desk:type("+win", "$ sleep 1")
    desk:types("+win", "\n")
    desk:types("+win", "ls d/p")
    is(tab(desk, "next"), "ls d/plan[plan.md plane.md]")
    desk:text("+win", "$ ls d/plan")
    is(tab(desk, "next"), "$ ls d/plan.md[<b>plan.md</b> plane.md]")
    desk:types("+win", "\n")
    reads(desk, "+win", "$ sleep 1\n$ ls d/plan.md\nd/plan.md\n$ ")
    -- A folder whose name the tag cannot show, and then one that it can.
    desk:types("+win", "mkdir 'a b'; touch 'a b/inner'; cd 'a b'; clear\n")
    reads(desk, "+win", "$ ")
    desk:types("+win", "ls inn")
    is(tab(desk, "next"), "$ ls inner []")
    desk:types("+win", "\n")
    desk:types("+win", "cd ..; clear\n")
    reads(desk, "+win", "$ ")
    desk:types("+win", "ls d/plan.")
    is(tab(desk, "next"), "$ ls d/plan.md []")
    desk:types("+win", "\n")
    -- A command of the shell, but none of the window. The word can be in the middle.
    desk:types("+win", "sha25 my")
    is(tab(desk, "next", 3), "$ sha256sum my[]")
    is(tab(desk, "next"), "$ sha256sum my\\ file []")
    is(tab(desk, "next", 20), "$ sha256sum my\\ file []")
    desk:press("+win", "Undo")
    desk:types("+win", " | Mo")
    assert(tab(desk, "next"):find("Mo[More Move]", 1, true) ~= nil, desk:picture())
  end)
end

local function test_many_pasted_lines_run()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+win", "n=0\n" .. ("n=$((n+1))\n"):rep(1000) .. "echo total $n\n")
    desk:text("+win", "total 1000\n$ ")
  end)
end

--- A program that prints each line that it gets.
local LOUD <const> = [[
local Fs = require("cosmic.fs")
local Win = require("lib.win")
local cons = assert(Fs.open_read(Win.AT .. "/" .. Win.own .. "/cons"))
print("ready")
while true do
  local line = cons:read(4096)
  if line == nil then break end
  if line ~= false then print("<" .. line:gsub("\n", "") .. ">") end
end
]]

local function test_output_that_comes_while_the_person_types_stays()
  Desk.run(function(desk)
    desk:starts("Loud")
    desk:text("+Loud", "ready\n")
    desk:types("+Loud", "ab")
    local on = desk:window("+Loud").on
    -- The page has the text without this output when the person goes on.
    desk:line("home.md", "echo one >> " .. desk:at("+Loud") .. "/body")
    reads(desk, "+Loud", "ready\none\n<one>\nab")
    desk:type("+Loud", "ready\nabc", on)
    reads(desk, "+Loud", "ready\none\n<one>\nabc")
    desk:type("+Loud", "ready\nabcd\n", on, 1)
    reads(desk, "+Loud", "ready\none\n<one>\nabcd\n<abcd>\n")
    -- The same holds for a change above the output, and for a file that a program changes.
    local now = desk:window("+Loud").on
    desk:line("home.md", "echo two >> " .. desk:at("+Loud") .. "/body")
    reads(desk, "+Loud", "ready\none\n<one>\nabcd\n<abcd>\ntwo\n<two>\n")
    desk:type("+Loud", "one\n<one>\nabcd\n<abcd>\n", now)
    reads(desk, "+Loud", "one\n<one>\nabcd\n<abcd>\ntwo\n<two>\n")
    desk:line("home.md", "New a.txt")
    desk:type("a.txt", "one\ntwo\n")
    desk:line("home.md", "printf '%s\\n' 'one two three' > " .. desk:at("a.txt") .. "/body")
    local file = desk:text("a.txt", "three").on
    desk:line("home.md", "printf '%s\\n' 'zero one two three' > " .. desk:at("a.txt") .. "/body")
    desk:text("a.txt", "zero")
    desk:type("a.txt", "one two three four", file)
    reads(desk, "a.txt", "zero one two three four")
  end, { files = { ["apps/Loud/main.tl"] = LOUD } })
end

local function test_a_shell_that_ended_starts_again_for_a_line()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+win", "kill -9 $PPID\n")
    desk:over("+win")
    local text = desk:window("+win").body
    if not String.ends_with(text, "\n") then text = text .. "\n" end
    desk:types("+win", (if text == desk:window("+win").body then "" else "\n" end))
    desk:types("+win", "echo again\n")
    desk:text("+win", "echo again\nagain\n$ ")
    -- The same after a new start of the page, with the old text.
    local after = Desk.again(desk)
    after:types("+win", "echo and again\n")
    after:text("+win", "again\n$ echo and again\nand again\n$ ")
    after:close()
  end)
end

local function test_the_words_that_need_the_page_are_apps_too()
  Desk.run(function(desk)
    shell(desk)
    -- In the shell, they are for its window.
    desk:types("+win", "Look echo; More; Column 1; Map\n")
    local id = desk:window("+win").id
    desk:heard("does", function(said): boolean return said.how == "Look echo" and said.id == id end)
    desk:heard("does", function(said): boolean return said.how == "More" end)
    desk:heard("focus", function(said): boolean return said.id == desk:window("home.md").id end)
    desk:heard("map", function(): boolean return true end)
    desk:types("+win", "Column 9 || echo no\n")
    desk:text("+win", "write a number from 1 to 2, or the name of a column\nno\n")
    -- An own app with the name of the app of the words changes nothing for them.
    desk:put("apps/word/main.tl", "print('mine')\n")
    desk:types("+win", "Back extra\n")
    desk:text("+win", "Back takes no other words")
    -- A person's own version comes first. The page knows it, so its key and a press on it come to the program too.
    desk:line("home.md", [[mkdir -p apps/Next; printf 'print("my own next")\n' > apps/Next/main.tl]])
    desk:heard("shortcuts", function(said): boolean
      return table.concat(said.own or {}, " ") == "Next word"
    end)
    desk:press("home.md", "Next")
    desk:text("+Next", "my own next")
  end)
end

local function test_each_word_works_in_each_tag()
  for _, one in ipairs(Words.ALL) do
    assert(Words.of(one.like or one.name) ~= nil, one.name)
    assert(one.more == true or one.reads ~= nil or Words.of(one.name .. " and more words") == nil, one.name)
    -- A file of an app would run in its place.
    assert((one.about ~= nil) == (one.name ~= "New") and (Fs.stat("apps/" .. one.name) ~= nil) == (one.name == "New"), one.name)
  end
  Desk.run(function(desk)
    for _, one in ipairs(Words.ALL) do
      local line = one.like or one.name
      for _, place in ipairs({ "window", "column", "page" }) do
        -- The words that close something need a window again.
        if desk:has("home.md") == nil then desk:line("page", "home.md") end
        local column: string = desk.column_ids[1]!
        for i, id in ipairs(desk.column_ids) do
          for _, name in ipairs(desk.columns[i]!) do
            if name == "home.md" then column = id end
          end
        end
        desk:line(if place == "window" then "home.md" elseif place == "column" then column else "page" end, line)
        desk:settle()
        assert(desk:has("+" .. one.name) == nil, line .. " in the tag of the " .. place .. "\n" .. desk:picture())
      end
    end
  end)
end

local function test_a_word_is_for_the_column_or_the_window_around_it()
  Desk.run(function(desk)
    desk:line("home.md", "Newcol")
    assert(#desk.columns == 2, desk:picture())
    desk:line(desk.column_ids[2]!, "New a.txt")
    desk:type("a.txt", "one")
    desk:line("a.txt", "Move 1")
    -- A word for a window is for the last active one.
    desk:line(desk.column_ids[2]!, "Put")
    assert(desk:file("a.txt") == "one", desk:picture())
    desk:line("page", "Undo")
    assert(desk:window("a.txt").body == "", desk:picture())
    desk:line("a.txt", "Move 2")
    -- `Delcol` closes the column of the window, and its windows move.
    desk:line("a.txt", "Delcol")
    assert(#desk.columns == 1 and desk:has("a.txt") ~= nil, desk:picture())
    desk:line(desk.column_ids[1]!, "Del")
    assert(desk:has("a.txt") == nil and desk:has("home.md") ~= nil, desk:picture())
    desk:line("home.md", "Del the last line")
    desk:text("+Del", "Del takes no other words")
  end)
end

local function test_an_app_that_reads_the_window_gets_its_words_from_the_shell()
  Desk.run(function(desk)
    desk:line("home.md", "Here pra* ~")
    desk:text("+Here", "practice " .. desk.home)
    -- A file that a line of the shell changed is read again.
    shell(desk)
    desk:types("+win", "echo one > f.md; plumb f.md; sleep 0.5; echo two > f.md; New f.md\n")
    desk:text("f.md", "two")
    -- A line of `ctl` from a program is only for the part that it names.
    desk:line("home.md", "echo 'do " .. desk.column_ids[1]! .. " del' > /mnt/acme/screens/main/ctl")
    desk:text("+echo", "a command for a window, and not for a column")
    assert(desk:has("home.md") ~= nil, desk:picture())
  end, { files = { ["apps/Here/main.tl"] = 'local Win = require("lib.win")\nassert(Win.from() ~= "")\nprint(table.concat(arg, " "))\n' } })
end

--- A name in a tag is one word, so it cannot show the folder `a b`. The windows there work in it all the same.
local function test_a_folder_with_a_space()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+win", "mkdir d 'a b' 'a|b'; echo in >'a b/same.txt'; echo out >same.txt; cd 'a b'; clear\n")
    reads(desk, "+win", "$ ")
    -- The name of the window of an app is one word too, and its lines run in the folder.
    desk:types("+win", "Counter\n")
    desk:drawn("+Counter", "Count: 0")
    desk:line("+Counter", "ls")
    desk:text("+ls", "same.txt\n")
    assert(desk:window("+ls").body == "same.txt\n", desk:picture())
    desk:line("+ls", "<cat same.txt")
    desk:text("+ls", "same.txt\nin")
    -- Not the file with the same name at home.
    desk:line("+ls", "same.txt")
    desk:text("+Errors", "a b/same.txt: a window cannot show this file")
    -- A new name of the window names its folder.
    local list = desk:window("+ls")
    list.tag = "d/+ls Del | "
    desk:write(list.id .. "/tag", list.tag)
    desk:line("d/+ls", "pwd")
    desk:text("d/+pwd", "/d\n")
    -- The same line from a window at home runs there, also in that window.
    desk:line("home.md", "ls")
    desk:wait("the files at home", function(): true?
      return if (desk:has("+ls") or desk:window("home.md")).body:find("same.txt\nservices/\nviews/", 1, true) ~= nil then true else nil end
    end)
    -- A second shell that comes from there to a folder with a shell gets another name.
    desk:types("+win", "cd ../d; clear\n")
    reads(desk, "d/+win", "$ ")
    desk:line("home.md", "win")
    desk:text("+win", "$ ")
    desk:types("+win", "cd 'a b'; cd ../d; clear\n")
    reads(desk, "d/+win2", "$ ")
    desk:types("d/+win2", "cd '../a|b'; Counter\n")
    desk:wait("the window in a|b", function(): true?
      return if desk:has("d/+Counter") ~= nil then true else nil end
    end)
  end)
end

local function test_up_and_down_bring_back_the_lines()
  Desk.run(function(desk)
    shell(desk)
    --- Presses Up or Down, and checks the text.
    local function past(how: string, wanted: string)
      desk:ctl(desk:id_of("+win"), "past " .. how .. " body")
      desk:settle()
      local body = desk:window("+win").body
      assert(body == wanted, "is " .. body .. ", not " .. wanted)
    end
    past("up", "$ ")
    desk:types("+win", "echo one\n")
    reads(desk, "+win", "$ echo one\none\n$ ")
    desk:types("+win", "echo two\n")
    local before = "$ echo one\none\n$ echo two\ntwo\n$ "
    reads(desk, "+win", before)
    desk:types("+win", "ec")
    past("up", before .. "echo two")
    past("up", before .. "echo one")
    past("up", before .. "echo one")
    past("down", before .. "echo two")
    past("down", before .. "ec")
    -- Nothing ran by that. The line that comes back runs with Enter, and is not in the list twice.
    past("up", before .. "echo two")
    desk:types("+win", "\n")
    reads(desk, "+win", before .. "echo two\ntwo\n$ ")
    past("up", before .. "echo two\ntwo\n$ echo two")
    past("up", before .. "echo two\ntwo\n$ echo one")
    -- A line above that runs again comes back without its prompt.
    desk:type("+win", before .. "echo two\ntwo\n$ ")
    desk:select("+win", "echo one")
    desk:ctl("+win", 'enter {"body":true}')
    reads(desk, "+win", before .. "echo two\ntwo\n$ echo one\none\n$ ")
    past("up", before .. "echo two\ntwo\n$ echo one\none\n$ echo one")
    past("up", before .. "echo two\ntwo\n$ echo one\none\n$ echo two")
    -- The tag has lines of its own.
    desk:ctl(desk:id_of("+win"), "past up")
    desk:settle()
    assert(desk:window("+win").tag:match("| (.*)$") == "win", desk:picture())
  end)
end
