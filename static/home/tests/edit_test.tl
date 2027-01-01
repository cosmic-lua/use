--- Changes of a text: commands, Undo and Redo, selections by clicks, and searches.

local Desk = require("tests.desk")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local LIST <const> = "pear\napple\nfig two\napple pie\n"

--- Waits until the window `name` has exactly `text`.
local function is(desk: Desk, name: string, text: string)
  desk:wait(name .. " as: " .. text, function(): true?
    return if desk:window(name).body == text then true else nil end
  end)
end

local function test_undo_redo_and_put_keep_their_place()
  Desk.run(function(desk)
    --- Waits until the window has this tag, and until its commands `dim` have nothing to do.
    local function has(name: string, tag: string, dim: string)
      desk:wait(tag .. " with " .. dim, function(): true?
        local part = desk:has(name)
        return if part ~= nil and String.starts_with(part.tag, tag) and table.concat(part.dim, " ") == dim then true else nil end
      end)
    end
    desk:line("home.md", "plumb l.txt")
    has("l.txt", "l.txt Get Del Undo Redo Put |", "Undo Redo Put")
    desk:type("l.txt", LIST .. "x")
    has("l.txt", "l.txt Get Del Undo Redo Put |", "Redo")
    desk:press("l.txt", "Put")
    has("l.txt", "l.txt Get Del Undo Redo Put |", "Redo Put")
    desk:press("l.txt", "Undo")
    has("l.txt", "l.txt Get Del Undo Redo Put |", "Undo")
    -- A command that someone removed comes back when it has something to do again.
    desk:press("l.txt", "Put")
    has("l.txt", "l.txt Get Del Undo Redo Put |", "Undo Put")
    desk:write(desk:window("l.txt").id .. "/tag", "l.txt |")
    desk:type("l.txt", LIST .. "y")
    has("l.txt", "l.txt Undo Put |", "")
    desk:press("l.txt", "Put")
    has("l.txt", "l.txt Undo Put |", "Put")
    -- With another name, `Put` makes a new file.
    local part = desk:window("l.txt")
    part.tag = "m.txt Undo Put |"
    desk:write(part.id .. "/tag", part.tag)
    has("m.txt", "m.txt Undo Put |", "")
    desk:press("m.txt", "Put")
    has("m.txt", "m.txt Undo Put |", "Put")
    -- A rendered text cannot be typed in, so its tag has only the commands that do something.
    has("home.md", "home.md Source Get Del |", "")
    desk:press("home.md", "Source")
    has("home.md", "home.md View Get Del Undo Redo Put |", "Undo Redo Put")
    desk:press("home.md", "View")
    has("home.md", "home.md Source Get Del |", "")
  end, { files = { ["l.txt"] = LIST } })
end

local function test_a_command_of_the_shell_changes_a_text()
  Desk.run(function(desk)
    desk:line("home.md", "plumb l.txt")
    desk:line("l.txt", "|sort")
    is(desk, "l.txt", "apple\napple pie\nfig two\npear\n")
    desk:commands("l.txt", "Get Del Undo Put")
    desk:press("l.txt", "Undo")
    is(desk, "l.txt", LIST)
    desk:select("l.txt", "two")
    desk:line("l.txt", "|tr a-z A-Z")
    is(desk, "l.txt", "pear\napple\nfig TWO\napple pie\n")
    desk:selected("l.txt", "TWO")
    desk:line("l.txt", "<echo 2")
    is(desk, "l.txt", "pear\napple\nfig 2\napple pie\n")
    desk:select("l.txt", "apple\n")
    desk:line("l.txt", ">wc -l")
    desk:text("+wc", "1\n")
    desk:select("l.txt", "")
    desk:line("l.txt", "|false")
    desk:text("+Errors", "|false: exit 1")
    is(desk, "l.txt", "pear\napple\nfig 2\napple pie\n")
  end, { files = { ["l.txt"] = LIST } })
end

