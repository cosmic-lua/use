--- The app Shell, and the console in a window that it uses: what the person types in the text of a program, and the output of that program.

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local String = require("cosmic.string")
local Test = require("cosmic.test")
local Words = require("lib.words")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Starts a Shell from the window of home.md, and waits for its first prompt.
local function shell(desk: Desk)
  desk:line("home.md", "Shell")
  desk:text("+Shell", "$ ")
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
    assert(desk:window("+Shell").state!.console, desk:picture())
    desk:types("+Shell", "x=5\n")
    reads(desk, "+Shell", "$ x=5\n$ ")
    desk:types("+Shell", "mkdir -p proj && cd proj\n")
    -- The name follows the folder.
    reads(desk, "proj/+Shell", "$ x=5\n$ mkdir -p proj && cd proj\n$ ")
    desk:types("proj/+Shell", "echo $x; printf é; nope\n")
    reads(desk, "proj/+Shell", "$ x=5\n$ mkdir -p proj && cd proj\n$ echo $x; printf é; nope\n5\nésh: nope: command not found; run `help` to list commands\n$ ")
    -- `clear` empties the window, and output without a line break gets one before the prompt.
    desk:types("proj/+Shell", "clear; printf '\\033[31mred\\033[0m'\n")
    reads(desk, "proj/+Shell", "red\n$ ")
    -- A line after the bar of the tag runs in the same shell.
    desk:line("proj/+Shell", "echo $x")
    reads(desk, "proj/+Shell", "red\n$ echo $x\n5\n$ ")
    -- `exit` closes the window.
    desk:types("proj/+Shell", "exit\n")
    desk:wait("the end of the window", function(): true?
      return if desk:has("proj/+Shell") == nil then true else nil end
    end)
  end)
end

--- The person types the next line before the host has the output of the last one, so its positions are those of an earlier text.
local function test_a_line_typed_before_the_output_runs()
  Desk.run(function(desk)
    shell(desk)
    reads(desk, "+Shell", "$ ")
    local id = desk:id_of("+Shell")
    local on = desk:window("+Shell").on
    desk:types("+Shell", "echo aaaaaaaaaaaaaaaaaaaa\n")
    reads(desk, "+Shell", "$ echo aaaaaaaaaaaaaaaaaaaa\naaaaaaaaaaaaaaaaaaaa\n$ ")
    local typed = "$ echo aaaaaaaaaaaaaaaaaaaa\necho b"
    desk:write(id .. "/body", typed, on)
    desk:write(id .. "/ctl", 'held {"text":"","start":' .. tostring(#typed) .. ',"end":' .. tostring(#typed) .. '}\nenter {"body":true}', on)
    reads(desk, "+Shell", "$ echo aaaaaaaaaaaaaaaaaaaa\naaaaaaaaaaaaaaaaaaaa\n$ echo b\nb\n$ ")
  end)
end

local function test_enter_runs_the_line_at_the_cursor()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+Shell", "echo one\n")
    reads(desk, "+Shell", "$ echo one\none\n$ ")
    -- In a line above: the changed line stays, and runs again at the end, after which the text that waits there stays.
    desk:types("+Shell", "ech")
    desk:type("+Shell", "$ echo two\none\n$ ech")
    -- The cursor is in that line, or a word of it is selected.
    desk:select("+Shell", "two")
    desk:ctl("+Shell", 'enter {"body":true}')
    reads(desk, "+Shell", "$ echo two\none\n$ echo two\ntwo\n$ ech")
    desk:types("+Shell", "o three\n")
    reads(desk, "+Shell", "$ echo two\none\n$ echo two\ntwo\n$ echo three\nthree\n$ ")
    -- Several lines that are pasted run one after the other, and the last one waits for Enter.
    desk:types("+Shell", "clear\nfor i in 1 2\ndo echo $i; done\necho w")
    reads(desk, "+Shell", "$ > 1\n2\n$ echo w")
    -- Only a line break in the last line runs something. Selected output that goes, or a new line above, runs nothing.
    desk:type("+Shell", "$ > 1\n\n2\n$ echo w")
    desk:type("+Shell", "$ \n2\n$ echo w")
    -- The text above can go.
    desk:type("+Shell", "echo w")
    desk:types("+Shell", "\n")
    reads(desk, "+Shell", "echo w\nw\n$ ")
  end)
end

local function test_stop_ends_the_command_and_not_the_shell()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+Shell", "x=5\n")
    reads(desk, "+Shell", "$ x=5\n$ ")
    desk:types("+Shell", "echo begins; sleep 60\n")
    desk:text("+Shell", "begins\n")
    desk:commands("+Shell", "Del Stop")
    desk:press("+Shell", "Stop")
    reads(desk, "+Shell", "$ x=5\n$ echo begins; sleep 60\nbegins\n\n$ ")
    -- The commands of the tag keep their place, and are dim while they have nothing to do.
    local tag = desk:window("+Shell").tag
    desk:commands("+Shell", "Del Stop")
    desk:types("+Shell", "y")
    desk:commands("+Shell", "Del Undo Stop")
    desk:press("+Shell", "Undo")
    desk:commands("+Shell", "Del Redo Stop")
    desk:press("+Shell", "Redo")
    desk:types("+Shell", "=6\n")
    desk:commands("+Shell", "Del Stop")
    assert(tag:find("Del Undo Redo Stop |", 1, true) ~= nil and desk:window("+Shell").tag == tag, desk:picture())
    -- A command reads what the person types.
    desk:types("+Shell", "clear; read y; echo $x $y\n")
    reads(desk, "+Shell", "")
    desk:types("+Shell", "six\n")
    reads(desk, "+Shell", "six\n5 six\n$ ")
  end)
