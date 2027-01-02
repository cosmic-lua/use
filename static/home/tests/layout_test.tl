--- Where windows go, and what keeps the page tidy.

local Desk = require("tests.desk")
local Host = require("lib.host")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Test = require("cosmic.test")
local Words = require("lib.words")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic", "system" }, grants = { { path = "o/bin", letters = "rx" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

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

--- Returns the names of the windows of each column, sorted.
local function columns_of(desk: Desk): {string}
  local names, n = desk:names(), 0
  local out: mut {string} = {}
  for i, ids in ipairs(desk.columns) do
    local all: mut {string} = {}
    for _ in ipairs(ids) do
      n = n + 1
      all[#all + 1] = names[n]!
    end
    table.sort(all)
    out[i] = table.concat(all, " ")
  end
  return out
end

--- Returns the demo, its agent and what types for them without most of the time that a person needs to read.
local function quick_demo(): {string: string | false}
  local out: mut {string: string | false} = {}
  for path, waits in pairs({ ["apps/Demo/main.tl"] = "Clock%.ms%((900)%)", ["apps/Script/main.tl"] = "Clock%.ms%((ms)%)", ["lib/win.tl"] = "Clock%.ms%((45)%)" }) do
    local text, count = assert(Fs.read(path)):gsub(waits, "Clock.ms(%1 // 50)")
    assert(count == 1, path)
    out[path] = text
  end
  return out
end

local function test_new_windows_go_where_there_is_space()
  Desk.run(function(desk)
    -- The first output goes to a new column, and more of it below a short text there.
    desk:line("home.md", "echo done")
    desk:text("+echo", "done")
    desk:starts("nosuch", 2)
    desk:text("+nosuch", "not found")
    columns(desk, "home.md | +echo +nosuch")
    -- A file goes below the window that opened it, or into blank space.
    desk:line("home.md", "plumb long.txt")
    desk:window("long.txt")
    columns(desk, "home.md long.txt | +echo +nosuch")
    desk:line("long.txt", "plumb a.md")
    desk:window("a.md")
    desk:line("a.md", "plumb b.md")
    desk:window("b.md")
    columns(desk, "home.md long.txt a.md b.md | +echo +nosuch")
    desk:press("b.md", "Del")
    desk:press("home.md", "Del")
    columns(desk, "long.txt a.md | +echo +nosuch")
  end, { files = { ["a.md"] = "one\n", ["b.md"] = "two\n", ["long.txt"] = ("line\n"):rep(200) } })
end

local function test_output_opens_in_the_column_of_the_window_that_started_it()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.md")
    desk:window("a.md")
    desk:line("home.md", "plumb b.md")
    desk:window("b.md")
    desk:line("a.md", "Move 2")
    desk:line("b.md", "Move 3")
    columns(desk, "home.md | a.md | b.md")
    -- A line, a program that a program starts, an error and a window without a file.
    desk:line("home.md", "echo one")
    desk:text("+echo", "one")
    desk:starts("sh two.sh", nil, "a.md")
    desk:text("+sh", "two")
    desk:line("a.md", "+Plan")
    desk:window("+Plan")
    desk:line("a.md", "Swap 9b")
    desk:text("+Errors", "Swap")
    local rows = columns_of(desk)
    assert(rows[1] == "+echo home.md" and rows[2] == "+Errors +Plan +sh a.md" and rows[3] == "b.md", desk:picture())
    -- No window started a line in the tag of the page.
    desk:line("page", "date")
    desk:window("+date")
    rows = columns_of(desk)
    assert(rows[1] == "+echo home.md" and table.concat(rows, " ", 2):find("+date", 1, true) ~= nil, desk:picture())
  end, { files = { ["a.md"] = "one\n", ["b.md"] = "two\n", ["two.sh"] = "echo two" } })
end

