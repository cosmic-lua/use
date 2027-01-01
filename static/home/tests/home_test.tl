--- The files of the home folder: apps, settings, the style, shortcuts, `start.sh`; dropped files, and searches in a window.

local Desk = require("tests.desk")
local Codec = require("cosmic.codec")
local Json = require("cosmic.json")
local String = require("cosmic.string")
local Test = require("cosmic.test")
local Fs = require("cosmic.fs")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

local CLOCK <const> = 'local Clock = require("cosmic.clock")\nlocal Win = require("lib.win")\nprint(Clock.ms(1), arg[1] or "")\nassert(Win.write(Win.SCREEN .. "/status", "14:46 · **b** [Stop](<!echo pressed>)"))\n'

local function test_an_app_runs_in_any_folder_and_in_a_script()
  Desk.run(function(desk)
    desk:line("home.md", "cd proj; Clock2 x; pwd")
    desk:text("proj/+Clock2", "1000000\tx\n" .. desk.home .. "/proj\n")
    assert(desk.page_status:find("14:46 · <strong>b</strong>", 1, true) ~= nil, desk.page_status)
    desk:over("proj/+Clock2")
    desk:line("home.md", "cd proj; sh s.sh | tail -1")
    desk:text("proj/+sh", "1000000\ty\n")
  end, { files = { ["apps/Clock2/main.tl"] = CLOCK, ["proj/s.sh"] = "head -n 1 /mnt/acme/index; Clock2 y\n" } })
end

local function test_an_app_run_by_its_path_uses_lib()
  Desk.run(function(desk)
    desk:line("home.md", "cd /use; cosmic apps/C/main.tl")
    desk:text("/use/+cosmic", "true")
  end, { files = { ["apps/C/main.tl"] = 'local Win = require("lib.win")\nprint(#assert(Win.read(Win.SCREEN .. "/tag")) > 0)\n' } })
end

