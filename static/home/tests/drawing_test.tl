--- The marks on a window: how they follow their words, and the commands for them (lib/drawing.tl, lib/sheet.tl).

local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Drawing = require("lib.drawing")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Pins = require("lib.pins")
local Quote = require("lib.quote")
local Shape = require("cosmic.shape")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local MARK <const> = Shape.record_of("lib.pins.Mark")
local TEXT <const> = "# Soup\n\nBuy two cups of beans, and more beans.\n\nCook the beans.\n"

--- Returns the shape that a program wrote for the words `on` of `body`, with the numbers `points` if given.
local function one(kind: Pins.Kind, on: string, body: string, to?: string, points?: {number}): Drawing.Mark
  local shape: Pins.Shape = { kind = kind, on = assert(Quote.from(body, { quote = on })), to = if to ~= nil then assert(Quote.from(body, { quote = to })) else nil end, points = points }
  return Drawing.of({ id = "k3x9a7bq", path = "/home/s.md", state = "open", at = "", on = shape.on, shapes = { shape }, said = {} }, body)[1]!
end

--- Returns `mark`, which is on `was`, as a window shows it on the text `now`.
local function after(mark: Drawing.Mark, was: string, now: string): Drawing.Mark
  local shape = Drawing.shape(mark, was)
  return Drawing.of({ id = mark.id, path = "/home/s.md", state = "open", at = "", on = shape.on, shapes = { shape }, said = {} }, now)[1]!
end

