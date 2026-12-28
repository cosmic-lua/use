--- Windows on files: new ones, those of a folder, and the kinds of file.

local Desk = require("tests.desk")
local Docs = require("lib.docs")
local Kinds = require("lib.kinds")
local Own = require("lib.own")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

local function test_new_begins_a_file()
  Desk.run(function(desk)
    desk:line("home.md", "New notes.md")
    desk:commands("notes.md", "View Get Put Del")
    desk:type("notes.md", "hello")
    desk:press("notes.md", "Put")
    desk:commands("notes.md", "View Get Undo Del")
    assert(desk:file("notes.md") == "hello", desk:picture())
    desk:line("page", "New deep/er/a.tl b.txt")
    desk:window("deep/er/a.tl")
    desk:window("b.txt")
    desk:line("deep/er/a.tl", "New beside.tl")
    desk:window("deep/er/beside.tl")
    desk:line("home.md", "New lib/app.tl")
    desk:text("lib/app.tl", "---")
    desk:commands("lib/app.tl", "Get Del")
    local count = #desk:ids()
    desk:line("home.md", "New")
    assert(#desk:ids() == count + 1, desk:picture())
    desk:line("home.md", "win write page/ctl new by-win.md")
    desk:window("by-win.md")
    desk:line("home.md", "win plumb none.md")
    desk:text("+Errors", "none.md: there is no such file. To create it, run the line: New none.md")
  end)
end

local PLAN <const> = "# Plan\n\nSee [b](b.md), and sub/c.md:3 too.\n"

local function test_a_window_works_in_the_folder_of_its_name()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb proj/")
    desk:line("proj/", "pwd; ls")
    desk:text("proj/+pwd", "/proj\nb.md\nplan.md\nsub\n")
    desk:follow("proj/", "plan.md")
    desk:follow("proj/plan.md", "b")
    desk:window("proj/b.md")
    desk:follow("proj/plan.md", "sub/c.md:3")
    desk:selected("proj/sub/c.md", "three words here")
    desk:select("proj/plan.md", "too")
    desk:line("proj/plan.md", "why")
    desk:text("proj/+Notes", "[plan.md:3]")
    desk:follow("proj/+Notes", "plan.md:3")
    desk:selected("proj/plan.md", "too")
    desk:select("proj/sub/c.md", "three")
    desk:line("proj/sub/c.md", "below")
    desk:text("proj/sub/+Notes", "below")
    desk:line("proj/b.md", "win plumb gone.md")
    desk:text("proj/+Errors", "gone.md")
  end, { files = { ["proj/plan.md"] = PLAN, ["proj/b.md"] = "other\n", ["proj/sub/c.md"] = "one\ntwo\nthree words here\n" } })
end

local function test_a_folder_is_shown_as_links()
  Desk.run(function(desk)
    -- The name of a folder needs no slash.
    desk:line("home.md", "win plumb proj")
    desk:drawn("proj/", ">sub/</a>")
    desk:line("home.md", "win plumb proj/")
    assert(#desk:ids() == 2, desk:picture())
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
  end, { files = { ["proj/b.sh"] = "echo\n", ["proj/sub/c.md"] = "one\n" } })
end

local function test_a_program_waits_for_a_note_and_takes_it()
  Desk.run(function(desk)
    desk:line("home.md", "win follow page | while read -r one; do echo got; case $one in *'\"kind\":\"body\"'*Notes*) win take +Notes/body; echo TOOK; break;; esac; done")
    desk:wait("the first event for the program", function(): true?
      desk:press("home.md", "Edit")
      desk:press("home.md", "View")
      desk:line("home.md", "echo x")
      return if desk:has("+win") ~= nil then true else nil end
    end)
    desk:select("home.md", "use")
    desk:line("home.md", "hello")
    desk:text("+win", "hello\n\nTOOK")
    assert(desk:window("+Notes").body == "", desk:picture())
    desk:press("+Notes", "Undo")
    desk:text("+Notes", "hello")
  end)
end

local SVG <const> = '<svg xmlns="http://www.w3.org/2000/svg" width="90" height="40"></svg>\n'

local function test_the_file_kinds_says_how_a_file_shows()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb a.svg")
    desk:commands("a.svg", "Edit Get Del")
    desk:drawn("a.svg", "<img")
    desk:press("a.svg", "Edit")
    desk:commands("a.svg", "View Get Del")
    desk:type("a.svg", (SVG:gsub("90", "120")))
    desk:press("a.svg", "View")
    desk:commands("a.svg", "Edit Get Undo Put Del")
    desk:press("a.svg", "Put")
    assert(assert(desk:file("a.svg")):find("120", 1, true) ~= nil, desk:picture())
    desk:line("home.md", "win plumb b.meter")
    desk:commands("b.meter", "Get Del")
    desk:line("home.md", "sed -i 's/^}/  [\".meter\"] = \"meter\",\\n}/' kinds.tl")
    desk:commands("b.meter", "View Get Del")
    desk:press("b.meter", "View")
    desk:drawn("b.meter", "<progress")
    desk:line("home.md", "sed -i 's/^}/  [\".x\"] = \"nothing\",\\n}/' kinds.tl")
    desk:text("+Errors", "there is no view nothing. Write markdown, image, book or the name of a file in views/")
  end, { files = { ["a.svg"] = SVG, ["b.meter"] = "tests 3/4\n" } })
