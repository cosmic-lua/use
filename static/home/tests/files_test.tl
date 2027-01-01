--- Windows on files: new ones, those of a folder, and the kinds of file.

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Lines = require("lib.lines")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/touch", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- The first `Put` of a window without a name writes one from its text, and the second one stores the text.
local function test_put_names_a_new_window()
  Desk.run(function(desk)
    desk:line("page", "New")
    local id = desk.active
    local function named(body: string, tag: string)
      desk:type(id, body)
      desk:press(id, "Put")
      assert(String.starts_with(desk.parts[id]!.tag, tag), desk.parts[id]!.tag)
    end
    named("\n## Some \u{201c}words\u{201d}, and it's Über!\nmore", "some-words-and-its-Über-2.md ")
    assert(Fs.stat(desk.home .. "/some-words-and-its-Über-2.md") == nil)
    desk:press(id, "Put")
    assert(desk:file("some-words-and-its-Über-2.md")!:find("more", 1, true) ~= nil)
    assert(desk:file("some-words-and-its-Über.md") == "old")
  end, { files = { ["some-words-and-its-Über.md"] = "old" } })
end

local function test_new_begins_a_file()
  Desk.run(function(desk)
    desk:line("home.md", "New notes.md")
    desk:commands("notes.md", "View Get Del Put")
    desk:type("notes.md", "hello")
    desk:press("notes.md", "Put")
    desk:commands("notes.md", "View Get Del Undo")
    assert(desk:file("notes.md") == "hello", desk:picture())
    desk:line("page", "New deep/er/a.tl b.txt")
    desk:window("deep/er/a.tl")
    desk:window("b.txt")
    desk:line("deep/er/a.tl", "New beside.tl")
    desk:window("deep/er/beside.tl")
    desk:line("home.md", "New practice/plan.md")
    desk:text("practice/plan.md", "# ")
    desk:commands("practice/plan.md", "Source Get Del")
    local count = #desk:ids()
    desk:line("home.md", "New")
    assert(#desk:ids() == count + 1, desk:picture())
    desk:line("home.md", "echo 'do page new by-win.md' > /mnt/acme/screens/main/ctl")
    desk:window("by-win.md")
    desk:line("home.md", "plumb none.md")
    desk:text("+plumb", "To create a file, run the line: New none.md")
  end)
end

local function test_columns_line_up()
  assert(Lines.tab("no tab") == 8 and Lines.tab("a\tb\n") == 8 and Lines.tab("12345678\tb\n") == 12)
  assert(Lines.tab("\u{e9}\u{e9}34567890\tb\n") == 12, "letters count, and not bytes")
  assert(Lines.tab("\tJan\tFeb\nall the shops\t1\t2\none\t1\t2\n") == 16, "a table can have an empty cell at the start of a line")
  assert(Lines.tab("a\tthe last cell of a line can be long\n") == 8)
  assert(Lines.tab("name of a thing\t= 1\n\tcode\n") == 8 and Lines.tab("\ta long word\tb\n") == 8, "code keeps its tab stops")
  assert(Lines.tab(("x"):rep(90) .. "\tb\n") == 40 and Lines.tab(("x"):rep(30) .. ("\tb"):rep(6)) == 16)
  Desk.run(function(desk)
    --- Waits until the text of a window has tab stops at each `wanted` letters.
    local function stops(name: string, wanted: integer)
      desk:wait("tab stops at " .. tostring(wanted), function(): true?
        local state = desk:window(name).state
        return if state ~= nil and state.tab == wanted then true else nil end
      end)
    end
    desk:line("home.md", "t.tsv")
    stops("t.tsv", 16)
    desk:type("t.tsv", "a\tb\n")
    stops("t.tsv", 8)
    desk:line("home.md", "cat t.tsv; echo")
    stops("+cat", 16)
  end, { files = { ["t.tsv"] = "twelve chars\tb\nc\td\n" } })
end

local function test_a_log_with_a_damaged_line_opens()
  Desk.run(function(desk)
    desk:line("home.md", "bad.log")
    desk:text("bad.log", "one\nbad \u{10FEFF} byte\n")
    desk:type("bad.log", "one\nbad \u{10FEFF} byte\ntwo \u{e9}\n")
    desk:press("bad.log", "Put")
    desk:commands("bad.log", "Get Del Undo")
    assert(desk:file("bad.log") == "one\nbad \xFF byte\ntwo \u{e9}\n", desk:picture())
    -- A command in `Edit` gets the bytes, and gives bytes.
    desk:line("bad.log", "Edit ,|tr '\\377' '\\376'")
    desk:text("bad.log", "one\nbad \u{10FEFE} byte\ntwo \u{e9}\n")
    desk:line("bad.log", "Edit ,>od -An -tx1 | head -n 1; echo end")
    desk:text("+od", "6f 6e 65 0a 62 61 64 20 fe")
    -- A comment on a file without a window finds its words behind the byte.
    desk:line("home.md", "Comments add shut.log byte 'which?' && Comments ./")
    desk:text("+Comments", "which?")
    -- What is no text says so, and does not run as a command.
    desk:line("home.md", "x.bin")
    desk:text("+Errors", "x.bin: the file is not text")
  end, { files = { ["bad.log"] = "one\nbad \xFF byte\n", ["shut.log"] = "one\nbad \xFF byte\n", ["x.bin"] = "\0\xFF" } })
end

local PLAN <const> = "# Plan\n\nSee [b](b.md), and sub/c.md:3 too.\n"

local function test_a_window_works_in_the_folder_of_its_name()
  Desk.run(function(desk)
    desk:line("home.md", "plumb proj/")
    desk:line("proj/", "pwd; ls")
    desk:text("proj/+pwd", "/proj\nb.md\nplan.md\nsub\n")
    desk:follow("proj/", "plan.md")
    desk:follow("proj/plan.md", "b")
    desk:window("proj/b.md")
    desk:follow("proj/plan.md", "sub/c.md:3")
    desk:selected("proj/sub/c.md", "three words here")
    desk:select("proj/plan.md", "too")
    desk:comment("proj/plan.md", "why")
    desk:line("proj/plan.md", "Comments")
    desk:follow("proj/+Comments", "plan.md:3")
    desk:selected("proj/plan.md", "too")
    desk:select("proj/sub/c.md", "three")
    desk:comment("proj/sub/c.md", "below")
    desk:text("proj/+Comments", "[sub/c.md:3]")
    desk:line("proj/b.md", "plumb gone.md")
    desk:text("proj/+plumb", "gone.md")
  end, { files = { ["proj/plan.md"] = PLAN, ["proj/b.md"] = "other\n", ["proj/sub/c.md"] = "one\ntwo\nthree words here\n" } })
end

local function test_a_folder_is_shown_as_links()
  Desk.run(function(desk)
    -- The name of a folder needs no slash.
    desk:line("home.md", "plumb proj")
    desk:drawn("proj/", ">sub/</a>")
    desk:line("home.md", "plumb proj/")
    assert(#desk:ids() == 2, desk:picture())
    -- Folders are first. A name can contain signs of Markdown.
    local body = desk:window("proj/").body:gsub("%d+%-%d+%-%d+T%d+:%d+:%d+Z", "TIME"):gsub("%(</[^>]-/proj/", "(<")
    assert(body == [[
| [size](<!Sort size>) | [changed](<!Sort changed>) | [name ↑](<!Sort name>) |
| ---: | :--- | :--- |
| 1 item | TIME | [sub/](<sub/>) |
| 1.5K | TIME | [a\_b\*.txt](<a_b*.txt>) |
| 5 | TIME | [b.sh](<b.sh>) |
]], body)
    desk:drawn("proj/", '<td align="right">1.5K</td>')
    desk:drawn("proj/", 'data-short="now"')
    desk:follow("proj/", "a_b*.txt")
    desk:text("proj/a_b*.txt", "xxx")
    -- Such entries do not stop the program.
    assert(Fs.set_mtime(desk.home .. "/proj/b.sh", 15032385535))
    desk:put("proj/bad\xFFname", "")
    desk:press("proj/", "Get")
    desk:text("proj/", "| 5 |  | [b.sh]")
    desk:text("proj/", "/bad%FFname>)")
    assert(Fs.remove(desk.home .. "/proj/bad\xFFname"))
    -- A line that is only `ls` marks folders, but not links and programs.
    desk:line("home.md", "ln -s sub proj/link; chmod +x proj/b.sh; echo made")
    desk:text("+ln", "made")
    desk:line("proj/", "ls")
    desk:text("proj/+ls", "b.sh\nlink\nsub/\n")
    desk:over("proj/+ls")
    desk:line("proj/", "ls nope")
    desk:text("proj/+ls", "exit ")
    desk:over("proj/+ls")
    desk:line("proj/", "ls | cat")
    desk:text("proj/+ls", "b.sh\nlink\nsub\n")
  end, { files = { ["proj/b.sh"] = "echo\n", ["proj/sub/c.md"] = "one\n", ["proj/a_b*.txt"] = ("x"):rep(1536) } })
end

local function test_a_list_of_files_is_sorted_and_filtered()
  Desk.run(function(desk)
    --- Waits until the window `name` lists the entries `wanted`, in that order.
    local function lists(name: string, wanted: string)
      desk:wait(name .. " with the entries " .. wanted, function(): true?
        local part = desk:has(name)
        local found: mut {string} = {}
        for one in (if part ~= nil then part.body else "" end):gmatch("%[([^%]\n]*)%]%(<[^!]") do
          found[#found + 1] = one
        end
        return if table.concat(found, " ") == wanted then true else nil end
      end)
    end
    desk:line("home.md", "touch -d 2020-01-02T03:04:05Z proj/b.md; touch -d 2021-01-02T03:04:05Z proj/c.txt; ln -s none proj/d.md; echo made")
    desk:text("+touch", "made")
    desk:line("home.md", "plumb proj/")
    lists("proj/", "two/ zero/ a.md b.md c.txt d.md")
    desk:follow("proj/", "size")
    lists("proj/", "two/ zero/ c.txt b.md d.md a.md")
    desk:follow("proj/", "size ↓")
    lists("proj/", "zero/ two/ a.md d.md b.md c.txt")
    desk:line("proj/", "Sort name")
    desk:follow("proj/", "name ↑")
    lists("proj/", "zero/ two/ d.md c.txt b.md a.md")
    desk:line("proj/", "Sort")
    desk:text("proj/+Sort", "Sort: write it like this: Sort size")
    desk:line("proj/", "Sort date")
    desk:text("proj/+Errors", "Write size, changed or name")
    -- A name with a `*` lists what fits it, and `Get` keeps the order.
    desk:line("proj/", "*.md")
    lists("proj/*.md", "a.md b.md d.md")
    desk:commands("proj/*.md", "Get Del")
    desk:follow("proj/*.md", "changed")
    desk:put("proj/new.md", "")
    desk:press("proj/*.md", "Get")
    desk:drawn("proj/*.md", ">new.md</a>")
    lists("proj/*.md", "new.md d.md a.md b.md")
    desk:follow("proj/*.md", "b.md")
    desk:window("proj/b.md")
    desk:line("proj/", "New t*o*")
    lists("proj/t*o*", "two/")
    -- `Undo` returns a text that a list replaced, with its name.
    desk:line("home.md", "New proj/plan.txt")
    desk:type("proj/plan.txt", "words")
    desk:line("home.md", "echo 'name proj/t*w*' > " .. desk:at("proj/plan.txt") .. "/ctl")
    desk:press("proj/t*w*", "Get")
    lists("proj/t*w*", "two/")
    desk:follow("proj/t*w*", "size")
    desk:drawn("proj/t*w*", "size ↓")
    desk:press("proj/t*w*", "Undo")
    desk:press("proj/t*w*", "Undo")
    desk:text("proj/plan.txt", "words")
    desk:line("proj/", "a*a.md")
    lists("proj/a*a.md", "")
    desk:line("proj/", ".*")
    lists("proj/.*", ".hidden")
  end, { files = { ["proj/a.md"] = "", ["proj/b.md"] = "12345678", ["proj/c.txt"] = "1234567890", ["proj/.hidden"] = "", ["proj/two/1"] = "", ["proj/two/2"] = "", ["proj/zero/.hidden"] = "" } })
end

local function test_a_program_waits_for_a_comment_and_answers_it()
  Desk.run(function(desk)
    desk:line("home.md", "until [ -e /mnt/marks/index ]; do sleep 0.05; done; cat /mnt/marks/event | while read -r one; do echo got; case $one in *'\"op\":\"new\"'*home.md*) Comments answer $(echo \"$one\" | sed 's/.*\"id\":\"\\([^\"]*\\)\".*/\\1/') hi; break;; esac; done")
    desk:wait("the first event for the program", function(): true?
      desk:line("home.md", [[echo '{"path": "/tmp/other", "on": {"offset": 0, "quote": "a", "before": "", "after": ""}, "text": "x"}' > /mnt/marks/new]])
      return if desk:has("+until") ~= nil then true else nil end
    end)
    desk:select("home.md", "use")
    desk:comment("home.md", "hello")
    desk:commented("home.md", "hi")
  end)
end

local SVG <const> = '<svg xmlns="http://www.w3.org/2000/svg" width="90" height="40"></svg>\n'

local function test_the_file_kinds_says_how_a_file_shows()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.svg")
    desk:commands("a.svg", "Source Get Del")
    desk:drawn("a.svg", "<img")
    desk:press("a.svg", "Source")
    desk:commands("a.svg", "View Get Del")
    desk:type("a.svg", (SVG:gsub("90", "120")))
    desk:press("a.svg", "View")
    desk:commands("a.svg", "Source Get Del Undo Put")
    desk:press("a.svg", "Put")
    assert(assert(desk:file("a.svg")):find("120", 1, true) ~= nil, desk:picture())
    desk:line("home.md", "plumb b.meter")
    desk:commands("b.meter", "Get Del")
    desk:line("home.md", "printf 'local came = require(\"original.kinds\")\\nlocal kinds: {string: string} = {\\n  ...came,\\n  [\".meter\"] = \"meter\",\\n}\\nreturn kinds\\n' > kinds.tl")
    desk:commands("b.meter", "View Get Del")
    desk:press("b.meter", "View")
    desk:drawn("b.meter", "<progress")
    desk:line("home.md", "sed -i 's/^}/  [\".x\"] = \"nothing\",\\n}/' kinds.tl")
    desk:text("+Errors", "there is no view nothing. Write markdown, image or the name of a file in views/")
  end, { files = { ["a.svg"] = SVG, ["b.meter"] = "tests 3/4\n" } })
end

local function test_the_windows_are_there_again_after_a_new_start()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.txt")
    desk:type("a.txt", "one\nmore")
    desk:line("page", "echo of the page")
    desk:text("+echo", "of the page")
    local names, columns = desk:names(), #desk.columns
    local again = Desk.again(desk)
    assert(table.concat(again:names(), " ") == table.concat(names, " ") and #again.columns == columns, again:picture())
    assert(again:window("a.txt").body == "one\nmore", again:picture())
    again:press("a.txt", "Undo")
    assert(again:window("a.txt").body == "one\n", again:picture())
    again:close()
  end, { files = { ["a.txt"] = "one\n" } })
end

local function test_delcol_closes_a_column()
  Desk.run(function(desk)
    desk:line("home.md", "echo hi")
    desk:text("+echo", "hi")
    desk:starts("echo goes; while [ ! -e go ]; do sleep 0.1; done; echo went on", 2)
    desk:text("+echo", "goes\n")
    assert(#desk.columns == 2, desk:picture())
    assert(desk.parts[desk.column_ids[1]!]!.tag:find("^New Delcol |") ~= nil, desk.parts[desk.column_ids[1]!]!.tag)
    desk:press(desk.column_ids[1]!, "Delcol")
    local names = { table.unpack(desk:names()) }
    table.sort(names)
    assert(#desk.columns == 1 and table.concat(names, " ") == "+echo +echo home.md", desk:picture())
    desk:line("home.md", "echo > go")
    desk:text("+echo", "went on")
    desk:press("+echo", "Del")
    desk:press(desk.column_ids[1]!, "Delcol")
    assert(#desk:ids() == 0, desk:picture())
    desk:line("page", "home.md")
    desk:drawn("home.md", "<h1>use</h1>")
  end)
end