local function test_an_error_of_a_window_that_was_closed_shows()
  Desk.run(function(desk)
    desk:line("home.md", "plumb a.md")
    desk:window("a.md")
    desk:line("a.md", "Move 2")
    columns(desk, "home.md | a.md")
    desk:ctl("a.md", "del\nSwap 9b")
    desk:text("+Errors", "Swap")
    assert(desk:has("a.md") == nil, desk:picture())
  end, { files = { ["a.md"] = "one\n" } })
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
    desk:starts("sh quiet.sh")
    desk:line("page", "List")
    desk:wait("one hidden program in the list", function(): true?
      return if desk:window("+List").html:find("sh quiet.sh", 1, true) ~= nil then true else nil end
    end)
    columns(desk, "home.md | +List")
    desk:follow("+List", "Show")
    desk:commands("+sh", "Del Stop")
    local hidden = desk:id_of("+sh")
    desk:ctl("+sh", "hide")
    desk:wait("the list without it", function(): true?
      return if desk:has("+sh") == nil then true else nil end
    end)
    -- The cursor leaves its tag after that.
    desk:write(hidden .. "/ctl", "leaves")
    desk:settle()
    assert(desk:has("+sh") == nil)
    -- A second List shows the first one.
    desk:line("page", "List")
    desk:drawn("+List", ">Show</a>")
    columns(desk, "home.md | +List")
  end, { files = { ["quiet.sh"] = "sleep 100\n" } })
end

local function test_the_cursor_goes_to_the_window_that_a_line_opens()
  Desk.run(function(desk)
    local function at(name: string)
      local id = desk:window(name).id
      desk:wait("the cursor in " .. name, function(): true?
        return if desk.focused == id then true else nil end
      end)
    end
    desk:line("home.md", "echo one")
    at("+echo")
    desk:over("+echo")
    -- The same window again, and a line in the tag of the page.
    desk:line("home.md", "New a.txt")
    at("a.txt")
    desk:line("a.txt", "echo two")
    at("+echo")
    desk:line("page", "cat plan")
    at("+cat")
    -- The person types on before the output comes.
    desk:line("a.txt", "sh wait.sh")
    desk:bar("a.txt", "next")
    desk:put("go", "")
    desk:text("+sh", "done")
    desk:settle()
    assert(desk.focused ~= desk:window("+sh").id, desk:picture())
    -- A line without output leaves the cursor in the tag, also if its window was there before.
    desk:over("+sh")
    desk:put("wait.sh", "exit 0\n")
    desk.focused = ""
    desk:line("a.txt", "sh wait.sh")
    desk:wait("the window closes", function(): true?
      return if desk:has("+sh") == nil then true else nil end
    end)
    assert(desk.focused == "", desk:picture())
    -- The words of a text, a click and a program leave the cursor where it is.
    desk.focused = ""
    desk:select("a.txt", "")
    desk:line("home.md", "echo run seq 3 > /mnt/acme/new/ctl")
    desk:text("+seq", "3")
    desk:press("page", "List")
    desk:drawn("+List", "<table")
    desk:settle()
    assert(desk.focused == "", desk:picture())
  end, { files = { plan = "a map\n", ["wait.sh"] = "while [ ! -e go ]; do sleep 0.05; done; echo done\n" } })
end