local function test_edit_changes_a_text()
  Desk.run(function(desk)
    desk:line("home.md", "plumb l.txt")
    desk:line("l.txt", "Edit s/apple/kiwi/g")
    is(desk, "l.txt", "pear\nkiwi\nfig two\nkiwi pie\n")
    desk:select("l.txt", "")
    desk:line("l.txt", "Edit 2d")
    is(desk, "l.txt", "pear\nfig two\nkiwi pie\n")
    desk:select("l.txt", "")
    desk:line("l.txt", "Edit x/^./ s/./[&]/")
    is(desk, "l.txt", "[p]ear\n[f]ig two\n[k]iwi pie\n")
    desk:line("l.txt", "Edit /ig/")
    desk:selected("l.txt", "ig")
    desk:line("l.txt", "Edit nonsense")
    desk:text("+Errors", "Edit: there is no command `nonsense`")
    desk:line("l.txt", "Edit")
    desk:text("+Edit", "Source shows the source of the text")
    -- A program does not use the selection of the person.
    desk:line("home.md", "printf '%s\\n' 'edit ,s/[][]//g' > " .. desk:at("l.txt") .. "/ctl")
    is(desk, "l.txt", "pear\nfig two\nkiwi pie\n")
    desk:select("l.txt", "fig")
    desk:line("home.md", "printf '%s\\n' 'edit s/^/- /g' > " .. desk:at("l.txt") .. "/ctl")
    is(desk, "l.txt", "- pear\n- fig two\n- kiwi pie\n- ")
  end, { files = { ["l.txt"] = LIST } })
end

local CATS <const> = "One cat here.\n\nTwo cats there.\n\nA cat again.\n"

local function test_a_typed_line_about_a_selection_is_a_command_or_a_comment()
  Desk.run(function(desk)
    desk:line("home.md", "plumb c.md")
    desk:click("c.md", "here", 2)
    desk:selected("c.md", "here")
    desk:line("c.md", "|tr a-z A-Z")
    desk:text("c.md", "One cat HERE.")
    desk:click("c.md", "there", 2)
    desk:comment("c.md", "Edit the second")
    desk:commented("c.md", "Edit the second")
    -- A line that the person types in the tag itself runs, also if text is selected.
    desk:click("c.md", "again", 2)
    desk:selected("c.md", "again")
    desk:line("c.md", "echo a line")
    desk:text("+echo", "a line")
    desk:line("c.md", "Comments list c.md")
    local all = desk:text("+Comments", "Edit the second").body
    assert(all:find("echo a line", 1, true) == nil and all:find("tr a-z", 1, true) == nil, all)
  end, { files = { ["c.md"] = CATS } })
end

--- `execute` runs the word at a position, without the signs around it: a command of the shell, a file, or a word of the tags.
local function test_execute_runs_the_word()
  Desk.run(function(desk)
    desk:line("home.md", "plumb c.md")
    local function execute(word: string)
      desk:ctl("c.md", "execute " .. tostring(desk:place("c.md", word)))
    end
    execute("uname")
    desk:text("+uname", "Linux")
    execute("d.md")
    desk:text("d.md", "Another")
    desk:line("c.md", "View")
    execute("six")
    desk:text("+six", "six")
    execute("Del")
    desk:wait("the end of c.md", function(): true?
      return if desk:has("c.md") == nil then true else nil end
    end)
  end, { files = { ["c.md"] = "Run `uname`, then d.md, [five six](d.md), then Del.\n", ["d.md"] = "Another text.\n" } })
end

local function test_look_goes_from_match_to_match()
  Desk.run(function(desk)
    desk:line("home.md", "plumb c.md")
    local first, second, third = desk:place("c.md", "cat here"), desk:place("c.md", "cats"), desk:place("c.md", "cat again")
    --- Follows the word at `at`, and checks where the next one is.
    local function look(at: integer, goal: integer, again: string)
      desk:ctl("c.md", "look " .. tostring(at) .. again)
      desk:wait("the match at " .. tostring(goal), function(): true?
        local held = desk:window("c.md").held
        return if held ~= nil and held["start"] == goal and held["text"] == "cat" then true else nil end
      end)
    end
    look(first, second, "")
    look(first, third, " again")
    look(first, first, " again")
    look(first, second, " again")
    -- The page does these commands, however the person gives them. Then `find` searches, and `next` and `previous` go on from the selection.
    for _, words in ipairs({ "Look", "Next", "Previous", "More", "Less", "All", "Run", "Now", "Comment", "Bar" }) do
      desk:line("c.md", words)
      desk:heard("does", function(said): boolean return said.how == words end)
    end
    desk:ctl("c.md", "find 0")
    desk:bar("c.md", "Look again")
    desk:selected("c.md", "again")
    desk:ctl("c.md", "escape")
    desk:select("c.md", "cat")
    for i, goal in ipairs({ second, third, second, first, third, first }) do
      local how = if i >= 3 and i <= 5 then "previous" else "next" end
      desk:ctl("c.md", how)
      desk:wait("match " .. tostring(i) .. " after " .. how, function(): true?
        local held = desk:window("c.md").held
        return if held ~= nil and held["start"] == goal and held["text"] == "cat" then true else nil end
      end)
    end
  end, { files = { ["c.md"] = CATS } })