end

local function test_an_app_gets_its_own_window_and_notes_do_not_run()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+Shell", "Counter\n")
    desk:drawn("+Counter", "Count: 0")
    reads(desk, "+Shell", "$ Counter\n$ ")
    -- Text for an agent never goes to a shell.
    desk:line("home.md", "+Plan")
    desk:type("+Plan", "echo no")
    desk:press("+Plan", "Send")
    desk:text("+Errors", "there is no agent to receive this")
    assert(desk:window("+Shell").body == "$ Counter\n$ ", desk:picture())
  end)
end

local function test_a_word_of_the_tag_is_an_app()
  Desk.run(function(desk)
    shell(desk)
    -- In the shell, a word acts for the window of the shell, and shows no window of its own.
    desk:types("+Shell", "mkdir -p sub; cd sub; New a.txt && echo made\n")
    reads(desk, "sub/+Shell", "$ mkdir -p sub; cd sub; New a.txt && echo made\nmade\n$ ")
    assert(desk.focused == desk:window("sub/a.txt").id and desk:has("sub/+New") == nil, desk:picture())
    -- A fault shows where the word ran, and the status says it.
    desk:types("sub/+Shell", "clear; New /proc/none/ || echo no\n")
    desk:text("sub/+Shell", "no\n$ ")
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
    desk:line("home.md", "Shell")
    reads(desk, "+Shell", "$ ")
    desk:types("+Shell", "Sort size\n")
    desk:text("+Shell", "this window does not show a folder\n$ ")
    desk:types("+Shell", "echo $?\n")
    desk:text("+Shell", "\n1\n")
    desk:types("+Shell", "Del\n")
    desk:wait("the end of the shell", function(): true?
      return if desk:has("+Shell") == nil then true else nil end
    end)
    -- The person's own version comes first.
    desk:line("home.md", [[mkdir -p apps/Newcol; printf 'local Link = require("lib.link")\nLink.does(Link.from, "new mine.txt")\n' > apps/Newcol/main.tl]])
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
    desk:types("+Shell", "clear; sleep 0.5; printf '10%%\\r'; printf '90%%\\rtouch bad\\r'; sleep 0.2; printf '\\nab\\n'\n")
    desk:types("+Shell", "a")
    desk:types("+Shell", "b")
    reads(desk, "+Shell", "touch bad\nab\n$ ab")
    -- `Undo` takes back what the person typed, also when the output begins with the same words.
    desk:press("+Shell", "Undo")
    reads(desk, "+Shell", "touch bad\nab\n$ ")
    desk:press("+Shell", "Redo")
    reads(desk, "+Shell", "touch bad\nab\n$ ab")
    -- The page is many updates behind.
    desk:type("+Shell", "touch bad\nab\n$ for i in $(seq 1 100); do echo $i; sleep 0.002; done")
    desk:types("+Shell", "\n")
    desk:types("+Shell", "o")
    local old = desk:window("+Shell")
    local text, on = old.body, old.on
    local last = desk:text("+Shell", "\n100\n$ o").body
    desk:type("+Shell", text .. "k", on)
    reads(desk, "+Shell", last .. "k")
    desk:type("+Shell", text:sub(1, -2), on)
    reads(desk, "+Shell", last:sub(1, -2))
  end)
end