local function test_list_draws_a_table_of_the_windows()
  Desk.run(function(desk)
    desk:line("home.md", "echo one | cat")
    desk:over("+echo")
    desk:line("page", "Newcol")
    desk:starts("sh wait.sh")
    desk:line("page", "List")
    desk:starts("sh quiet.sh 'e\\|f'")
    desk:drawn("+List", "x|y")
    desk:drawn("+List", "sh quiet.sh")
    local html = desk:window("+List")
    assert(select(2, html.html:gsub("<table", "")) == 1, html.html)
    -- A `|` in the status or in the name does not end the cell: the id is still in the last one.
    for row in html.html:gmatch("<tr>(.-)</tr>") do
      if row:find(">Del</a>", 1, true) ~= nil then
        assert(row:find("<td[^>]*>%w+</td>%s*$") ~= nil, row)
      end
    end
    local _, count = html.html:gsub(">Del</a>", "")
    assert(count >= 4, html.html)
    assert(html.body:find("| [1](<!column 1>) | [`home.md`](<home.md>) | ", 1, true) ~= nil, html.body)
    assert(html.body:find("| none | ", 1, true) ~= nil, html.body)
  end, { files = { ["wait.sh"] = "echo 'works x|y' > /mnt/acme/$winid/status\nsleep 100\n", ["quiet.sh"] = "sleep 100\n" } })
end

local function test_tidy_closes_the_output_of_programs_that_ended()
  Desk.run(function(desk)
    desk:line("home.md", "echo one")
    desk:over("+echo")
    desk:line("home.md", "+Plan")
    desk:type("+Plan", "keep this")
    desk:press("page", "Tidy")
    columns(desk, "home.md +Plan")
    desk:ctl("+Plan", "hide")
    columns(desk, "home.md")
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
    desk:write(home .. "/ctl", "drop " .. last .. " 2000")
    columns(desk, "| +echo home.md")
    desk:write(echo .. "/ctl", "drop " .. first .. " 0")
    columns(desk, "+echo | home.md")
    desk:write(echo .. "/ctl", "drop " .. last .. " 0")
    columns(desk, "| +echo home.md")
    -- The only window of a column stays, and after a drop into a column that is gone the layout comes again, without an error for the
    -- person.
    desk:write(echo .. "/ctl", "drop " .. first .. " 0")
    desk:write(echo .. "/ctl", "drop " .. first .. " 300")
    columns(desk, "+echo | home.md")
    desk:write(echo .. "/ctl", "drop " .. last .. " 0")
    local said = #desk.said
    desk:write(echo .. "/ctl", "drop gone 0")
    assert(desk.refused ~= nil)
    desk:heard("layout", function(_: Host.Message): boolean return true end, said)
    assert(desk:has("+Errors") == nil, desk:picture())
    columns(desk, "| +echo home.md")
    local again = Desk.again(desk)
    columns(again, "| +echo home.md")
    again:close()
  end)
end

--- During a drag, the host gets the layout that the drag would give, and everything stays as it is.
local function test_a_drag_is_tried_before_it_is_done()
  Desk.run(function(desk)
    desk:line("home.md", "New a.md")
    desk:window("a.md")
    desk:press("page", "Newcol")
    local a, last = desk:window("a.md").id, desk.column_ids[2]!
    --- Writes an act, and returns the layout that answers it, without what differs by its kind.
    local function answer(id: string, act: string, tries?: boolean): string
      local said = #desk.said
      desk:write(id .. "/ctl", act)
      local one = desk:heard("layout", function(one: Host.Message): boolean
        return one.tries == tries
      end, said)
      return assert(Json.encode_any(one.columns))
    end
    local now = answer(a, "try", true)
    columns(desk, "home.md a.md |")
    answer(a, "try drop " .. last .. " 0", true)
    columns(desk, "home.md | a.md")
    local divided = answer(a, "try divide 200", true)
    columns(desk, "home.md a.md |")
    assert(divided ~= now and divided:find('"own"', 1, true) ~= nil, divided)
    answer(last, "try drop 0", true)
    columns(desk, "| home.md a.md")
    local wide = answer(last, "try divide 500", true)
    assert(wide ~= now)
    assert(answer(a, "try", true) == now)
    -- An act that fails gives the present layout, and no error for the person.
    assert(answer(a, "try drop gone 0", true) == now)
    desk:write(a .. "/ctl", "try del")
    assert(desk.refused ~= nil and desk:has("+Errors") == nil)
    -- The acts give what was tried.
    assert(answer(last, "divide 500") == wide)
    -- A scroll that is not far enough yet: the answer names the window to which it goes, or the column without one.
    local first = desk.column_ids[1]!
    desk:write(desk:window("home.md").id .. "/ctl", "held {}")
    local said = #desk.said
    desk:write(first .. "/ctl", "try next")
    assert(desk:heard("layout", function(one: Host.Message): boolean return one.tries == true end, said).id == a)
    desk:write(first .. "/ctl", "try previous")
    assert(desk:heard("layout", function(one: Host.Message): boolean
      return one.tries == true and one.id == first
    end, said).id == first)
    for i = said + 1, #desk.said do
      assert(desk.said[i]!.kind ~= "active")
    end
    answer(last, "drop 0")
    columns(desk, "| home.md a.md")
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
    desk:text("+Errors", "write the number of a column that is there")
    desk:line("home.md", "Move to")
    desk:text("+Move", "write it like this")
  end)