local function test_a_mark_has_an_entry_for_its_conversation_and_for_each_shape()
  local function on(words: string): Quote.Point
    return assert(Quote.from(TEXT, { quote = words }))
  end
  local said: {Pins.Said} = { { at = "2026-12-29T05:00:00Z", text = "enough?" } }
  local mark: Pins.Mark = { id = "k3x9a7bq", path = "/home/s.md", state = "open", at = "", on = on("two cups"), shapes = { { kind = "box", on = on("two cups") }, { kind = "arrow", on = on("Cook"), to = on("two cups") } }, said = said }
  local all = Drawing.of(mark, TEXT)
  assert(#all == 3 and all[1]!.kind == "comment" and all[1]!.id == mark.id and all[1]!.on.text == "two cups")
  assert(all[2]!.id == mark.id and all[3]!.id == mark.id .. "-2" and all[3]!.to!.from == TEXT:find("two cups", 1, true))
  local part = Drawing.part_of(all[3]!.id)
  assert(part.id == mark.id and part.n == 2 and Drawing.part_of(mark.id).n == 1)
  local closed = Drawing.of({ id = mark.id, path = mark.path, state = "closed", at = "", on = mark.on, shapes = mark.shapes, said = said }, TEXT)
  assert(#closed == 1 and closed[1]!.closed == true)
  -- What the host gets is the same after a visit to the service.
  assert(assert(Json.encode_any(Drawing.shape(all[3]!, TEXT))) == assert(Json.encode_any(mark.shapes[2])))
end

--- Returns the words of `text` as a window shows them: each letter is 10 points wide, and each line 20 high. `left` is the number of units before it.
local function near(text: string, left?: integer): Host.Near
  local words: mut {Host.Word} = {}
  local y, at = 0, 1
  for line in text:gmatch("([^\n]*)\n?") do
    for from, word, past in line:gmatch("()([%w_\128-\255]+)()") do
      words[#words + 1] = { from = Lines.units(text, at + math.tointeger(from)! - 2), to = Lines.units(text, at + math.tointeger(past)! - 2), x = (math.tointeger(from)! - 1) * 10, y = y, w = #tostring(word) * 10, h = 20 }
    end
    y, at = y + 20, at + #line + 1
  end
  return { at = left or 0, text = text, words = Json.array(words) }
end

--- Returns the mark for a stroke on TEXT, whose text is `body` by now.
local function taken(its: Host.Stroke, marks?: {Drawing.Mark}, body?: string): Drawing.Mark
  local all = { kind = its.kind, id = its.id, points = its.points, path = its.path, text = its.text, moved = its.moved, on = its.on, to = its.to, near = its.near or near(TEXT) }
  return assert(Drawing.taken(marks or {}, all, body or TEXT))
end

local function test_a_stroke_is_on_the_words_that_it_covers()
  local function box(x1: number, y1: number, x2: number, y2: number): string
    return taken({ kind = "box", points = { x1, y1, x2, y2 } }).on.text
  end
  -- "Buy two cups of beans, and more beans." is the third line, from y = 40.
  assert(box(36, 38, 125, 62) == "two cups")
  assert(box(60, 38, 215, 62) == "cups of beans")
  -- Inside of a word, and beside all words.
  assert(box(45, 45, 60, 55) == "two")
  assert(box(500, 45, 600, 55) == "beans")
  assert(box(10, 300, 30, 340) == "Cook")
  assert(box(-5, 38, 400, 105) == "Buy two cups of beans, and more beans.\n\nCook the beans")
  -- A line below words, one through them, and a circle around them.
  local function pen(path: string): string return taken({ kind = "pen", path = path }).on.text end
  assert(pen("M42 63L80 64L118 63") == "two cups")
  assert(pen("M42 50L118 51") == "two cups")
  assert(pen("M35 50L80 36L125 50L80 64L35 50") == "two cups")
  --- Returns the words that a shape is around, and those that it goes through.
  local function words(kind: Host.Shape, points?: {number}, path?: string): string
    local mark = taken({ kind = kind, points = points, path = path })
    return table.concat(mark.encloses or {}, "|") .. " / " .. table.concat(mark.crosses or {}, "|")
  end
  local boxed, round = words("box", { 36, 38, 125, 62 }), words("pen", nil, "M35 50L80 36L125 50L80 64L35 50")
  assert(boxed == "two cups / " and round == "two cups / ", boxed .. ", " .. round)
  local below = words("pen", nil, "M42 63L80 64L118 63")
  assert(below == " / two cups", below)
  -- A line down through two lines of the text names a word of each.
  local down = words("pen", nil, "M50 42L55 100")
  assert(down == " / two|the", down)
  local arrow = taken({ kind = "arrow", points = { 60, 65, 60, 78 } })
  assert(arrow.on.text == "two" and arrow.to!.text == "the")
  assert(taken({ kind = "text", points = { 170, 75 }, text = "how many?" }).on.text == "beans")
  local on = taken({ kind = "box", points = { 36, 38, 125, 62 } }).on
  assert(on.from == TEXT:find("two cups", 1, true) and table.concat(on.box!, " ") == "40 40 80 20")
end

local function test_a_stroke_beside_no_words_or_on_a_picture()
  local empty = assert(Drawing.taken({}, { kind = "box", points = { 1, 2, 30, 40 }, near = near("") }, ""))
  assert(empty.on.text == "")
  local alone: Host.Near = { at = 0, text = "", words = { { from = 0, to = 0, x = 0, y = 0, w = 200, h = 100 } } }
  local framed = assert(Drawing.taken({}, { kind = "box", points = { -5, -5, 210, 110 }, near = alone }, ""))
  assert(framed.encloses == nil and framed.crosses == nil)
  local none, why = Drawing.taken({}, { kind = "erase", path = "M1 2L3 4", near = alone }, "")
  assert(none == nil and tostring(why):find("erase", 1, true) ~= nil)
  local at = Drawing.sent({ empty }, "")[1]!
  assert(at.points![2]![3] == 30 and at.on.wide == nil)
  -- A picture is a word, with its source. A mark on it and its words is only on the picture, because its size changes alone. One without a source is the whole text of its window.
  local body = "Look: ![a](a.png) here"
  local picture: Host.Near = { at = 0, text = body, words = { { from = 0, to = 4, x = 0, y = 90, w = 40, h = 20 }, { from = 6, to = 17, x = 60, y = 0, w = 200, h = 100 } } }
  local mark = assert(Drawing.taken({}, { kind = "box", points = { 100, 20, 120, 40 }, near = picture }, body))
  assert(mark.on.text == "![a](a.png)")
  local sent = Drawing.sent({ mark }, body)[1]!
  assert(sent.on.wide == 200 and sent.points![1]![3] == 40)
  assert(assert(Drawing.taken({}, { kind = "box", points = { -5, -5, 270, 120 }, near = picture }, body)).on.text == "![a](a.png)")
  local named = Drawing.sent({ one("box", "![a](a.png)", body) }, body)[1]!
  assert(named.on.picture == true and named.on.wide == nil and named.points![2]![1] == 1)
  -- Its description can contain parentheses. Two pictures are not one.
  local function wide(text: string): number?
    local on = assert(Drawing.taken({}, { kind = "box", points = { 1, 1, 9, 9 }, near = { at = 0, text = text, words = { { from = 0, to = #text, x = 0, y = 0, w = 50, h = 20 } } } }, text))
    return Drawing.sent({ on }, text)[1]!.on.wide
  end
  assert(wide("![Plan (old)](plan.png)") == 50 and wide("![a](b (1).png)") == 50 and wide("![a](a.png) ![b](b.png)") == nil)
  local whole = assert(Drawing.taken({}, { kind = "pen", path = "M10 10L40 40", near = { at = 0, text = "", words = { { from = 0, to = 0, x = 5, y = 5, w = 300, h = 100 } } } }, body))
  local its = Drawing.sent({ whole }, body)[1]!
  assert(its.on.from == 0 and its.on.to == 0 and its.on.wide == 300 and its.path == "M5 5L35 35", its.path)
end

local function test_each_point_of_a_mark_stays_with_a_corner_of_its_words()
  local function sent(mark: Drawing.Mark, body?: string): Host.Mark
    return Drawing.sent({ mark }, body or TEXT)[1]!
  end
  local function points(mark: Drawing.Mark, body?: string): string
    return assert(Json.encode_any(sent(mark, body).points!))
  end
  local drawn = taken({ kind = "box", points = { 36, 38, 125, 63 } })
  assert(points(drawn) == "[[0,0,-4,-2],[1,1,5,3]]", points(drawn))
  -- Without its words, it keeps its size at the next letter, or at the last one.
  local less = TEXT:gsub("two cups ", "")
  local gone = after(drawn, TEXT, less)
  local its = sent(gone, less)
  assert(its.pale == true and less:sub(its.on.from + 1, its.on.to) == "o" and points(gone, less) == "[[0,0,-4,-2],[0,0,85,23]]", points(gone, less))
  local short = "# Soup\n\nBuy é.\n"
  its = sent(after(drawn, TEXT, short), short)
  assert(its.pale == true and its.on.from == 12 and its.on.to == 13)
  its = sent(after(drawn, TEXT, "# Soup\n\nBuy "), "# Soup\n\nBuy ")
  assert(its.pale == true and its.on.from == 10 and its.on.to == 11)
  -- A program can write only the words. The numbers of a point without a rectangle count from the start of the text.
  assert(points(one("box", "two cups", TEXT)) == "[[0,0,-4,-2],[1,1,4,2]]")
  assert(sent(one("arrow", "Buy", TEXT, "Cook")).points == nil)
  its = sent(one("box", "two cups", TEXT, nil, { 7, 8, 17, 18 }))
  assert(its.on.from == 0 and its.on.to == 0 and its.points![2]![3] == 17 and its.points![2]![1] == 0)
end

local function test_two_lines_on_two_rows_have_the_rectangle_of_all_words_between_them()
  local body = "aa bb two\ncc dd cups ee"
  local all = near(body)
  local function on(path: string): Drawing.Place
    return assert(Drawing.taken({}, { kind = "pen", path = path, near = all }, body)).on
  end
  local first, second = on("M60 21L90 21"), on("M60 41L100 41")
  assert(first.text == "two" and second.text == "cups")
  local both = Drawing.joined(first, second, all, body)
  assert(both.text == "two\ncc dd cups" and table.concat(both.box!, " ") == "0 0 100 40", table.concat(both.box!, " "))
  -- Without all of the words, the mark stays on the first ones.
  assert(Drawing.joined(first, second, { at = 0, text = body, words = Json.array({ all.words[6]! }) }, body) == first)
end

local function test_a_moved_end_of_an_arrow_leaves_the_other_one()
  local first = taken({ kind = "arrow", points = { 60, 65, 60, 78 } })
  local now = taken({ kind = "arrow", id = first.id, moved = 2, points = { 60, 65, 100, 62 }, on = { 40, 40, 30, 20 } }, { first })
  assert(now.on.text == "two" and now.to!.text == "cups" and now.on.from == first.on.from)
  -- The numbers of an arrow of a program can count from the start of the text. The other end keeps them.
  local loose = one("arrow", "two", TEXT, "Cook", { 60, 90, 10, 100 })
  local its = Drawing.sent({ taken({ kind = "arrow", id = loose.id, moved = 2, points = { 60, 90, 100, 62 }, on = { 0, 0, 0, 0 } }, { loose }) }, TEXT)[1]!
  assert(its.on.to == 0 and its.points![1]![3] == 60 and its.points![1]![4] == 90)
  -- New words of a text change nothing else.
  local label = taken({ kind = "text", points = { 170, 75 }, text = "how many?" })
  local again = assert(Drawing.taken({ label }, { kind = "text", id = label.id, text = "why?" }, TEXT))
  assert(again.text == "why?" and again.on == label.on and again.points == label.points)
  local none, why = Drawing.taken({}, { kind = "text", id = "m9", text = "why?" }, TEXT)
  assert(none == nil and tostring(why):find("there is no text with the id m9", 1, true) ~= nil)
end

local function test_a_stroke_keeps_only_the_points_that_it_needs()
  local straight: mut {string} = {}
  for i = 0, 100 do
    straight[#straight + 1] = tostring(i) .. " " .. tostring((i % 2) * 0.3)
  end
  local path = taken({ kind = "pen", path = "M" .. table.concat(straight, "L") .. "M0 0L50 50L100 0" }).path!
  assert(path == "M0 0L100 0M0 0L50 50L100 0", path)
end

local function test_a_long_text_has_lines()
  local lines = Drawing.sent({ taken({ kind = "text", points = { 0, 0 }, text = "one two three four five six seven eight nine" }) }, TEXT)[1]!.lines!
  assert(table.concat(lines, "|") == "one two three four five six seven|eight nine", table.concat(lines, "|"))
end

local function test_a_stroke_fits_a_text_that_changed_meanwhile()
  local at = TEXT:find("two cups", 1, true)! - 1
  local function on(now: string): Drawing.Place
    return taken({ kind = "box", points = { 36, 38, 125, 62 } }, nil, now).on
  end
  assert(on("New line.\n" .. TEXT).from == at + 11)
  assert(on((TEXT:gsub("two cups ", ""))).text == "two cups")
  -- Units are not bytes, in the text and before it.
  local body = "é😀\nfür zwei Tassen"
  local mark = assert(Drawing.taken({}, { kind = "box", points = { 45, -1, 200, 21 }, near = near("für zwei Tassen", 4) }, body))
  assert(mark.on.text == "zwei Tassen" and mark.on.from == body:find("zwei", 1, true), mark.on.text)
end

local function test_a_picture_of_the_marks_has_each_kind()
  local svg = Drawing.picture({ one("box", "two cups", TEXT, nil, { 1, 2, 31, 22 }), one("arrow", "Buy", TEXT, "Cook", { 1, 2, 3, -4 }) }, "s.md")
  assert(svg!:find("<title>Box around “two cups”</title>", 1, true) ~= nil and svg!:find("<line ", 1, true) ~= nil, svg)
end

--- Returns the words of a spot in the text of a window.
local function words_of(desk: Desk, id: string, spot: Host.Spot): string
  local body = desk:window(id).body
  return body:sub(Lines.byte(body, spot.from) + 1, Lines.byte(body, spot.to))
end

--- Waits until the page has marks for the window `name` whose words are `words`, with a space between them.
local function drawn(desk: Desk, name: string, words: string): Host.Message
  local id = desk:window(name).id
  return desk:wait("the marks on: " .. words, function(): Host.Message?
    for i = #desk.said, 1, -1 do
      local said = desk.said[i]!
      if said.kind == "drawing" and said.id == id then
        local all: mut {string} = {}
        for n, mark in ipairs(said.marks!) do
          all[n] = if mark.pale == true then "-" else words_of(desk, id, mark.on) end
        end
        return if table.concat(all, " ") == words then said else nil end
      end
    end
    return nil
  end)
end

--- Draws a box around the first `words` in a window, as the page does.
local function box(desk: Desk, name: string, words: string)
  local from = desk:place(name, words)
  desk:ctl(name, "stroke " .. assert(Json.encode({ kind = "box", points = Json.array({ 0, 0, 9, 9 }), near = { at = from, text = words, words = Json.array(if words == "" then {} else { { from = 0, to = #words, x = 1, y = 2, w = 3, h = 4 } } end) } })))
  assert(desk.refused == nil, desk.refused)
end

--- Returns the lines of `/mnt/marks/FILE`. The service starts after the windows.
local function marks_of(desk: Desk, file: string): {Pins.Mark}
  desk:line("home.md", "until cat /mnt/marks/" .. file .. " 2>/dev/null; do sleep 0.05; done; echo end")
  desk:text("+until", "end")
  local out: mut {Pins.Mark} = {}
  for line in desk:over("+until").body:gmatch("{[^\n]+") do
    out[#out + 1] = assert(MARK:decode_into(line))
  end
  return out
end

--- Waits until the service has `count` open marks, and returns them.
local function stored(desk: Desk, count: integer): {Pins.Mark}
  return desk:wait(tostring(count) .. " marks in the service", function(): {Pins.Mark}?
    local all = marks_of(desk, "index")
    return if #all == count then all else nil end
  end)
end

local function test_the_tag_has_the_tools_while_the_person_draws()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:commands("s.md", "Source Get Del")
    desk:press("s.md", "Draw")
    desk:commands("s.md", "Source Get Del Pen Arrow Box Text Erase Done")
    assert(drawn(desk, "s.md", "").tool == "pen")
    desk:press("s.md", "Box")
    assert(drawn(desk, "s.md", "").tool == "box")
    box(desk, "s.md", "two cups")
    box(desk, "s.md", "Cook")
    local both = drawn(desk, "s.md", "two cups Cook").marks!
    -- All that the person draws until `Done` is one mark.
    local mark = stored(desk, 1)[1]!
    assert(#mark.shapes == 2 and mark.on.quote == "two cups" and mark.path:find("/s%.md$") ~= nil and both[2]!.id == mark.id .. "-2")
    -- `Undo` is about the marks now.
    desk:commands("s.md", "Source Get Del Undo Pen Arrow Box Text Erase Done")
    desk:press("s.md", "Undo")
    drawn(desk, "s.md", "two cups")
    desk:press("s.md", "Redo")
    drawn(desk, "s.md", "two cups Cook")
    -- Without a mark, `Erase` is a tool.
    desk:press("s.md", "Erase")
    assert(drawn(desk, "s.md", "two cups Cook").tool == "erase")
    desk:window("s.md").held = { mark = both[1]!.id }
    desk:press("s.md", "Erase")
    local left = drawn(desk, "s.md", "Cook").marks!
    desk:press("s.md", "Done")
    desk:commands("s.md", "Source Get Del")
    assert(drawn(desk, "s.md", "Cook").tool == nil)
    -- The next drawing is a mark of its own, and one without shapes is gone.
    box(desk, "s.md", "two cups")
    drawn(desk, "s.md", "Cook two cups")
    stored(desk, 2)
    desk:ctl("s.md", "erase " .. left[1]!.id)
    drawn(desk, "s.md", "two cups")
    stored(desk, 1)
  end, { files = { ["s.md"] = TEXT } })
end

local function test_the_marks_follow_an_edit_and_stay_after_a_reload()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:press("s.md", "Source")
    box(desk, "s.md", "two cups")
    drawn(desk, "s.md", "two cups")
    desk:type("s.md", "Now:\n" .. TEXT)
    desk:type("s.md", "Now:\n" .. TEXT:gsub("two cups ", ""))
    drawn(desk, "s.md", "-")
    desk:press("s.md", "Undo")
    drawn(desk, "s.md", "two cups")
    desk:press("s.md", "Put")
    local again = Desk.again(desk)
    drawn(again, "s.md", "two cups")
    again:close()
  end, { files = { ["s.md"] = TEXT } })
end

local function test_lines_soon_after_each_other_are_one_shape()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:press("s.md", "Draw")
    local from, text = desk:place("s.md", "two"), "two"
    local words: {Host.Word} = { { from = 0, to = 3, x = 0, y = 0, w = 30, h = 20 } }
    local function line(path: string)
      desk:ctl("s.md", "stroke " .. assert(Json.encode_any({ kind = "pen", path = path, near = { at = from, text = text, words = Json.array(words) } })))
      assert(desk.refused == nil, desk.refused)
    end
    line("M0 0L10 10")
    text = "two cups"
    words = { { from = 0, to = 3, x = 40, y = 0, w = 30, h = 20 }, { from = 4, to = 8, x = 0, y = 0, w = 30, h = 20 } }
    line("M10 0L0 10")
    local one_mark = drawn(desk, "s.md", "two cups")
    assert(one_mark.marks![1]!.path == "M0 0L10 10M10 0L0 10", one_mark.marks![1]!.path)
    -- One that is far away is another shape, and `Undo` takes back one line.
    from, text = from + 4, "cups"
    words = { { from = 0, to = 4, x = 0, y = 0, w = 30, h = 20 } }
    line("M200 0L210 10")
    drawn(desk, "s.md", "two cups cups")
    desk:press("s.md", "Undo")
    desk:press("s.md", "Undo")
    assert(drawn(desk, "s.md", "two").marks![1]!.path == "M0 0L10 10")
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_program_draws()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:window("s.md")
    stored(desk, 0)
    desk:line("home.md", [[echo "{\"path\": \"$HOME/s.md\", \"shapes\": [{\"kind\": \"box\", \"on\": {\"quote\": \"two cups\"}}, {\"kind\": \"arrow\", \"on\": {\"quote\": \"Cook\"}, \"to\": {\"quote\": \"two cups\"}}]}" > /mnt/marks/new]])
    local both = drawn(desk, "s.md", "two cups Cook").marks!
    assert(both[2]!.to ~= nil)
    -- The person can move and remove a shape of it.
    desk:ctl("s.md", "erase " .. both[2]!.id)
    drawn(desk, "s.md", "two cups")
    desk:line("home.md", "echo delete > /mnt/marks/" .. both[1]!.id .. "/ctl")
    drawn(desk, "s.md", "")
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_drawing_can_have_a_conversation()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:window("s.md")
    box(desk, "s.md", "two cups")
    local id = drawn(desk, "s.md", "two cups").marks![1]!.id
    desk:line("home.md", "echo enough > /mnt/marks/" .. id .. "/said")
    assert(desk:commented("s.md", "enough") == "two cups")
    -- Without its shapes, the conversation stays.
    desk:ctl("s.md", "erase " .. id)
    drawn(desk, "s.md", "")
    assert(desk:commented("s.md", "enough") == "two cups" and #stored(desk, 1)[1]!.shapes == 0)
  end, { files = { ["s.md"] = TEXT } })
end

local function test_shapes_keep_their_ids_when_one_goes()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:press("s.md", "Draw")
    for _, words in ipairs({ "Soup", "two cups", "Cook" }) do
      box(desk, "s.md", words)
    end
    local all = drawn(desk, "s.md", "Soup two cups Cook").marks!
    desk:ctl("s.md", "erase " .. all[1]!.id)
    local left = drawn(desk, "s.md", "two cups Cook").marks!
    assert(left[1]!.id == all[2]!.id and left[2]!.id == all[3]!.id)
    -- A second press does nothing.
    desk:ctl("s.md", "erase " .. all[1]!.id)
    box(desk, "s.md", "more")
    assert(drawn(desk, "s.md", "two cups Cook more").marks![3]!.id == all[1]!.id .. "-4")
    desk:ctl("s.md", "erase " .. all[3]!.id)
    drawn(desk, "s.md", "two cups more")
    -- `Undo` and `Redo` bring the ids back too.
    local function ids(words: string, wanted: string)
      local out: mut {string} = {}
      for i, mark in ipairs(drawn(desk, "s.md", words).marks!) do
        out[i] = mark.id:match("%-%d+$") or "-1"
      end
      assert(table.concat(out, " ") == wanted, words .. ": " .. table.concat(out, " "))
    end
    desk:press("s.md", "Undo")
    ids("two cups Cook more", "-2 -3 -4")
    desk:press("s.md", "Undo")
    ids("two cups Cook", "-2 -3")
    desk:press("s.md", "Undo")
    ids("Soup two cups Cook", "-1 -2 -3")
    desk:press("s.md", "Redo")
    ids("two cups Cook", "-2 -3")
    -- After a script closed the mark, `Undo` fails for its steps, and goes on to those before them.
    desk:line("home.md", "echo state closed > /mnt/marks/" .. all[1]!.id .. "/ctl")
    drawn(desk, "s.md", "")
    for _ = 1, 6 do
      desk:press("s.md", "Undo")
    end
    desk:commands("s.md", "Source Get Del Redo Pen Arrow Box Text Erase Done")
  end, { files = { ["s.md"] = TEXT } })
end

local function test_a_folder_has_marks()
  Desk.run(function(desk)
    desk:line("home.md", "plumb practice/")
    desk:window("practice/")
    box(desk, "practice/", "plan")
    drawn(desk, "practice/", "plan")
  end)
end

local function test_an_empty_text_has_a_drawing()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:window("s.md")
    box(desk, "s.md", "")
    drawn(desk, "s.md", "")
    stored(desk, 1)
  end, { files = { ["s.md"] = "" } })
end

local function test_the_marks_on_output_close_with_its_window()
  Desk.run(function(desk)
    desk:line("home.md", "echo one two")
    desk:text("+echo", "one two")
    desk:over("+echo")
    box(desk, "+echo", "two")
    local id = desk:window("+echo").id
    assert(stored(desk, 1)[1]!.path == "/mnt/acme/" .. id .. "/body")
    desk:press("+echo", "Del")
    stored(desk, 0)
    assert(#marks_of(desk, "archive/index") == 1)
  end)
end

local function test_marks_follow_a_change_in_a_form()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    box(desk, "s.md", "Soup")
    local before = drawn(desk, "s.md", "Soup").marks![1]!.on.from
    desk:ctl("s.md", 'change {"block":1,"from":3,"was":"[ ]","now":"[x] Really","name":"Soup"}')
    desk:wait("the new place of the mark", function(): boolean?
      return if drawn(desk, "s.md", "Soup").marks![1]!.on.from ~= before then true else nil end
    end)
  end, { files = { ["s.md"] = "```form\n- [ ] Soup\n```\n" } })
end

--- Waits until the program of the windows has looked at the last change of a file, so that only the next change makes it look again.
local function rest() assert(Clock.sleep(Clock.ms(700))) end

local function test_no_window_has_a_name()
  Desk.run(function(desk)
    desk:line("page", "New")
    rest()
    desk:press("home.md", "Del")
    rest()
    desk:line("page", "echo it lives")
    desk:text("+echo", "it lives")
  end)
end
