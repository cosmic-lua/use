--- The files of the home folder: apps, settings, the style, shortcuts, `start.sh`; dropped files, and searches in a window.

local Desk = require("tests.desk")
local Codec = require("cosmic.codec")
local Json = require("cosmic.json")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.txt", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.txt", letters = "r" }, { path = "shortcuts.txt", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "style.css", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.txt", letters = "r" } }, loopback = { "127.0.0.1" } }

local CLOCK <const> = 'local Clock = require("cosmic.clock")\nlocal Link = require("lib.link")\nprint(Clock.ms(1), arg[1] or "")\nassert(Link.write("page/status", "14:46 · **b** [Stop](<!echo pressed>)"))\n'

local function test_an_app_runs_in_any_folder_and_in_a_script()
  Desk.run(function(desk)
    desk:line("home.md", "cd proj; Clock2 x; pwd")
    desk:text("+cd", "1000000\tx\n" .. desk.home .. "/proj\n")
    assert(desk.page_status:find("14:46 · <strong>b</strong>", 1, true) ~= nil, desk.page_status)
    desk:over("+cd")
    desk:line("home.md", "cd proj; sh s.sh | tail -1")
    desk:text("+cd", "1000000\ty\n")
  end, { files = { ["apps/Clock2/main.tl"] = CLOCK, ["proj/s.sh"] = "win ls | head -1; Clock2 y\n" } })
end

local function test_a_program_in_the_home_folder_uses_lib()
  Desk.run(function(desk)
    desk:line("home.md", "cosmic c.tl")
    desk:text("+cosmic", "true")
  end, { files = { ["c.tl"] = 'local Link = require("lib.link")\nprint(#assert(Link.read("page/tag")) > 0)\n' } })
end

local function test_a_window_has_an_id_for_programs()
  Desk.run(function(desk)
    local id = desk:window("home.md").id
    assert(id:match("^%l[%l%d][%l%d][%l%d][%l%d]$") ~= nil and id:find("%d") ~= nil, id)
    desk:line("home.md", "win write " .. id .. "/status '*hi*'; win cat " .. id .. "/status")
    desk:text("+win", "*hi*")
    assert(desk:window("home.md").status:find("<em>hi</em>", 1, true) ~= nil, desk:picture())
  end)
end

local function test_start_sh_runs_with_the_page()
  Desk.run(function(desk)
    desk:wait("the status", function(): true?
      return if desk.page_status:find("started", 1, true) ~= nil then true else nil end
    end)
  end, { files = { ["start.sh"] = "win write page/status started\n" } })
end

local function test_the_page_takes_a_changed_style_at_once()
  Desk.run(function(desk)
    desk:follow("home.md", "Your page")
    desk:follow("guide/11-your-page.md", "Acme")
    desk:heard("style", function(said): boolean
      return tostring(said["style"]):find("ffffea", 1, true) ~= nil
    end)
    desk:line("home.md", "win plumb style.css")
    desk:type("style.css", ":root { --paper: #123456; }")
    desk:press("style.css", "Put")
    desk:heard("style", function(said): boolean
      return said["style"] == ":root { --paper: #123456; }"
    end)
  end)
end

local function test_the_settings_name_the_words_of_a_new_column()
  Desk.run(function(desk)
    desk:press("page", "Newcol")
    local last = desk.column_ids[#desk.column_ids]!
    assert(String.trim(desk.parts[last]!.tag) == "New Hi |", desk.parts[last]!.tag)
  end, { files = { ["settings.txt"] = "column: tag New Hi\n" } })
end

local function test_a_line_of_shortcuts_that_says_nothing_is_told()
  Desk.run(function(desk)
    desk:line("home.md", "printf 'Cmd+S Put\\nfoo\\n' > shortcuts.txt")
    desk:text("+Errors", "shortcuts.txt:2:")
    desk:heard("shortcuts", function(said): boolean
      return assert(Json.encode(said["shortcuts"]!)):find("Put", 1, true) ~= nil
    end)
  end)
end

local function test_a_dropped_file_opens_in_the_folder_of_the_window()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb box/c.md")
    local id = desk:window("box/c.md").id
    --- Drops a file with the bytes `data` on the window.
    local function drop(name: string, data: string)
      desk:write("page/drop", assert(Json.encode({ window = id, name = name, data = Codec.base64(data) })))
    end
    drop("note.txt", "hello")
    desk:text("box/note.txt", "hello")
    drop("note.txt", "again")
    desk:text("box/note-2.txt", "again")
    drop("Screenshot 2026 at 8.53\u{202f}PM.png", "\u{89}PNG\r\n")
    desk:drawn("box/Screenshot-2026-at-8.53-PM.png", "<img")
    drop("x.bin", "\0\255")
    desk:text("box/+Errors", "box/x.bin: the file is not text")
  end, { files = { ["box/c.md"] = "One\n" } })
end

local function test_find_goes_from_match_to_match_in_a_window()
  Desk.run(function(desk)
    desk:line("home.md", "win plumb c.md")
    local id = desk:window("c.md").id
    --- Searches, and checks the number of the match in the status, and its words.
    local function find(line: string, status: string, text: string)
      desk:ctl("c.md", "find " .. line)
      local is = desk:window("c.md").status
      assert(is == status and (text == "" or desk:held("c.md") == text), line .. ": " .. is .. ", " .. desk:held("c.md"))
    end
    find("0 cat", "1 of 3", "cat")
    find("next cat", "2 of 3", "Cat")
    find("next cat", "3 of 3", "cat")
    find("last cat", "2 of 3", "Cat")
    -- Also over a line break and over a sign of Markdown. A capital letter counts.
    find("0 cat again", "1 of 1", "cat\nagain")
    find("0 one cat", "1 of 1", "One **cat")
    find("0 Cat", "1 of 1", "Cat")
    find("0 Catzz", "no match", "")
    find("end", "", "")
    assert(desk:heard("finds", function(said): boolean return said["finds"] == id end)["at"] ~= nil)
  end, { files = { ["c.md"] = "One **cat** here.\n\nTwo Cats there.\n\nA cat\nagain, a [dog](cat.md).\n" } })
end