local function test_an_old_text_of_the_page_runs_nothing()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+Shell", "echo one; echo é > made\n")
    reads(desk, "+Shell", "$ echo one; echo é > made\none\n$ ")
    local text = desk:window("+Shell").body
    desk:types("+Shell", "rm made; clear; echo two\n")
    reads(desk, "+Shell", "two\n$ ")
    desk:type("+Shell", text .. "k", 0)
    desk:types("+Shell", "\n")
    desk:text("+Shell", "to list commands\n$ ")
    assert(desk:file("made") == nil, desk:picture())
    -- What replaces all selected text is typed text.
    desk:type("+Shell", "e")
    desk:types("+Shell", "cho hi\n")
    reads(desk, "+Shell", "echo hi\nhi\n$ ")
    -- A long text of characters of three bytes loses its first half, and no more.
    desk:types("+Shell", "clear; yes 日本語日本語日本語日本語 | head -30000; echo END\n")
    desk:text("+Shell", "END\n$ ")
    assert(#desk:window("+Shell").body > 400000, tostring(#desk:window("+Shell").body))
  end)
end

local function test_a_text_that_comes_back_runs_nothing()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+Shell", "echo x >> made; echo end\n")
    reads(desk, "+Shell", "$ echo x >> made; echo end\nend\n$ ")
    local text = desk:window("+Shell").body
    -- `Undo` of the tag, then that of the browser, which writes the whole text.
    desk:type("+Shell", "$ ")
    desk:press("+Shell", "Undo")
    reads(desk, "+Shell", text)
    desk:type("+Shell", "$ ")
    desk:type("+Shell", text)
    desk:types("+Shell", "cat made")
    desk:types("+Shell", "\n")
    reads(desk, "+Shell", text .. "cat made\nx\n$ ")
  end)
end

--- Presses a key of the completion with the cursor `back` letters before the end of the last line, and returns that line and the matches.
local function tab(desk: Desk, how: string, back?: integer): string
  desk:settle()
  local part = desk:window("+Shell")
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
    desk:types("+Shell", "mkdir d; touch d/plan.md d/plane.md 'my file'; clear\n")
    reads(desk, "+Shell", "$ ")
    desk:types("+Shell", "ls d/p")
    is(tab(desk, "next"), "$ ls d/plan[plan.md plane.md]")
    is(tab(desk, "next"), "$ ls d/plan.md[<b>plan.md</b> plane.md]")
    is(tab(desk, "last"), "$ ls d/plane.md[<b>plane.md</b> plan.md]")
    is(tab(desk, "back"), "$ ls d/p[]")
    is(tab(desk, "next"), "$ ls d/plan[plan.md plane.md]")
    desk:follow("+Shell", "plane.md")
    is(tab(desk, "end"), "$ ls d/plane.md []")
    -- Typing ends the list. The line then runs, and nothing before did.
    desk:types("+Shell", "d/pl")
    is(tab(desk, "next"), "$ ls d/plane.md d/plan[plan.md plane.md]")
    desk:types("+Shell", "e")
    is(tab(desk, "next"), "$ ls d/plane.md d/plane.md []")
    desk:types("+Shell", "\n")
    reads(desk, "+Shell", "$ ls d/plane.md d/plane.md \nd/plane.md\nd/plane.md\n$ ")
    -- `Undo` takes back the completion and ends the list.
    desk:types("+Shell", "ls d/p")
    is(tab(desk, "next"), "$ ls d/plan[plan.md plane.md]")
    desk:press("+Shell", "Undo")
    desk:wait("the text before the completion", function(): true?
      local its = desk:window("+Shell")
      return if its.status == "" and String.ends_with(its.body, "$ ls d/p") then true else nil end
    end)
    -- Output and the prompt that come before the line leave the list as it is.
    desk:type("+Shell", "$ sleep 1")
    desk:types("+Shell", "\n")
    desk:types("+Shell", "ls d/p")
    is(tab(desk, "next"), "ls d/plan[plan.md plane.md]")
    desk:text("+Shell", "$ ls d/plan")
    is(tab(desk, "next"), "$ ls d/plan.md[<b>plan.md</b> plane.md]")
    desk:types("+Shell", "\n")
    reads(desk, "+Shell", "$ sleep 1\n$ ls d/plan.md\nd/plan.md\n$ ")
    -- A folder whose name the tag cannot show, and then one that it can.
    desk:types("+Shell", "mkdir 'a b'; touch 'a b/inner'; cd 'a b'; clear\n")
    reads(desk, "+Shell", "$ ")
    desk:types("+Shell", "ls inn")
    is(tab(desk, "next"), "$ ls inner []")
    desk:types("+Shell", "\n")
    desk:types("+Shell", "cd ..; clear\n")
    reads(desk, "+Shell", "$ ")
    desk:types("+Shell", "ls d/plan.")
    is(tab(desk, "next"), "$ ls d/plan.md []")
    desk:types("+Shell", "\n")
    -- A command of the shell, but none of the window. The word can be in the middle.
    desk:types("+Shell", "sha25 my")
    is(tab(desk, "next", 3), "$ sha256sum my[]")
    is(tab(desk, "next"), "$ sha256sum my\\ file []")
    is(tab(desk, "next", 20), "$ sha256sum my\\ file []")
    desk:press("+Shell", "Undo")
    desk:types("+Shell", " | Mo")
    assert(tab(desk, "next"):find("Mo[More Move]", 1, true) ~= nil, desk:picture())
  end)