end

local function test_a_drag_in_the_map_moves_a_window_or_a_column()
  Desk.run(function(desk)
    desk:line("home.md", "New a.md")
    desk:window("a.md")
    desk:line("a.md", "New b.md")
    local b = desk:window("b.md").id
    desk:press("page", "Newcol")
    local first, last = desk.column_ids[1]!, desk.column_ids[2]!
    desk:write(b .. "/ctl", "held {}")
    -- The place is among the other windows of the column.
    desk:write(b .. "/ctl", "move " .. first .. " 1")
    columns(desk, "b.md home.md a.md |")
    desk:write(b .. "/ctl", "move " .. first .. " 3")
    columns(desk, "home.md a.md b.md |")
    desk:write(desk:window("home.md").id .. "/ctl", "move " .. last .. " 1")
    columns(desk, "a.md b.md | home.md")
    desk:write(last .. "/ctl", "move 1")
    columns(desk, "home.md | a.md b.md")
    desk:write(last .. "/ctl", "move 2")
    columns(desk, "a.md b.md | home.md")
    -- The person can move a window while they are in another one, and a command in the tag of the page is for that one.
    desk:line("page", "Collapse")
    desk:wait("the active window is small", function(): true?
      return if desk:row("b.md").how == "tag" then true else nil end
    end)
    desk:write(b .. "/ctl", "move nothing 1")
    assert((desk.refused or ""):find("write the id of a column and a place in it", 1, true) ~= nil, desk.refused)
    desk:write(last .. "/ctl", "move up")
    assert((desk.refused or ""):find("write the new number of the column", 1, true) ~= nil, desk.refused)
  end)
end

local function test_the_words_for_windows_in_view()
  Desk.run(function(desk)
    desk:line("home.md", "New a.txt")
    local home, new = desk:window("home.md").id, desk:window("a.txt").id
    -- How many windows each column shows, also after a reload.
    desk:line("page", "Show 1 Window")
    desk:heard("strip", function(said: Host.Message): boolean return said.rows == 1 end)
    desk:line("page", "Show 3 Columns")
    assert(desk:shown() == "a.txt", desk:shown())
    -- `Window a` goes to the first window of the column.
    assert(desk.focused == new, desk:picture())
    desk:line("a.txt", "Window a")
    desk:wait("the first window", function(): true?
      return if desk.focused == home then true else nil end
    end)
    assert(desk:shown() == "home.md", desk:shown())
    desk:line("a.txt", "Window x")
    desk:text("+Errors", "there is no window x")
    -- Another line with such a word is a line of the shell.
    assert(Words.of("Show the file") == nil and Words.of("Move the file") == nil and Words.of("Move 3 up") == nil and Words.of("Swap before it") == nil and Words.of("Move 3 before b") ~= nil and Words.of("Window is") == nil)
    desk:line("home.md", "Maximize")
    desk:wait("all the space", function(): true?
      return if desk:row("home.md").how == "all" then true else nil end
    end)
    desk:line("home.md", "Collapse")
    desk:wait("only the tag", function(): true?
      return if desk:row("home.md").how == "tag" then true else nil end
    end)
    local again = Desk.again(desk)
    again:heard("strip", function(said: Host.Message): boolean
      return said.rows == 1
    end)
    again:close()
  end)
