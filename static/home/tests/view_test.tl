--- The columns in view and their widths (lib/view.tl), and what the program of the windows does with them.

local Desk = require("tests.desk")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Test = require("cosmic.test")
local View = require("lib.view")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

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
    local rows: mut {Json.Value} = {}
    for i, one in ipairs(last()) do
      local windows: mut {Json.Value} = {}
      for _, window in ipairs(one.windows) do
        windows[#windows + 1] = { id = window.id, size = window.size }
      end
      rows[i] = { id = one.id, size = if i == 1 then 0.65 else 0.35 end, seen = i < 3, windows = Json.array(windows) }
    end
    desk:write("page/layout", assert(Json.encode(Json.array(rows))))
    sees(desk, "1,2")
    assert(last()[1]!.size == 0.65 and last()[2]!.size == 0.35, desk:picture())
    -- A click on the handle of a column.
    desk:write(desk.column_ids[2]! .. "/ctl", "size")
    desk:settle()
    assert(math.abs(last()[2]!.size - 0.68) < 0.001, tostring(last()[2]!.size))
  end)
end

--- A page can hold the view itself, as the apps for the Mac and the iPhone do.
local function test_a_page_that_holds_the_view()
  Desk.run(function(desk)
    desk.reports = true
    desk:press("page", "Newcol")
    desk:press("page", "Newcol")
    local first = desk.column_ids[1]!
    desk:write("page/view", '{"first":"' .. first .. '","fits":2,"shares":"{\\"2\\":[0.7,0.3]}"}')
    local said = #desk.said
    desk:write("page/ctl", "right")
    desk:heard("turn", function(one: Host.Message): boolean return one.by == 1 end, said)
    desk:write("page/ctl", "column 3")
    desk:heard("column", function(one: Host.Message): boolean return one.n == 3 end, said)
    desk:ctl("home.md", "show")
    sees(desk, "1,2")
    -- The columns of a layout come back into view, the first one last.
    desk:line("home.md", "win cat page/layout > before; win write page/layout < before; rm before")
    desk:heard("came", function(one: Host.Message): boolean return one.id == desk.column_ids[2] end, said)
    desk:heard("came", function(one: Host.Message): boolean return one.id == first end, said)
    -- This page goes round from the last column to the first one.
    local last = desk.column_ids[3]!
    desk:write("page/view", '{"first":"' .. last .. '","fits":2,"shares":"{}"}')
    desk:line("page", "New z.txt")
    desk:window("z.txt")
    assert(#desk.columns[3]! == 1, desk:picture())
    desk:write("page/view", '{"first":"' .. first .. '","fits":2,"shares":"{}"}')
    -- The new window goes to the last column that this page reported.
    desk:line("home.md", "echo hi")
    desk:text("+echo", "hi")
    assert(#desk.columns[2]! == 1, desk:picture())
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

local function test_a_refused_layout_shows_what_the_page_did_not_have()
  Desk.run(function(desk)
    desk:line("home.md", "New a.txt")
    local a = desk:window("a.txt").id
    local said = #desk.said + 1
    desk:write("page/layout", string.format('[{"id":%q,"size":1,"seen":true,"windows":[{"id":%q,"size":1,"seen":true}]}]', desk.column_ids[1]!, desk:window("home.md").id))
    assert(desk.refused ~= nil)
    -- The page takes nothing for such a window before the answer to its write.
    while desk.said[said]!.kind ~= "did" do said = said + 1 end
    desk:heard("layout", function(_: Host.Message): boolean return true end, said)
    desk:heard("tag", function(one: Host.Message): boolean return one.id == a end, said)
    desk:heard("body", function(one: Host.Message): boolean return one.id == a end, said)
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
    desk:ctl(order[1]!, "raise")
    shows("the first windows", up)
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
