--- The columns in view and their widths (lib/view.tl), and what the program of the windows does with them.

local Desk = require("tests.desk")
local Host = require("lib.host")
local Test = require("cosmic.test")
local View = require("lib.view")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Returns the numbers of the columns in view, and the width of each place in pixels, such as `2,3 600+400`.
local function shown(view: View): string
  local seen, wide: mut {string}, mut {string} = {}, {}
  for n = 1, #view.columns do
    if view:has(n) then seen[#seen + 1] = tostring(n) end
  end
  for i, one in ipairs(view:widths()) do
    wide[i] = tostring(math.floor((one * (if view.width > 0 then view.width else 1000 end)) + 0.5))
  end
  return table.concat(seen, ",") .. " " .. table.concat(wide, "+")
end

local function is(view: View, wanted: string)
  local got = shown(view)
  if got ~= wanted then error("got " .. got .. ", wanted " .. wanted, 2) end
end

--- Returns the view of a host that is `width` pixels wide, with the columns `a`, `b` and so on.
local function made(width: number, columns: string, count?: integer): View
  local view = View.new(count or 2)
  view.width = width
  local all: mut {string} = {}
  for id in columns:gmatch(".") do
    all[#all + 1] = id
  end
  view:lay(all)
  return view
end

local function test_the_view_moves_by_columns()
  local view = made(1000, "abcd")
  is(view, "1,2 600+400")
  assert(view:turn(1))
  -- Each column keeps its width while the view moves.
  is(view, "2,3 400+600")
  assert(view:turn(5))
  is(view, "3,4 600+400")
  assert(not view:turn(1), "nothing is at the right of the last one")
  assert(view:show(2))
  is(view, "2,3 400+600")
  assert(not view:show(3), "it is in view already")
  assert(view:show(4))
  is(view, "3,4 600+400")
  -- A column out of view has the width of the place where it would be.
  assert(view:width_of(1) == 0.6 and view:width_of(2) == 0.4 and view:width_of(4) == 0.4)
end

local function test_as_many_columns_as_fit()
  local view = made(1000, "abcd", 3)
  is(view, "1,2,3 333+333+333")
  assert(view:show(4))
  is(view, "2,3,4 333+333+333")
  view.width = 900
  view:settle()
  -- The minimum width of a column takes from what the others can spare.
  is(view, "2,3 540+360")
  view.width = 700
  is(view, "2,3 380+320")
  view.width = 500
  view:settle()
  is(view, "2 500")
  view.width = 1000
  is(view, "2,3,4 333+333+333")
  view.single = true
  is(view, "2 1000")
  -- The host has not said its width yet.
  is(made(0, "abc"), "1,2 600+400")
  is(made(0, ""), " ")
end

local function test_the_view_stays_when_columns_come_and_go()
  local view = made(1000, "abcde")
  view:show(4)
  is(view, "3,4 600+400")
  view:lay({ "a", "b", "d", "e" })
  assert(view.first == "d", view.first)
  view:lay({ "a", "b" })
  assert(view.first == "a", view.first)
  view:lay({ "a", "b", "c", "d" })
  view:show(4)
  -- The same places stay in view when columns change places.
  view:lay({ "d", "b", "a", "c" })
  assert(view.first == "a", view.first)
  view:lay({ "x", "d", "b", "a", "c" })
  assert(view.first == "a", view.first)
end

local function test_a_person_divides_the_width()
  local view = made(1000, "abc")
  view:most(1)
  is(view, "1,2 680+320")
  view:most(1)
  is(view, "1,2 500+500")
  view:most(3)
  is(view, "1,2 500+500")
  view:take("b", { 470, 530 })
  is(view, "2,3 470+530")
  -- A narrow page changes the widths only as long as it is narrow.
  view.width = 660
  is(view, "2,3 320+340")
  view:take("b", view:widths())
  view.width = 1000
  is(view, "2,3 470+530")
  local again = made(1000, "")
  again.first = "b"
  again:restore(view:stored())
  again:lay({ "a", "b", "c" })
  is(again, "2,3 470+530")
  again:restore("not JSON")
  again:restore('{"2":[1],"3":[0.5,0,0.5]}')
  is(again, "2,3 470+530")
end

--- Returns the numbers of the windows of the column `c` in view.
local function letters(view: View): string
  local out = ""
  for n = 1, #view.windows["c"]! do
    if view:shows("c", n) then out = out .. view.windows["c"]![n]! end
  end
  return out
end

--- Fills the column `c` with the windows `all`.
local function fill(view: View, all: string, stays?: string)
  local ids: mut {string} = {}
  for id in all:gmatch(".") do
    ids[#ids + 1] = id
  end
  view:fill({ c = ids }, stays)
end

local function test_a_column_shows_some_of_its_windows()
  local view = View.new(2)
  view.tops["c"] = "b"
  fill(view, "abcde")
  assert(letters(view) == "bcd", letters(view))
  assert(view:reveal("c", "a") and letters(view) == "abc", letters(view))
  assert(not view:reveal("c", "c") and not view:reveal("c", "x"))
  assert(view:reveal("c", "e") and letters(view) == "cde", letters(view))
  -- The next window takes the place of one that is gone, or else the one before it.
  fill(view, "abde")
  assert(letters(view) == "bde", letters(view))
  fill(view, "ab")
  assert(letters(view) == "ab", letters(view))
  -- A new window does not push that of the person out of view.
  view.rows = 2
  fill(view, "xyab", "b")
  assert(letters(view) == "ab", letters(view))
  view.tops["c"] = "x"
  fill(view, "xzyab", "y")
  assert(letters(view) == "zy", letters(view))
  -- Windows that change places leave the same places in view.
  fill(view, "abxzy")
  assert(letters(view) == "bx", letters(view))
  view.single = true
  assert(letters(view) == "abxzy", letters(view))
end

--- Returns `sizes` as whole numbers.
local function whole(sizes: {number}): string
  local out: mut {string} = {}
  for i, one in ipairs(sizes) do
    out[i] = tostring(math.floor(one + 0.5))
  end
  return table.concat(out, " ")
end

local function test_the_sizes_of_the_windows()
  local HUGE <const> = math.huge
  -- Two thirds of the space, which the others give by what they can spare.
  assert(whole(View.raised({ 200, 200, 200 }, 2, false, HUGE, 600)) == "100 400 100")
  assert(whole(View.raised({ 34, 200, 366 }, 1, false, HUGE, 600)) == "400 78 122", whole(View.raised({ 34, 200, 366 }, 1, false, HUGE, 600)))
  assert(whole(View.raised({ 200, 200, 200 }, 2, false, 250, 600)) == "175 250 175")
  -- It has more already.
  assert(whole(View.raised({ 50, 500, 50 }, 2, false, HUGE, 600)) == "50 500 50")
  -- It was not in view, and has no space yet.
  assert(whole(View.raised({ 300, 300, 7 }, 3, true, HUGE, 600)) == "100 100 400", whole(View.raised({ 300, 300, 7 }, 3, true, HUGE, 600)))
  local view = View.new(2)
  fill(view, "abc")
  local function clicks(id: string, now: {string: number}, wanted: string, how?: string): {string: number}
    local new = view:give("c", id, how, now, 600)
    local got = whole({ new["a"]!, new["b"]!, new["c"]! })
    if got ~= wanted then error("got " .. got .. ", wanted " .. wanted, 2) end
    return new
  end
  -- All the space, the share from before, only the tag, and all the space again.
  local now = clicks("a", { a = 300, b = 200, c = 100 }, "532 34 34")
  now = clicks("a", now, "300 200 100")
  now = clicks("a", now, "34 377 189")
  now = clicks("a", now, "532 34 34")
  -- Another window: the shares are still those from before.
  now = clicks("b", now, "34 532 34")
  now = clicks("b", now, "300 200 100", "share")
  assert(view.given["c"]!.tag)
  -- Without sizes from before, all are equal.
  view.given["c"] = nil
  local _ = clicks("b", now, "200 200 200", "share")
end

--- Waits until the page shows the columns `numbers`.
local function sees(desk: Desk, numbers: string)
  desk:wait("the columns " .. numbers .. " in view, not " .. desk.seen, function(): true?
    return if desk.seen == numbers then true else nil end
  end)
end

--- An act of the person names the column that they saw, so it is right also if a program has moved the columns or the view in the meantime.
local function test_an_act_names_its_column()
  Desk.run(function(desk)
    for n = 2, 5 do
      desk:line("home.md", "New " .. tostring(n) .. ".txt")
      desk:window(tostring(n) .. ".txt")
      desk:line(tostring(n) .. ".txt", "Move " .. tostring(n))
    end
    desk:write("page/ctl", "column 1")
    sees(desk, "1,2")
    local ids: mut {string} = {}
    for _, id in ipairs(desk.column_ids) do
      ids[#ids + 1] = id
    end
    -- The person sees the columns 1 and 2. A program brings 3 and 4 into view, and then a swipe to the next column arrives.
    desk:line("home.md", "echo column 4 > /mnt/acme/screens/main/ctl")
    sees(desk, "3,4")
    desk:write("page/ctl", "turn 1 " .. ids[1]!)
    sees(desk, "2,3")
    -- A program moves the last column to the front. The number that the person presses is that of the column 3 before.
    desk:line("home.md", "echo move 5 1 > /mnt/acme/columns/ctl")
    desk:wait("the column at the front", function(): true?
      return if desk.column_ids[1] == ids[5] then true else nil end
    end)
    desk:write("page/ctl", "column " .. ids[4]!)
    sees(desk, "4,5")
    desk:ctl("2.txt", "move " .. ids[3]!)
    desk:wait("the window in the third column", function(): true?
      return if table.concat(desk.columns[4]!, " ") == desk:id_of("3.txt") .. " " .. desk:id_of("2.txt") then true else nil end
    end)
    desk:write(ids[3]! .. "/ctl", "swap " .. ids[1]!)
    desk:wait("the two columns with their places changed", function(): true?
      return if desk.column_ids[2] == ids[3] and desk.column_ids[4] == ids[1] then true else nil end
    end)
  end)
end

local function test_the_program_holds_the_view()
  Desk.run(function(desk)
    for _, name in ipairs({ "a.txt", "b.txt" }) do
      desk:line("home.md", "New " .. name)
      desk:window(name)
      desk:line(name, "Move " .. (if name == "a.txt" then "2" else "3" end))
    end
    sees(desk, "1,2")
    -- The layout with the window in view comes before the message that goes there.
    local said = #desk.said
    desk:write("page/ctl", "column 3")
    local b = desk:window("b.txt").id
    desk:heard("focus", function(one: Host.Message): boolean return one.id == b end, said)
    local order: mut {string} = {}
    for i = said + 1, #desk.said do
      local kind = desk.said[i]!.kind
      if kind == "layout" or kind == "focus" then order[#order + 1] = kind end
    end
    assert(table.concat(order, " ") == "layout focus", table.concat(order, " "))
    sees(desk, "2,3")
    desk:write("page/ctl", "right")
    sees(desk, "2,3")
    desk:write("page/ctl", "left")
    sees(desk, "1,2")
    desk:write("page/ctl", "turn 1")
    sees(desk, "2,3")
    -- A press on the number goes to the window where the person was last.
    desk:press("page", "Newcol")
    sees(desk, "3,4")
    desk:ctl("home.md", "focus")
    sees(desk, "1,2")
    desk:line("page", "Show 3 Columns")
    sees(desk, "1,2,3")
    desk.width = 700
    desk:settle()
    sees(desk, "1,2")
    -- The view stays after a new start.
    desk:write("page/ctl", "right")
    sees(desk, "2,3")
    local again = Desk.again(desk)
    sees(again, "2,3")
    again:close()
  end, { width = 1000 })
end

local function test_a_new_column_takes_the_cursor_to_its_tag()
  Desk.run(function(desk)
    --- Returns the id of the part whose tag the program gave the cursor after the first `from` lines, or "".
    local function cursor(from: integer): string
      for i = from + 1, #desk.said do
        local one = desk.said[i]!
        if one.kind == "cursor" and one.to == nil then return one.id or "" end
      end
      return ""
    end
    for _, does in ipairs({ function() desk:press("page", "Newcol") end, function()
      desk:line("home.md", "Newcol")
    end }) do
      local from = #desk.said
      does()
      desk:settle()
      local id = cursor(from)
      assert(id ~= "" and id == desk.column_ids[#desk.column_ids], id .. "\n" .. desk:picture())
    end
    -- A program that makes a column does not take the cursor of the person.
    local from, before = #desk.said, #desk.columns
    desk:line("home.md", "mkdir /mnt/acme/columns/another")
    desk:wait("another column", function(): true?
      return if #desk.columns > before then true else nil end
    end)
    desk:settle()
    assert(cursor(from) == "", cursor(from))
  end)
end

local function test_the_column_of_the_person_stays_when_the_page_gets_narrow()
  Desk.run(function(desk)
    desk:press("page", "Newcol")
    desk:line("home.md", "New a.txt")
    desk:window("a.txt")
    desk:line("a.txt", "Move 2")
    desk:write("page/ctl", "column 2")
    desk:ctl("a.txt", "held 0")
    desk:wait("both columns in view, not " .. desk.seen, function(): true?
      return if desk.seen == "1,2" then true else nil end
    end)
    desk.width = 500
    desk:room()
    sees(desk, "2")
  end)
end

local function test_a_drag_changes_the_view()
  Desk.run(function(desk)
    desk:press("page", "Newcol")
    desk:press("page", "Newcol")
    sees(desk, "2,3")
    --- Returns the last layout that the program sent.
    local function last(): {Host.Column}
      for i = #desk.said, 1, -1 do
        if desk.said[i]!.columns ~= nil then return desk.said[i]!.columns! end
      end
      return {}
    end
    -- The host has moved to the first column with a finger, and divides the width of both columns in view.
    desk:write(desk.column_ids[1]! .. "/ctl", "first")
    sees(desk, "1,2")
    desk:write(desk.column_ids[2]! .. "/ctl", "divide " .. tostring(desk.width * 0.65))
    sees(desk, "1,2")
    assert(last()[1]!.size == 0.65 and last()[2]!.size == 0.35, desk:picture())
    -- A click on the handle of a column.
    desk:write(desk.column_ids[2]! .. "/ctl", "size")
    desk:settle()
    assert(math.abs(last()[2]!.size - 0.68) < 0.001, tostring(last()[2]!.size))
  end)
end

local function test_a_window_that_a_person_moves_stays_in_view()
  Desk.run(function(desk)
    for _, name in ipairs({ "a.txt", "b.txt" }) do
      desk:line("page", "New " .. name)
      desk:window(name)
    end
    desk:press("page", "Newcol")
    desk:line("home.md", "New c.txt")
    desk:window("c.txt")
    desk:line("c.txt", "Move 2")
    for _, place in ipairs({ "1d", "2", "1a", "2", "1" }) do
      desk:line("c.txt", "Move " .. place)
      assert((" " .. desk:shown() .. " "):find(" c.txt ", 1, true) ~= nil, place .. ": " .. desk:shown())
    end
  end)
end

local function test_the_place_and_the_sizes_after_a_drag()
  local function dropped(sizes: {number}, size: number, y: number): string
    local now = View.dropped(sizes, size, y, 400)
    local out = tostring(now.at) .. ":"
    for _, one in ipairs(now.sizes) do
      out = out .. " " .. string.format("%.0f", one)
    end
    return out
  end
  assert(dropped({}, 50, 10) == "1: 400", dropped({}, 50, 10))
  -- It takes the rest of the window under it.
  assert(dropped({ 100, 100 }, 50, 130) == "3: 100 34 66", dropped({ 100, 100 }, 50, 130))
  assert(dropped({ 100, 100 }, 50, 60) == "2: 60 40 100", dropped({ 100, 100 }, 50, 60))
  assert(dropped({ 100 }, 50, 900) == "2: 66 34", dropped({ 100 }, 50, 900))
  -- At the top, it comes before the first one, with its own height if there is space for that.
  assert(dropped({ 100, 100 }, 50, 3) == "1: 50 50 100", dropped({ 100, 100 }, 50, 3))
  assert(dropped({ 40 }, 50, 0) == "1: 34 34", dropped({ 40 }, 50, 0))
  assert(View.divided(200, 50) == 50 and View.divided(200, 190) == 166 and View.divided(200, 10) == 34)
  local view = made(1000, "abcd")
  assert(view:divide(2, 900) and not view:divide(1, 400) and not view:divide(3, 400))
  is(view, "1,2 680+320")
  assert(view:turn(1))
  assert(view:divide(3, 500))
  is(view, "2,3 500+500")
end

--- A column can have a number of its own, which counts before that of the page, also in the next run.
local function test_a_column_has_its_own_number_of_windows()
  Desk.run(function(desk)
    for _, name in ipairs({ "a.txt", "b.txt", "c.txt", "d.txt" }) do
      desk:line("page", "New " .. name)
      desk:window(name)
    end
    local function shows(its: Desk, n: integer)
      its:wait(tostring(n) .. " windows", function(): true?
        return if select(2, its:shown():gsub("%S+", "")) == n then true else nil end
      end)
    end
    desk:line("a.txt", "Show 4 Windows")
    shows(desk, 4)
    desk:line("page", "Show 2 Windows")
    desk:heard("strip", function(said): boolean return said.rows == 2 end)
    shows(desk, 4)
    local again = Desk.again(desk)
    shows(again, 4)
    again:line(again.column_ids[1]!, "Show Windows")
    shows(again, 2)
    again:line(again.column_ids[1]!, "Show 1 Window")
    shows(again, 1)
    again:close()
  end)
end

local function test_a_dropped_window_comes_into_view()
  Desk.run(function(desk)
    for _, name in ipairs({ "a.txt", "b.txt", "c.txt" }) do
      desk:line("page", "New " .. name)
      desk:window(name)
    end
    local column = desk.column_ids[1]!
    desk:line("page", "Show 2 Windows")
    desk:heard("strip", function(said: Host.Message): boolean return said.rows == 2 end)
    desk:heard("layout", function(_: Host.Message): boolean
      return select(2, desk:shown():gsub("%S+", "")) == 2
    end)
    local b = desk:id_of("b.txt")
    desk:write(b .. "/ctl", "focus")
    -- Each place shows as many windows as before, from the same one on, and the view moves only as far as the window needs.
    for _, y in ipairs({ 0, 40, 5000 }) do
      desk:write(b .. "/ctl", "drop " .. column .. " " .. tostring(y))
      assert((" " .. desk:shown() .. " "):find(" b.txt ", 1, true) ~= nil and select(2, desk:shown():gsub("%S+", "")) == 2, desk:shown())
    end
    -- The person divides the space of both.
    local first, last = desk:shown():match("^(%S+) (%S+)$")
    desk:write(desk:id_of(last or "") .. "/ctl", "divide 100")
    assert(desk:row(first or "").size == 100, desk:picture())
    desk:write(desk:id_of(first or "") .. "/ctl", "divide 100")
    assert((desk.refused or ""):find("nothing is in view before", 1, true) ~= nil, desk.refused)
  end)
end

local function test_the_program_names_the_active_window()
  Desk.run(function(desk)
    for _, name in ipairs({ "a.txt", "b.txt" }) do
      desk:line("page", "New " .. name)
      desk:window(name)
    end
    local order = desk:names()
    local one, two, three = desk:id_of(order[1]!), desk:id_of(order[2]!), desk:id_of(order[3]!)
    local first = desk.column_ids[1]!
    --- Does `act` as the host does, and checks which window the program made active, or that it named none.
    local function acts(path: string, act: string, wanted: string)
      desk.active = ""
      desk:write(path .. "/ctl", act)
      assert(desk.active == wanted, act .. ": " .. desk.active .. ", not " .. wanted .. desk:picture())
    end
    -- A scroll goes through the windows of its column, and not beyond the last one.
    acts(one, "held {}", "")
    acts(first, "next", two)
    acts(first, "next", three)
    acts(first, "next", "")
    acts(first, "previous", two)
    acts(two, "dot {}", "")
    -- What the host wrote for the last window before it took the new one does not count.
    acts(first, "next", three)
    desk:write(two .. "/ctl", "held {}\nseen ")
    acts(three, "dot {}", "")
    acts(first, "previous", two)
    acts(two, "dot {}", "")
    -- A column that is not active begins with the window where the person was last.
    acts("page", "newcol", "")
    acts(one, "held {}", "")
    local second = desk.column_ids[2]!
    acts(three, "drop " .. second .. " 0", "")
    acts(second, "next", three)
    acts(first, "next", one)
    -- An act on the layout changes the active window only if that leaves the view: then it is the one where the person was last.
    acts("page", "newcol", three)
    acts("page", "column 1", one)
    acts(second, "first", three)
    acts(first, "first", "")
    acts(two, "held {}", "")
    acts(second, "move 1", "")
    acts(first, "move 1", "")
    acts("page", "turn 1", three)
    acts("page", "turn -1", "")
    acts(two, "held {}", "")
    -- In the map, the person can drag the active window out of view.
    acts(two, "move " .. desk.column_ids[3]! .. " 1", "")
    acts(second, "divide 500", one)
  end)
end

local function test_a_closed_window_gives_the_place_back()
  Desk.run(function(desk)
    desk:line("page", "New a.txt")
    desk:line("page", "New b.txt")
    local home, a = desk:id_of("home.md"), desk:window("a.txt").id
    --- Returns whether the program answers `act` with the last place in the window `id`.
    local function lost(id: string, act: string): string
      local before = #desk.said
      desk:write(id .. "/ctl", act)
      for i = before + 1, #desk.said do
        if desk.said[i]!.kind == "place" and desk.said[i]!.how == "lost" then
          return desk.said[i]!.id!
        end
      end
      return ""
    end
    desk:write(home .. "/ctl", "held {}")
    desk:write(a .. "/ctl", "held {}")
    desk:write("page/ctl", 'jumped {"from":{"id":"' .. home .. '","top":0},"to":{"id":"' .. a .. '","top":0}}')
    desk:write(home .. "/ctl", "held {}")
    desk:write(a .. "/ctl", "held {}")
    assert(lost(a, "del") == home, desk:picture())
    -- A program closes a window where the person is not.
    local before = #desk.said
    desk:line("home.md", "echo del > " .. desk:at("b.txt") .. "/ctl")
    desk:wait("the end of b.txt", function(): true?
      return if desk:has("b.txt") == nil then true else nil end
    end)
    for i = before + 1, #desk.said do
      assert(desk.said[i]!.kind ~= "place", desk:picture())
    end
  end)
end

local function test_the_program_holds_the_windows_in_view()
  Desk.run(function(desk)
    for _, name in ipairs({ "a.txt", "b.txt", "c.txt" }) do
      desk:line("page", "New " .. name)
      desk:window(name)
    end
    local function shows(what: string, wanted: string)
      desk:wait(what .. ": " .. wanted .. ", not " .. desk:shown(), function(): true?
        return if desk:shown() == wanted then true else nil end
      end)
    end
    local order = desk:names()
    assert(#order == 4 and #desk.columns == 1, desk:picture())
    local up, down = table.concat({ order[1]!, order[2]!, order[3]! }, " "), table.concat({ order[2]!, order[3]!, order[4]! }, " ")
    desk:ctl(order[4]!, "focus")
    shows("the last windows", down)
    -- A scroll goes to a window out of view, which gets two thirds of the space.
    desk:write(desk.column_ids[1]! .. "/ctl", "previous")
    shows("the next one above is in view already", down)
    desk:write(desk.column_ids[1]! .. "/ctl", "previous")
    desk:write(desk.column_ids[1]! .. "/ctl", "previous")
    shows("the first windows", up)
    assert(desk.active == desk:id_of(order[1]!), desk:picture())
    local all = 0.0
    for i = 1, 3 do
      all = all + desk:row(order[i]!).size
    end
    assert(math.abs(desk:row(order[1]!).size / all - 2 / 3) < 0.01, tostring(desk:row(order[1]!).size / all))
    -- A click on the handle.
    desk:ctl(order[1]!, "size")
    assert(desk:row(order[1]!).how == "all" and desk:row(order[2]!).size == 34, desk:picture())
    desk:ctl(order[1]!, "size")
    assert(desk:row(order[1]!).how == nil)
    desk:ctl(order[1]!, "size")
    assert(desk:row(order[1]!).how == "tag" and desk:row(order[1]!).size == 34)
    desk:line("page", "Show 1 Window")
    shows("one window, where the person was", order[1]!)
    local again = Desk.again(desk)
    assert(again:shown() == order[1]!, again:shown())
    again:close()
  end)
end