end

local function test_a_program_restores_the_layout()
  Desk.run(function(desk)
    desk:line("home.md", "echo one")
    desk:text("+echo", "one")
    for _, name in ipairs({ "+Plan", "+Gone" }) do
      desk:line("home.md", name)
      desk:ctl(name, "move 3")
    end
    desk:line("home.md", "cat /mnt/acme/columns/layout > before")
    desk:wait("the layout", function(): string?
      local text = desk:file("before") or ""
      return if text ~= "" then text else nil end
    end)
    columns(desk, "home.md | +echo | +Plan +Gone")
    local seen = desk.seen
    -- One window closes, one comes in a column of the layout, one comes in a new column, and a column closes.
    desk:press("+Gone", "Del")
    desk:line("home.md", "+Beside")
    desk:ctl("+Beside", "move 1")
    desk:line("home.md", "+Far")
    desk:ctl("+Far", "move 4")
    desk:ctl(desk.column_ids[3]!, "delcol")
    columns(desk, "home.md +Beside | +echo | +Far +Plan")
    -- No column shows fewer windows than one.
    desk:put("before", ((desk:file("before") or ""):gsub('"windows":', '"rows":0,"windows":')))
    desk:line("home.md", "cat before > /mnt/acme/columns/layout; rm before")
    desk:wait("the end of the line", function(): true?
      return if desk:file("before") == nil then true else nil end
    end)
    desk:settle()
    columns(desk, "home.md +Beside | +echo | +Plan +Far")
    -- The columns that were in view come back into view.
    assert(desk.seen == seen, desk.seen .. ", and before " .. seen)
    desk:line("home.md", "cat /mnt/acme/columns/layout > after")
    local after = desk:wait("the layout after", function(): string?
      local text = desk:file("after") or ""
      return if text ~= "" then text else nil end
    end)
    assert(not after:find('"rows"', 1, true), after)
  end)
end