local function test_a_window_has_an_id_for_programs()
  Desk.run(function(desk)
    local id = desk:window("home.md").id
    assert(id:match("^%l[%l%d]+$") ~= nil and #id == 8 and id:find("%d") ~= nil, id)
    desk:line("home.md", "echo '*hi*' > /mnt/acme/" .. id .. "/status; cat /mnt/acme/" .. id .. "/status")
    desk:text("+echo", "hi")
    assert(desk:window("home.md").status:find("<em>hi</em>", 1, true) ~= nil, desk:picture())
  end)
end

local function test_start_sh_runs_with_the_page()
  Desk.run(function(desk)
    desk:wait("the status", function(): true?
      return if desk.page_status:find("started", 1, true) ~= nil then true else nil end
    end)
  end, { files = { ["start.sh"] = "echo started > /mnt/acme/screens/main/status\n" } })
end

local function test_words_of_the_host_stand_beside_the_tag_for_a_moment()
  Desk.run(function(desk)
    local function shows(text: string)
      desk:wait("the status " .. text, function(): true?
        return if desk.page_status:find(text, 1, true) ~= nil then true else nil end
      end)
    end
    shows("started")
    desk:write("page/status", "This app has no map yet")
    shows("no map yet")
    desk:write("page/status", "Nothing to lock")
    shows("Nothing to lock")
    shows("started")
  end, { files = { ["start.sh"] = "echo started > /mnt/acme/screens/main/status\n" } })
end

local function test_the_page_takes_a_changed_theme_at_once()
  Desk.run(function(desk)
    -- The first theme comes before the first layout.
    for _, said in ipairs(desk.said) do
      assert(said.kind ~= "layout", "a layout came before the theme")
      if said.kind == "theme" then break end
    end
    desk:follow("home.md", "Your page")
    desk:follow("/use/guide/11-your-page.md", "Acme")
    desk:heard("theme", function(said): boolean
      return said.theme!.colors!.paper == "#ffffea"
    end)
    desk:line("home.md", "plumb theme.tl")
    desk:type("theme.tl", "local theme: Host.Theme = { colors = { paper = \"#123456\" } }\nreturn theme\n")
    desk:press("theme.tl", "Put")
    desk:heard("theme", function(said): boolean
      return said.theme!.colors!.paper == "#123456" and said.theme!.sizes!.size == 16
    end)
    desk:type("theme.tl", "local theme: Host.Theme = {\n  sizes = { size = os.time() },\n}\nreturn theme\n")
    desk:press("theme.tl", "Put")
    desk:text("+Errors", "theme.tl:2: `os.time` is no value.")
  end)
end

local function test_a_theme_with_an_error_does_not_stop_the_start()
  Desk.run(function(desk)
    desk:text("+Errors", "theme.tl:1: this is not UTF-8")
    local themes = 0
    for _, said in ipairs(desk.said) do
      if said.kind == "theme" then
        themes = themes + 1
        assert(said.theme!.colors!.paper == "#0a0a0a")
      end
    end
    assert(themes == 1, "the theme came " .. tostring(themes) .. " times")
    -- A page that loads again gets the theme first too.
    local before = #desk.said
    desk:write("page/again", "")
    for i = before + 1, #desk.said do
      local kind = desk.said[i]!.kind
      assert(kind ~= "layout" and kind ~= "ready", "a page that loads again gets no theme before the layout")
      if kind == "theme" then break end
    end
  end, { files = { ["theme.tl"] = "\xFF" } })
end

local function test_the_settings_name_the_words_of_a_new_column()
  Desk.run(function(desk)
    desk:press("page", "Newcol")
    local last = desk.column_ids[#desk.column_ids]!
    assert(String.trim(desk.parts[last]!.tag) == "New Hi |", desk.parts[last]!.tag)
  end, { files = { ["settings.tl"] = "local settings: Settings.File = { column = { tag = \"New Hi\" } }\nreturn settings\n" } })
end

local function test_a_file_of_shortcuts_with_an_error_is_told_and_the_last_shortcuts_stay()
  Desk.run(function(desk)
    desk:line("home.md", "printf 'local a: T = { [\"Cmd+S\"] = \"Put\" }\\nreturn a\\n' > shortcuts.tl")
    desk:heard("shortcuts", function(said): boolean
      return said.shortcuts!["cmd+s"] == "Put"
    end)
    desk:line("home.md", "printf 'local a: T = { [\"Cmd+S\"] = \"Get\",\\n[\"a+b\"] = \"x\" }\\nreturn a\\n' > shortcuts.tl")
    desk:text("+Errors", "shortcuts.tl:2:")
    desk:heard("shortcuts", function(said): boolean
      return said.shortcuts!["cmd+s"] == "Put"
    end)
  end)
end

--- The dev server sends changed files of the page. The version of the person stays.
local function test_new_files_of_the_page_come()
  Desk.run(function(desk)
    desk:line("home.md", "cp -r /original/apps/Clock apps; echo '-- mine' >> apps/Clock/main.tl; echo copied")
    desk:text("+cp", "copied")
    local sent: {string: Json.Value} = { ["apps/Clock/main.tl"] = "-- new\n", ["apps/Less/main.tl"] = "-- new\n" }
    desk:write("page/came", assert(Json.encode(sent)))
    assert(desk.refused == nil, desk.refused)
    assert(assert(desk:file("apps/Clock/main.tl")):find("%-%- mine\n$") ~= nil)
    assert(Fs.read("/original/apps/Clock/main.tl") == "-- new\n" and Fs.read("/use/apps/Less/main.tl") == "-- new\n")
  end)
end

--- Older versions had the guide in the home folder. A window that is left from there shows the text in /use.
local function test_a_window_of_an_older_version()
  Desk.run(function(desk)
    desk:line("home.md", "plumb guide/marks.md")
    desk:text("guide/marks.md", "old")
    assert(Fs.remove(desk.home .. "/guide/marks.md"))
    local again = Desk.again(desk)
    again:text("/use/guide/marks.md", "# ")
    again:close()
  end, { files = { ["guide/marks.md"] = "old\n" } })
end

local function test_an_error_in_the_original_settings_ends_nothing()
  Desk.run(function(desk)
    desk:line("home.md", "echo 'return {' > /use/settings.tl; echo written")
    desk:text("+echo", "written")
    desk:press("page", "Newcol")
    desk:line("home.md", "echo on")
    desk:text("+echo", "on")
  end)
end

local function test_errors_in_the_files_are_told()
  Desk.run(function(desk)
    desk:line("home.md", "printf 'local a: T = { page = { columns = \"two\" } }\\nreturn a\\n' > settings.tl")
    desk:text("+Errors", "settings.tl:1: page.columns: ")
    desk:line("home.md", "printf 'local a: T = {\\nteal = 3 }\\nreturn a\\n' > words.tl")
    desk:text("+Errors", "words.tl:2: teal: ")
    desk:line("home.md", "printf 'local a: T = {' > kinds.tl")
    desk:text("+Errors", "kinds.tl:1: ")
    -- The page still works with the last kinds and the settings that came with it.
    desk:press("page", "Newcol")
    desk:line("home.md", "plumb /use/agent.md")
    desk:commands("/use/agent.md", "Edit Get Del")
  end)
end

local function test_a_dropped_file_opens_in_the_folder_of_the_window()
  Desk.run(function(desk)
    desk:line("home.md", "plumb box/c.md")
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
    desk:line("home.md", "plumb c.md")
    local id = desk:window("c.md").id
    --- Searches, and checks the number of the match in the status, and its words. Without `line`, it presses Enter with the state `more`.
    local function find(line: string, status: string, text: string, more?: string)
      if line ~= "" then
        desk:ctl("c.md", "find 0")
        desk:bar("c.md", "Look " .. line)
      else
        desk:enter("c.md", more)
      end
      local is = desk:window("c.md").status
      assert(is == status and (text == "" or desk:held("c.md") == text), line .. ": " .. is .. ", " .. desk:held("c.md"))
    end
    find("cat", "1 of 3", "cat")
    find("", "2 of 3", "Cat")
    find("", "3 of 3", "cat")
    find("", "2 of 3", "Cat", '"back":true')
    -- Also over a line break and over a sign of Markdown. A capital letter counts.
    find("cat again", "1 of 1", "cat\nagain")
    find("one cat", "1 of 1", "One **cat")
    find("Cat", "1 of 1", "Cat")
    find("Catzz", "no match", "")
    desk:ctl("c.md", "escape")
    assert(desk:window("c.md").status == "" and desk:window("c.md").tag:match("|(.*)$") == " ", desk:picture())
    assert(desk:heard("finds", function(said): boolean return said.id == id end).ranges ~= nil)
  end, { files = { ["c.md"] = "One **cat** here.\n\nTwo Cats there.\n\nA cat\nagain, a [dog](cat.md).\n" } })
end

--- A page that loads again does not know which window was the active one, and a phone shows only that one.
local function test_a_page_that_loads_again_gets_its_active_window()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.txt")
    desk:window("a.txt")
    for _, name in ipairs({ "a.txt", "home.md" }) do
      desk:ctl(name, "held {}")
      local before, id = #desk.said, desk:id_of(name)
      desk:write("page/again", "")
      desk:heard("active", function(said): boolean return said.id == id end, before)
    end
  end, { files = { ["a.txt"] = "one\n" } })
end