end

local function test_the_folder_of_a_book()
  local all = Kinds.read([[
local kinds: {string: string} = {
  [".md"] = "markdown",
  Novel = "book",
  ["~/Notes/"] = "book",
  ["/docs/"] = "book",
  ["Novel/Poems/"] = "book",
}

return kinds
]]).kinds
  local home = Own.HOME
  local function book(path: string): string
    return Kinds.book(all, path) or ""
  end
  assert(book(home .. "/Novel/1.md") == home .. "/Novel/" and book(home .. "/Novel/more/1.md") == home .. "/Novel/")
  assert(book(home .. "/Novel/Poems/1.md") == home .. "/Novel/Poems/")
  assert(book(home .. "/Notes/a.md") == home .. "/Notes/" and book(Docs.ROOT .. "/x/a.md") == Docs.ROOT .. "/")
  assert(book(home .. "/Novels/1.md") == "" and book(home .. "/1.md") == "")
  assert(book(home .. "/Novel/a.txt") == "" and book(home .. "/Novel/") == "")
  assert(Kinds.of(all, "Novel") == "" and Kinds.of(all, "a.md") == "markdown")
end

local function test_a_folder_becomes_a_book()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb Novel/1.md")
    desk:follow("Novel/1.md", "two")
    assert(desk:window("Novel/2.md").id ~= desk:window("Novel/1.md").id, desk:picture())
    desk:press("Novel/2.md", "Del")
    desk:wait("the end of the window", function(): true?
      return if desk:has("Novel/2.md") == nil then true else nil end
    end)
    -- The program reads both new lines at once, and the tag of the other file shows when.
    desk:line("home.md", "win plumb b.meter")
    desk:commands("b.meter", "Get Del")
    desk:line("home.md", "sed -i 's/^}/  [\"Novel\\/\"] = \"book\",\\n  [\".meter\"] = \"meter\",\\n}/' kinds.tl")
    desk:commands("b.meter", "View Get Del")
    local id = desk:window("Novel/1.md").id
    desk:follow("Novel/1.md", "two")
    assert(desk:window("Novel/2.md").id == id, desk:picture())
    -- Another kind of file gets a window of its own.
    desk:follow("Novel/2.md", "notes")
    assert(desk:window("Novel/a.txt").id ~= id and desk:window("Novel/2.md").id == id, desk:picture())
    -- A folder in the book belongs to it.
    desk:follow("Novel/2.md", "three")
    assert(desk:window("Novel/more/3.md").id == id, desk:picture())
    -- A link can lead out of the book.
    desk:follow("Novel/more/3.md", "out")
    assert(desk:window("b.md").id ~= id and desk:window("Novel/more/3.md").id == id, desk:picture())
    -- The list of a folder is no page.
    desk:line("home.md", "win plumb Novel/")
    desk:follow("Novel/", "1.md")
    assert(desk:window("Novel/1.md").id == id and desk:window("Novel/").id ~= id, desk:picture())
  end, { files = { ["Novel/1.md"] = "[two](2.md)\n", ["Novel/2.md"] = "[notes](a.txt) [three](more/3.md)\n", ["Novel/a.txt"] = "a\n", ["Novel/more/3.md"] = "[out](../../b.md)\n", ["b.md"] = "b\n", ["b.meter"] = "tests 3/4\n" } })
end

local function test_the_windows_are_there_again_after_a_new_start()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb a.txt")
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
    assert(#desk.columns == 2, desk:picture())
    desk:press(desk.column_ids[1]!, "Delcol")
    assert(#desk.columns == 1 and table.concat(desk:names(), " ") == "+echo home.md", desk:picture())
    desk:press(desk.column_ids[1]!, "Delcol")
    assert(#desk:ids() == 0, desk:picture())
    desk:line("page", "home.md")
    desk:drawn("home.md", "<h1>use</h1>")
  end)
end
