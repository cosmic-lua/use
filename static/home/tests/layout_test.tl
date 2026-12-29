--- Where windows go, and what keeps the page tidy.

local Desk = require("tests.desk")
local Host = require("lib.host")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Checks the names of the windows of each column, with a bar between columns.
local function columns(desk: Desk, wanted: string)
  local names = desk:names()
  local out: mut {string} = {}
  local n = 0
  for i, ids in ipairs(desk.columns) do
    if i > 1 then out[#out + 1] = "|" end
    for _ in ipairs(ids) do
      n = n + 1
      out[#out + 1] = names[n]!
    end
  end
  local is = table.concat(out, " ")
  assert(is == wanted, is .. " and not " .. wanted .. "\n" .. desk:picture())
end

local function test_new_windows_go_where_there_is_space()
  Desk.run(function(desk)
    -- Output goes to a new column, and more of it below a short text there.
    desk:line("home.md", "echo done")
    desk:text("+echo", "done")
    desk:line("home.md", "nosuch")
    desk:text("+nosuch", "not found")
    columns(desk, "home.md | +echo +nosuch")
    -- A file goes below the window that opened it, or into blank space.
    desk:line("home.md", "win plumb long.txt")
    desk:window("long.txt")
    columns(desk, "home.md long.txt | +echo +nosuch")
    desk:line("long.txt", "win plumb a.md")
    desk:window("a.md")
    desk:line("a.md", "win plumb b.md")
    desk:window("b.md")
    columns(desk, "home.md long.txt a.md b.md | +echo +nosuch")
    desk:press("b.md", "Del")
    desk:press("home.md", "Del")
    columns(desk, "long.txt a.md | +echo +nosuch")
  end, { files = { ["a.md"] = "one\n", ["b.md"] = "two\n", ["long.txt"] = ("line\n"):rep(200) } })
end

local function test_a_name_in_the_tag_of_the_page_opens_the_file()
  Desk.run(function(desk)
    desk:press("home.md", "Del")
    desk:press("page", "home.md")
    desk:drawn("home.md", "<h1>use</h1>")
  end)
end

local function test_a_line_uses_the_window_of_the_last_one_again()
  Desk.run(function(desk)
    desk:line("home.md", "echo one")
    desk:text("+echo", "one")
    desk:over("+echo")
    desk:line("home.md", "echo two")
    desk:text("+echo", "two")
    columns(desk, "home.md | +echo")
    assert(desk:window("+echo").body == "two\n", desk:picture())
  end)
end

local function test_a_program_that_prints_nothing_stays_hidden()
  Desk.run(function(desk)
    desk:line("home.md", "win run sh quiet.sh")
    desk:line("page", "List")
    desk:wait("one hidden program in the list", function(): true?
      -- The program `win` is there too until it has started the other one.
      local html = desk:window("+List").html
      return if html:find("sh quiet.sh", 1, true) ~= nil and html:find("win run", 1, true) == nil then true else nil end
    end)
    columns(desk, "home.md | +List")
    desk:follow("+List", "Show")
    desk:commands("+sh", "Del Stop")
    desk:ctl("+sh", "hide")
    desk:wait("the list without it", function(): true?
      return if desk:has("+sh") == nil then true else nil end
    end)
    -- A second List shows the first one.
    desk:line("page", "List")
    desk:drawn("+List", ">Show</a>")
    columns(desk, "home.md | +List")
  end, { files = { ["quiet.sh"] = "sleep 100\n" } })
end

local function test_tidy_closes_the_output_of_programs_that_ended()
  Desk.run(function(desk)
    desk:line("home.md", "echo one")
    desk:over("+echo")
    desk:line("home.md", "+Plan")
    desk:type("+Plan", "keep this")
    desk:press("page", "Tidy")
    desk:wait("the end of +echo", function(): true?
      return if desk:has("+echo") == nil then true else nil end
    end)
    columns(desk, "home.md | +Plan")
    desk:ctl("+Plan", "hide")
    columns(desk, "home.md |")
    -- A hidden text stays, and comes back by its name.
    local again = Desk.again(desk)
    again:line("home.md", "+Plan")
    assert(again:window("+Plan").body == "keep this", again:picture())
    again:close()
  end)
end

local function test_the_page_changes_and_keeps_the_layout()
  Desk.run(function(desk)
    desk:line("home.md", "echo one")
    desk:text("+echo", "one")
    local home, echo = desk:window("home.md").id, desk:window("+echo").id
    local first, last = desk.column_ids[1]!, desk.column_ids[2]!
    -- A person drags both windows into the last column.
    desk:write("page/layout", string.format('[{"id":%q,"size":1,"windows":[]},{"id":%q,"size":3,"windows":[{"id":%q,"size":2},{"id":%q,"size":1}]}]', first, last, echo, home))
    assert(desk.refused == nil, desk.refused)
    local again = Desk.again(desk)
    columns(again, "| +echo home.md")
    again:close()
  end)
end

local function test_a_window_moves_to_a_place_and_changes_places()
  Desk.run(function(desk)
    --- Runs `line` in the tag of `name`, and waits until the windows stand as `wanted`.
    local function runs(name: string, line: string, wanted: string)
      desk:line(name, line)
      desk:wait(line .. ": " .. wanted, function(): true?
        local names, out, n = desk:names(), "", 0
        for i, ids in ipairs(desk.columns) do
          if i > 1 then out = out .. "/" end
          for _ in ipairs(ids) do
            n = n + 1
            out = out .. (names[n]!:match("^[^.]*") or "")
          end
        end
        return if out == wanted then true else nil end
      end)
    end
    desk:line("home.md", "New a.md")
    desk:window("a.md")
    desk:line("a.md", "New b.md")
    desk:window("b.md")
    runs("b.md", "Move a", "bhomea")
    runs("b.md", "Move z", "homeab")
    runs("home.md", "Move b", "homeab")
    runs("home.md", "Move before c", "ahomeb")
    runs("a.md", "Move z", "homeba")
    runs("a.md", "Move b", "homeab")
    runs("b.md", "Move 2", "homea/b")
    runs("a.md", "Move 2 before a", "home/ab")
    runs("home.md", "Move 2b", "/ahomeb")
    runs("home.md", "Move 1a", "home/ab")
    runs("home.md", "Swap 2b", "b/ahome")
    runs("home.md", "Swap a", "b/homea")
    runs("home.md", "Swap 1", "homea/b")
    desk:line("home.md", "Swap 7")
    desk:text("+Swap", "write the number of a column that is there")
    desk:line("home.md", "Move to")
    desk:text("+Move", "write a place")
  end)
end

local function test_the_words_for_windows_in_view()
  Desk.run(function(desk)
    desk:line("home.md", "New a.txt")
    local home, new = desk:window("home.md").id, desk:window("a.txt").id
    -- How many windows each column shows, also after a reload.
    desk:line("home.md", "Show 1 Window")
    desk:heard("strip", function(said: Host.Message): boolean return said.rows == 1 end)
    desk:line("home.md", "Show 3 Columns")
    desk:heard("strip", function(said: Host.Message): boolean return said.count == 3 end)
    -- `Window a` goes to the first window of the column.
    assert(desk.focused == new, desk:picture())
    desk:line("a.txt", "Window a")
    desk:wait("the first window", function(): true?
      return if desk.focused == home then true else nil end
    end)
    desk:line("a.txt", "Window x")
    desk:text("+Window", "write the letter of a window")
    desk:line("home.md", "Maximize")
    desk:heard("size", function(said: Host.Message): boolean
      return said.id == home and said.how == "all"
    end)
    desk:line("home.md", "Collapse")
    desk:heard("size", function(said: Host.Message): boolean
      return said.id == home and said.how == "tag"
    end)
    local again = Desk.again(desk)
    again:heard("strip", function(said: Host.Message): boolean
      return said.rows == 1 and said.count == 3
    end)
    again:close()
  end)
end

local function test_the_demo_leaves_the_work_of_the_person()
  Desk.run(function(desk)
    desk:select("home.md", "text windows")
    desk:comment("home.md", "foo")
    desk:text("+Notes", "foo")
    desk:select("home.md", "")
    local notes = desk:window("+Notes").body
    desk:line("home.md", "Demo")
    desk:follow("+demo", "Next")
    desk:text("+demo", "1 of 3")
    desk:wait("the end of the step", function(): true?
      return if desk:window("+demo").body:find("Watch", 1, true) == nil then true else nil end
    end)
    desk:follow("+demo", "Close")
    desk:wait("the end of the demo", function(): true?
      return if desk:has("+demo") == nil then true else nil end
    end)
    assert(desk:window("+Notes").body == notes, desk:picture())
  end)
end