end

local function test_many_pasted_lines_run()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+Shell", "n=0\n" .. ("n=$((n+1))\n"):rep(3000) .. "echo total $n\n")
    desk:text("+Shell", "total 3000\n$ ")
  end)
end

--- A console that prints a line each time that another window says so.
local LOUD <const> = [[
local Json = require("cosmic.json")
local Link = require("lib.link")
local events = assert(Link.follow(Link.own))
assert(Link.write(Link.own .. "/ctl", "console"))
print("ready")
for event in events do
  if event["kind"] == "line" then print("<" .. (Json.string_of(event["text"]) or "") .. ">") end
end
]]

local function test_output_that_comes_while_the_person_types_stays()
  Desk.run(function(desk)
    desk:line("home.md", "win run Loud")
    desk:text("+Loud", "ready\n")
    desk:types("+Loud", "ab")
    local on = desk:window("+Loud").on
    -- The page has the text without this output when the person goes on.
    desk:line("home.md", "win say +Loud one")
    reads(desk, "+Loud", "ready\n<one>\nab")
    desk:type("+Loud", "ready\nabc", on)
    reads(desk, "+Loud", "ready\n<one>\nabc")
    desk:type("+Loud", "ready\nabcd\n", on, 1)
    reads(desk, "+Loud", "ready\n<one>\nabcd\n<abcd>\n")
    -- The same holds for a change above the output, and for a file that a program changes.
    local now = desk:window("+Loud").on
    desk:line("home.md", "win say +Loud two")
    reads(desk, "+Loud", "ready\n<one>\nabcd\n<abcd>\n<two>\n")
    desk:type("+Loud", "<one>\nabcd\n<abcd>\n", now)
    reads(desk, "+Loud", "<one>\nabcd\n<abcd>\n<two>\n")
    desk:line("home.md", "New a.txt")
    desk:type("a.txt", "one\ntwo\n")
    desk:line("home.md", "win write a.txt/body 'one two three'")
    local file = desk:text("a.txt", "three").on
    desk:line("home.md", "win write a.txt/body 'zero one two three'")
    desk:text("a.txt", "zero")
    desk:type("a.txt", "one two three four", file)
    reads(desk, "a.txt", "zero one two three four")
  end, { files = { ["apps/Loud/main.tl"] = LOUD } })
end

local function test_a_shell_that_ended_starts_again_for_a_line()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+Shell", "kill -9 $PPID\n")
    desk:over("+Shell")
    local text = desk:window("+Shell").body
    if not String.ends_with(text, "\n") then text = text .. "\n" end
    desk:types("+Shell", (if text == desk:window("+Shell").body then "" else "\n" end))
    desk:types("+Shell", "echo again\n")
    desk:text("+Shell", "echo again\nagain\n$ ")
  end)
end

local function test_the_words_that_need_the_page_are_apps_too()
  Desk.run(function(desk)
    shell(desk)
    -- In the shell, they are for its window.
    desk:types("+Shell", "Look echo; More; Column 1; Talk\n")
    local id = desk:window("+Shell").id
    desk:heard("does", function(said): boolean return said.how == "Look echo" and said.id == id end)
    desk:heard("does", function(said): boolean return said.how == "More" end)
    desk:heard("focus", function(said): boolean return said.id == desk:window("home.md").id end)
    desk:heard("talk", function(said): boolean return said.id == id end)
    desk:types("+Shell", "Column 9 || echo no\n")
    desk:text("+Shell", "write a number from 1 to 2\nno\n")
    -- A person's own version comes first. The page knows it, so its key and a press on it come to the program too.
    desk:line("home.md", [[mkdir -p apps/Next; printf 'print("my own next")\n' > apps/Next/main.tl]])
    desk:heard("shortcuts", function(said): boolean
      return table.concat(said.own or {}, " ") == "Next"
    end)
    desk:press("home.md", "Next")
    desk:text("+Next", "my own next")
  end)
