--- Tab in a tag, which completes the word at the cursor (lib/complete.tl).

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Types `text` as the tag of `name`, with the cursor at the `^` in it. An empty `text` leaves the tag as it is.
local function types(desk: Desk, name: string, text: string)
  local id = desk:id_of(name)
  local tag = text:gsub("%^", "")
  if id == "page" then desk.page_tag = tag else desk.parts[id]!.tag = tag end
  desk:write(id .. "/tag", tag)
end

--- Presses Tab (`next`) or another key of the completion, and returns the tag with a `^` at the cursor, and the matches at its right.
local function key(desk: Desk, name: string, how: string, at?: integer, seen?: string): string
  local id = desk:id_of(name)
  -- Without `at`, the cursor is where the program put it.
  local before = #desk.said
  local from = at
  for i = before, 1, -1 do
    if from == nil and desk.said[i]!.kind == "cursor" then from = desk.said[i]!.to end
  end
  local now = if id == "page" then desk.page_tag else desk.parts[id]!.tag end
  desk:ctl(id, "complete " .. assert(Json.encode({ at = from or 0, tag = seen or now, how = how })))
  local tag = if id == "page" then desk.page_tag else desk.parts[id]!.tag end
  local cursor = from or 0
  for i = before + 1, #desk.said do
    if desk.said[i]!.kind == "cursor" then cursor = assert(desk.said[i]!.to) end
  end
  local status = if id == "page" then desk.page_status else desk.parts[id]!.status end
  local shown: mut {string} = {}
  for name_of, inside in status:gmatch('<a href="!Complete (%d+)" [^>]*>(.-)</a>') do
    shown[#shown + 1] = name_of .. ":" .. inside
  end
  return tag:sub(1, cursor) .. "^" .. tag:sub(cursor + 1) .. " [" .. table.concat(shown, " ") .. "]"
end

--- Types `text` in the tag of `name`, presses Tab, and checks the result.
local function tab(desk: Desk, name: string, text: string, wanted: string, asking?: boolean)
  local id = desk:id_of(name)
  if asking == true then desk:ctl(id, "words {}") end
  types(desk, id, text)
  local is = key(desk, id, "next", assert(text:find("^", 1, true)) - 1)
  assert(is == wanted, text .. "\n is     " .. is .. "\n wanted " .. wanted)
end

local FILES <const>: {string: string | false} = { ["sub/plan.md"] = "", ["sub/plane.md"] = "", ["sub/deep/x.txt"] = "", ["sub/my file.txt"] = "", ["sub/zeta.txt"] = "zeta", ["sub/.hidden"] = "", ["sub/it's"] = "", ["sub/bad\xffa"] = "" }

local function test_a_word_becomes_a_command_a_file_or_a_window()
  Desk.run(function(desk)
    desk:line("home.md", "New sub/zeta.txt")
    local id = desk:window("sub/zeta.txt").id
    -- One match gets a space, and a folder a slash.
    tab(desk, id, "sub/zeta.txt Del | New z^", "sub/zeta.txt Del | New zeta.txt ^ []")
    tab(desk, id, "sub/zeta.txt Del | New de^ b", "sub/zeta.txt Del | New deep/^ b []")
    tab(desk, id, "sub/zeta.txt Del | cat deep/^", "sub/zeta.txt Del | cat deep/x.txt ^ []")
    tab(desk, id, "sub/zeta.txt Del | cat ~/sub/z^", "sub/zeta.txt Del | cat ~/sub/zeta.txt ^ []")
    -- A line of the shell can hold a name with a space, and `New` cannot.
    tab(desk, id, "sub/zeta.txt Del | cat m^", "sub/zeta.txt Del | cat my\\ file.txt ^ []")
    tab(desk, id, "sub/zeta.txt Del | cat my\\ f^", "sub/zeta.txt Del | cat my\\ file.txt ^ []")
    tab(desk, id, "sub/zeta.txt Del | New m^", "sub/zeta.txt Del | New m^ []")
    tab(desk, id, "sub/zeta.txt Del | cat .h^", "sub/zeta.txt Del | cat .hidden ^ []")
    tab(desk, id, "sub/zeta.txt Del | ./it^", "sub/zeta.txt Del | ./it\\'s ^ []")
    -- Upper and lower case count only if there is a choice.
    tab(desk, id, "sub/zeta.txt Del | cat Z^", "sub/zeta.txt Del | cat zeta.txt ^ []")
    -- The first word is a command: of the window, a program, or one of the shell. After a pipe there is another one.
    tab(desk, id, "sub/zeta.txt Del | Colu^", "sub/zeta.txt Del | Column ^ []")
    tab(desk, id, "sub/zeta.txt Del | Count^", "sub/zeta.txt Del | Counter ^ []")
    tab(desk, id, "sub/zeta.txt Del | sha25^", "sub/zeta.txt Del | sha256sum ^ []")
    tab(desk, id, "sub/zeta.txt Del | cat zeta.txt | sha25^", "sub/zeta.txt Del | cat zeta.txt | sha256sum ^ []")
    tab(desk, id, "sub/zeta.txt Del | zet^", "sub/zeta.txt Del | zeta.txt ^ []")
    tab(desk, id, "sub/zeta.txt Del Undo Loo^ | x", "sub/zeta.txt Del Undo Look^ | x []")
    -- The name of the window, from the home folder.
    tab(desk, id, "sub/plan.^ Del |", "sub/plan.md^ Del | []")
    -- A window with a plus.
    desk:line("home.md", "+Nouns")
    desk:window("+Nouns")
    tab(desk, "home.md", "home.md Del | +N^", "home.md Del | +Nouns ^ []")
    -- Values of a command.
    tab(desk, "home.md", "home.md Del | Move ^", "home.md Del | Move ^ [1:1 2:2 3:3]")
    -- A comment on a selection is text: no commands.
    tab(desk, "home.md", "home.md Del | sha25^", "home.md Del | sha25^ []", true)
    tab(desk, "home.md", "home.md Del | see sub/zet^", "home.md Del | see sub/zeta.txt ^ []", true)
    tab(desk, "home.md", "home.md Del | Move ^", "home.md Del | Move ^ []", true)
    -- The page and a column.
    tab(desk, "page", "Back | New sub/zet^", "Back | New sub/zeta.txt ^ []")
    tab(desk, desk.column_ids[1]!, "New | Delc^", "New | Delcol ^ []")
  end, { files = FILES })
end

--- A folder that cannot be listed says why for some seconds, and each Tab asks again.
local function test_tab_says_why_a_folder_cannot_be_listed()
  Desk.run(function(desk)
    local link = desk.home .. "/sub/round"
    assert(Fs.symlink("round", link))
    desk:line("home.md", "New sub/zeta.txt")
    local id = desk:window("sub/zeta.txt").id
    tab(desk, id, "sub/zeta.txt Del | cat round/^", "sub/zeta.txt Del | cat round/^ []")
    assert(desk:window(id).status == "Symbolic link loop", desk:window(id).status)
    desk:wait("the status to go", function(): true?
      return if desk:window(id).status == "" then true else nil end
    end)
    tab(desk, id, "sub/zeta.txt Del | cat round/^", "sub/zeta.txt Del | cat round/^ []")
    assert(Fs.remove(link))
    assert(Fs.symlink("deep", link))
    local got = key(desk, id, "next", 29)
    assert(got == "sub/zeta.txt Del | cat round/x.txt ^ []", got)
    -- One that is missing is no error.
    tab(desk, id, "sub/zeta.txt Del | cat none/^", "sub/zeta.txt Del | cat none/^ []")
    assert(desk:window(id).status == "", desk:window(id).status)
  end, { files = FILES })
end

local function test_tab_goes_through_several_matches()
  Desk.run(function(desk)
    desk:line("home.md", "New sub/zeta.txt")
    local id = desk:window("sub/zeta.txt").id
    local function is(got: string, wanted: string)
      assert(got == wanted, "\n is     " .. got .. "\n wanted " .. wanted)
    end
    tab(desk, id, "sub/zeta.txt Del | cat p^ x", "sub/zeta.txt Del | cat plan^ x [1:plan.md 2:plane.md]")
    is(key(desk, id, "next"), "sub/zeta.txt Del | cat plan.md^ x [1:<b>plan.md</b> 2:plane.md]")
    is(key(desk, id, "next"), "sub/zeta.txt Del | cat plane.md^ x [2:<b>plane.md</b> 1:plan.md]")
    is(key(desk, id, "next"), "sub/zeta.txt Del | cat plan.md^ x [1:<b>plan.md</b> 2:plane.md]")
    is(key(desk, id, "last"), "sub/zeta.txt Del | cat plane.md^ x [2:<b>plane.md</b> 1:plan.md]")
    is(key(desk, id, "back"), "sub/zeta.txt Del | cat p^ x []")
    -- A quick second Tab, sent before the page showed the answer to the first one.
    tab(desk, id, "sub/zeta.txt Del | cat p^", "sub/zeta.txt Del | cat plan^ [1:plan.md 2:plane.md]")
    is(key(desk, id, "next", 24, "sub/zeta.txt Del | cat p"), "sub/zeta.txt Del | cat plan.md^ [1:<b>plan.md</b> 2:plane.md]")
    tab(desk, id, "sub/zeta.txt Del | cat de^", "sub/zeta.txt Del | cat deep/^ []")
    key(desk, id, "next", 25, "sub/zeta.txt Del | cat de")
    assert(desk:window(id).tag == "sub/zeta.txt Del | cat deep/", desk:picture())
    -- With the cursor at another word, Tab completes that one.
    tab(desk, id, "sub/zeta.txt Del | cat p^ de", "sub/zeta.txt Del | cat plan^ de [1:plan.md 2:plane.md]")
    is(key(desk, id, "next", 30), "sub/zeta.txt Del | cat plan deep/^ []")
    -- A press on a match takes it.
    tab(desk, id, "sub/zeta.txt Del | cat p^", "sub/zeta.txt Del | cat plan^ [1:plan.md 2:plane.md]")
    desk:follow(id, "plane.md")
    assert(desk:window(id).tag == "sub/zeta.txt Del | cat plane.md " and desk:window(id).status == "", desk:picture())
    -- What the person types ends the list, and so does another place for the cursor.
    tab(desk, id, "sub/zeta.txt Del | cat p^", "sub/zeta.txt Del | cat plan^ [1:plan.md 2:plane.md]")
    types(desk, id, "sub/zeta.txt Del | cat plan.")
    assert(desk:window(id).status == "", desk:picture())
    tab(desk, id, "sub/zeta.txt Del | cat p^", "sub/zeta.txt Del | cat plan^ [1:plan.md 2:plane.md]")
    is(key(desk, id, "end", 0), "^sub/zeta.txt Del | cat plan []")
    -- The status of a program is there again afterwards.
    desk:write(id .. "/status", "ready")
    tab(desk, id, "sub/zeta.txt Del | cat p^", "sub/zeta.txt Del | cat plan^ [1:plan.md 2:plane.md]")
    is(key(desk, id, "back"), "sub/zeta.txt Del | cat p^ []")
    assert(String.trim(desk:window(id).status) == "ready", desk:picture())
  end, { files = FILES })
end