local function test_the_demo_restores_the_page()
  Desk.run(function(desk)
    desk:line("home.md", "echo one")
    desk:text("+echo", "one")
    desk:line("home.md", "Demo")
    for n = 1, 3 do
      desk:follow("+demo", "Next")
      desk:text("+demo", tostring(n) .. " of 3")
      desk:wait("the end of the step", function(): true?
        return if desk:window("+demo").body:find("Watch", 1, true) == nil then true else nil end
      end)
    end
    desk:text("+Comments", "0 open comments in demo/")
    columns(desk, "home.md | +echo | +demo demo/plan.md | demo/+Agent +Comments")
    local agent = desk:window("demo/+Agent").body
    assert(select(2, agent:gsub("answered and closed", "")) == 3 and agent:find("ask Sam", 1, true) ~= nil, agent)
    desk:follow("+demo", "Close the demo")
    desk:wait("the end of the demo", function(): true?
      return if desk:has("+demo") == nil then true else nil end
    end)
    assert(#desk.column_ids == 2, desk:picture())
    assert(desk:has("demo/plan.md") ~= nil and desk:has("demo/+Agent") == nil, desk:picture())
    -- The demo runs again although the plan has changes, and ends although nothing of the old page is there.
    desk:type("demo/plan.md", "my own")
    desk:line("home.md", "Demo")
    desk:follow("+demo", "Next")
    desk:commented("demo/plan.md", "say this shorter")
    assert(desk:file("demo/plan.md") == desk:window("demo/plan.md").body, desk:picture())
    desk:wait("the end of the step", function(): true?
      return if desk:window("+demo").body:find("Watch", 1, true) == nil then true else nil end
    end)
    local first, last = desk.column_ids[1]!, desk.column_ids[2]!
    for _, id in ipairs({ table.unpack(desk.columns[1]!) }) do
      desk:ctl(id, "del")
    end
    for _, id in ipairs({ table.unpack(desk.columns[2]!) }) do
      desk:ctl(id, "del")
    end
    desk:ctl(first, "delcol")
    desk:ctl(last, "delcol")
    desk:follow("+demo", "Close")
    desk:wait("the end of the second demo", function(): true?
      return if desk:has("+demo") == nil then true else nil end
    end)
  end, { files = quick_demo() })
end

local function test_the_demo_leaves_the_work_of_the_person()
  Desk.run(function(desk)
    desk:select("home.md", "text windows")
    desk:comment("home.md", "foo")
    desk:select("home.md", "")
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
    desk:commented("home.md", "foo")
  end, { files = quick_demo() })
end

local function test_a_program_opens_in_a_column_by_number()
  Desk.run(function(desk)
    desk:line("home.md", "echo hi")
    desk:over("+echo")
    desk:line("home.md", "for name in one two three; do printf 'column 3\\nrun sh %s.sh\\n' $name > /mnt/acme/new/ctl; done")
    desk:text("+sh3", "tick")
    desk:text("+sh2", "tick")
    desk:text("+sh", "tick")
    -- They take their places in the order of their first words.
    local three: mut {string} = {}
    for n, name in ipairs(desk:names()) do
      if n > 2 then three[#three + 1] = name end
    end
    table.sort(three)
    assert(#desk.columns == 3 and #desk.columns[3]! == 3 and table.concat(three, " ") == "+sh +sh2 +sh3", desk:picture())
    -- The page never showed one of them in another column.
    for _, said in ipairs(desk.said) do
      if said.kind == "layout" then
        local rows = said.columns or {}
        for i, one in ipairs(rows) do
          local row = if i < 3 then assert(Json.encode_any(one)) else "" end
          for _, name in ipairs({ "+sh", "+sh2", "+sh3" }) do
            assert(row:find('"' .. desk:window(name).id .. '"', 1, true) == nil, row)
          end
        end
      end
    end
    assert(desk.focused ~= desk:window("+sh3").id, "the person stays where they were")
    desk:starts("sh quiet.sh", 4)
    desk:wait("the end of the silent program", function(): true?
      return if desk:file("quiet") ~= nil then true else nil end
    end)
    desk:settle()
    assert(#desk.columns == 3, desk:picture())
    desk:line("home.md", "printf 'column x\\nrun sh one.sh\\n' > /mnt/acme/new/ctl")
    desk:text("+printf", "column")
  end, { files = { ["one.sh"] = "echo tick; sleep 100", ["two.sh"] = "echo tick; sleep 100", ["three.sh"] = "echo tick; sleep 100", ["quiet.sh"] = "echo > quiet" } })
end

--- A phone shows all windows of a column. There, the next window takes the space of one that closes, also in a
--- full column.
local function test_a_phone_keeps_a_column_full()
  Desk.run(function(desk)
    local function height(): number
      local sum = 0.0
      for i = #desk.said, 1, -1 do
        for _, column in ipairs(desk.said[i]!.columns or {}) do
          for _, one in ipairs(column.windows) do
            sum = sum + one.size
          end
        end
        if sum > 0 then break end
      end
      return sum
    end
    for _, name in ipairs({ "a.txt", "b.txt", "c.txt", "d.txt" }) do
      desk:line("home.md", "New " .. name)
      desk:window(name)
    end
    local full = height()
    desk:press("d.txt", "Del")
    desk:wait("the end of the window", function(): true?
      return if desk:has("d.txt") == nil then true else nil end
    end)
    assert(math.abs(height() - full) < 1, tostring(full) .. " is now " .. tostring(height()))
  end, { width = 500 })
end