end

local function test_each_word_works_in_each_tag()
  for _, one in ipairs(Words.ALL) do
    local line = if one.takes == "must" then one.like else one.name end
    assert((assert(Words.of(line)).name == one.name and Words.of(one.name .. " and more words") == nil) or one.takes ~= "", one.name)
    assert(assert(Fs.read("apps/" .. one.name .. "/main.tl")):find('Link.' .. (if one.name == "New" then "does(" else 'word("' .. one.name .. '")' end), 1, true) ~= nil, one.name)
  end
  Desk.run(function(desk)
    for _, one in ipairs(Words.ALL) do
      local line = if one.takes == "must" then one.like else one.name end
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
    desk:types("+Shell", "echo one > f.md; win plumb f.md; sleep 0.5; echo two > f.md; New f.md\n")
    desk:text("f.md", "two")
    -- A line of `ctl` from a program is only for the part that it names.
    desk:line("home.md", "win write " .. desk.column_ids[1]! .. "/ctl del")
    desk:text("+win", "no such command")
    assert(desk:has("home.md") ~= nil, desk:picture())
  end, { files = { ["apps/Here/main.tl"] = 'local Link = require("lib.link")\nassert(Link.from ~= "")\nprint(table.concat(arg, " "))\n' } })
end

--- A name in a tag is one word, so it cannot show the folder `a b`. The windows there work in it all the same.
local function test_a_folder_with_a_space()
  Desk.run(function(desk)
    shell(desk)
    desk:types("+Shell", "mkdir d 'a b' 'a|b'; echo in >'a b/same.txt'; echo out >same.txt; cd 'a b'; clear\n")
    reads(desk, "+Shell", "$ ")
    -- The name of the window of an app is one word too, and its lines run in the folder.
    desk:types("+Shell", "Counter\n")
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
      return if (desk:has("+ls") or desk:window("home.md")).body:find("same.txt\nsettings.tl", 1, true) ~= nil then true else nil end
    end)
    -- A second shell that comes from there to a folder with a shell gets another name.
    desk:types("+Shell", "cd ../d; clear\n")
    reads(desk, "d/+Shell", "$ ")
    desk:line("home.md", "Shell")
    desk:text("+Shell", "$ ")
    desk:types("+Shell", "cd 'a b'; cd ../d; clear\n")
    reads(desk, "d/+Shell2", "$ ")
    desk:types("d/+Shell2", "cd '../a|b'; Counter\n")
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
      desk:ctl(desk:id_of("+Shell"), "past " .. how .. " body")
      desk:settle()
      local body = desk:window("+Shell").body
      assert(body == wanted, "is " .. body .. ", not " .. wanted)
    end
    past("up", "$ ")
    desk:types("+Shell", "echo one\n")
    reads(desk, "+Shell", "$ echo one\none\n$ ")
    desk:types("+Shell", "echo two\n")
    local before = "$ echo one\none\n$ echo two\ntwo\n$ "
    reads(desk, "+Shell", before)
    desk:types("+Shell", "ec")
    past("up", before .. "echo two")
    past("up", before .. "echo one")
    past("up", before .. "echo one")
    past("down", before .. "echo two")
    past("down", before .. "ec")
    -- Nothing ran by that. The line that comes back runs with Enter, and is not in the list twice.
    past("up", before .. "echo two")
    desk:types("+Shell", "\n")
    reads(desk, "+Shell", before .. "echo two\ntwo\n$ ")
    past("up", before .. "echo two\ntwo\n$ echo two")
    past("up", before .. "echo two\ntwo\n$ echo one")
    -- A line above that runs again comes back without its prompt.
    desk:type("+Shell", before .. "echo two\ntwo\n$ ")
    desk:select("+Shell", "echo one")
    desk:ctl("+Shell", 'enter {"body":true}')
    reads(desk, "+Shell", before .. "echo two\ntwo\n$ echo one\none\n$ ")
    past("up", before .. "echo two\ntwo\n$ echo one\none\n$ echo one")
    past("up", before .. "echo two\ntwo\n$ echo one\none\n$ echo two")
    -- The tag has lines of its own.
    desk:ctl(desk:id_of("+Shell"), "past up")
    desk:settle()
    assert(desk:window("+Shell").tag:match("| (.*)$") == "Shell", desk:picture())
  end)
end