end

local function test_a_search_in_a_window()
  Desk.run(function(desk)
    desk:line("home.md", "plumb c.txt")
    desk:commands("c.txt", "Get Del")
    --- Checks the status, the selection, the line in the tag and what it is for.
    local function now(status: string, held: string, tag: string, mode: string)
      local its = desk:window("c.txt")
      local seen = its.status .. "/" .. desk:held("c.txt") .. "/" .. its.tag:match("| (.*)$")! .. "/" .. (its.mode or "")
      assert(seen == status .. "/" .. held .. "/" .. tag .. "/" .. mode, seen)
    end
    desk:bar("c.txt", "ls")
    -- The host answers the typed `Look` with its place.
    desk:bar("c.txt", "Look ")
    now("", "", "Look ", "look")
    desk:ctl("c.txt", "find 3")
    desk:bar("c.txt", "Look cat")
    now("2 of 3", "cat", "Look cat", "look")
    desk:ctl("c.txt", "next")
    now("3 of 3", "cat", "Look cat", "look")
    desk:enter("c.txt", '"back":true')
    now("2 of 3", "cat", "Look cat", "look")
    -- The colors go when the cursor leaves the tag, and the line stays.
    desk:ctl("c.txt", "leaves")
    now("", "cat", "Look cat", "look")
    desk:enter("c.txt")
    now("3 of 3", "cat", "Look cat", "look")
    desk:ctl("c.txt", "escape")
    now("", "cat", "ls", "")
    -- Words over the selection are a comment on it, also `Look`. Without words, the line returns.
    desk:ctl("c.txt", "words {}")
    desk:bar("c.txt", "Look ")
    now("", "cat", "Look ", "comment")
    desk:bar("c.txt", "")
    desk:ctl("c.txt", "leaves")
    now("", "cat", "ls", "")
    -- The words of a paste wait for the place too. The line returns also if a new page has the tag.
    desk:write("page/again", "")
    desk:bar("c.txt", "Look cat")
    now("", "cat", "Look cat", "look")
    desk:ctl("c.txt", "find 3")
    now("2 of 3", "cat", "Look cat", "look")
    desk:ctl("c.txt", "escape")
    now("", "cat", "ls", "")
  end, { files = { ["c.txt"] = "cat cat cat\n" } })
end

local function test_undo_takes_back_changes_of_anybody()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.txt")
    desk:commands("a.txt", "Get Del")
    -- What is typed without a pause is one change.
    desk:type("a.txt", "one éa two\nthree\n")
    desk:type("a.txt", "one éab two\nthree\n")
    desk:commands("a.txt", "Get Del Undo Put")
    desk:press("a.txt", "Undo")
    is(desk, "a.txt", "one é two\nthree\n")
    desk:commands("a.txt", "Get Del Redo")
    desk:press("a.txt", "Redo")
    is(desk, "a.txt", "one éab two\nthree\n")
    desk:line("home.md", "printf '%s\\n' 'edit s/three/four/' > " .. desk:at("a.txt") .. "/ctl")
    is(desk, "a.txt", "one éab two\nfour\n")
    desk:press("a.txt", "Undo")
    is(desk, "a.txt", "one éab two\nthree\n")
    -- Get loses what is not saved, and Undo brings it back.
    desk:press("a.txt", "Get")
    is(desk, "a.txt", "one é two\nthree\n")
    desk:press("a.txt", "Undo")
    is(desk, "a.txt", "one éab two\nthree\n")
  end, { files = { ["a.txt"] = "one é two\nthree\n" } })
end

local function test_places_count_in_letters_of_several_bytes()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.txt")
    desk:click("a.txt", "echo", 2)
    desk:selected("a.txt", "echo")
    desk:select("a.txt", "né")
    desk:comment("a.txt", "nice")
    assert(desk:commented("a.txt", "nice") == "né")
  end, { files = { ["a.txt"] = "né 😀 echo done\n" } })
end
