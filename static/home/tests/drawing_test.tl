--- The marks on a window: how they follow their words, their file, and the commands for them (lib/drawing.tl, lib/sheet.tl).

local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Drawing = require("lib.drawing")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Test = require("cosmic.test")
local Updates = require("lib.updates")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

local TEXT <const> = "# Soup\n\nBuy two cups of beans, and more beans.\n\nCook the beans.\n"

--- Returns the only mark of a file with `mark`, for the text `body`.
local function one(mark: string, body: string): Drawing.Mark
  local marks = assert(Drawing.read('<svg xmlns="http://www.w3.org/2000/svg">' .. mark .. "</svg>", body))
  assert(#marks == 1)
  return marks[1]!
end

local function change(marks: {Drawing.Mark}, was: string, now: string): Drawing.Moved
  return Drawing.moved(marks, Updates.difference(was, now), now)
end

--- Returns the words of the mark `mark` after `body` changed to `now`, or "gone".
local function after(mark: Drawing.Mark, body: string, now: string): string
  local on = change({ mark }, body, now).marks[1]!.on
  assert(on.past == on.from or now:sub(on.from, on.past - 1) == on.text)
  return if on.past == on.from then "gone" else on.text end
end

local function test_a_mark_follows_its_words()
  local cups = one('<rect data-on="two cups"/>', TEXT)
  local function with(was: string, now: string): string
    local from, to = TEXT:find(was, 1, true)
    return after(cups, TEXT, TEXT:sub(1, from! - 1) .. now .. TEXT:sub(to! + 1))
  end
  assert(with("# Soup", "# Soup for ten — ok") == "two cups")
  assert(with("Buy ", "Buy at once ") == "two cups")
  assert(with(" of beans, and", " or so, and") == "two cups")
  assert(with("two cups", "two big cups") == "two big cups")
  assert(with("two cups", "two") == "two")
  assert(with("two cups ", "") == "gone")
  assert(with("Buy two", "Take") == "cups")
  -- One large change that has the words again, as from an agent that writes the whole text.
  assert(after(cups, TEXT, "New.\n\n" .. TEXT:gsub("beans", "peas"):gsub("Buy", "Take")) == "two cups")
end

local function test_words_that_come_back_get_their_mark()
  local cups = one('<rect data-on="two cups"/>', TEXT)
  local less = TEXT:gsub("two cups of ", "")
  local gone = change({ cups }, TEXT, less)
  assert(gone.touched and Drawing.title(gone.marks[1]!) == "Box around “two cups” (deleted)", Drawing.title(gone.marks[1]!))
  assert(change(gone.marks, less, "x" .. less).marks[1]!.on.text == "two cups")
  assert(change(gone.marks, less, TEXT).marks[1]!.on.from == cups.on.from)
end

local function test_words_deleted_letter_by_letter_come_back()
  local at = assert(TEXT:find("two cups", 1, true))
  local marks: {Drawing.Mark} = { one('<rect data-on="two cups"/>', TEXT) }
  local body = TEXT
  local function to(now: string)
    marks, body = change(marks, body, now).marks, now
  end
  for n = 7, 0, -1 do
    to(TEXT:sub(1, at - 1 + n) .. TEXT:sub(at + 8))
  end
  assert(marks[1]!.on.past == marks[1]!.on.from and marks[1]!.on.text == "two cups")
  local left = body
  for n = 1, 8 do
    to(TEXT:sub(1, at - 1 + n) .. TEXT:sub(at + 8))
  end
  assert(marks[1]!.on.from == at and marks[1]!.on.text == "two cups" and marks[1]!.on.whole == nil, marks[1]!.on.text)
  -- The same words at another place are other words.
  to(left)
  to(left .. "Wash two cups.\n")
  assert(marks[1]!.on.past == marks[1]!.on.from)
  local again = assert(Drawing.read(assert(Drawing.write(marks, body, "x")), body))
  assert(again[1]!.on.past == again[1]!.on.from and again[1]!.on.text == "two cups" and again[1]!.on.from == marks[1]!.on.from)
end

local function test_typing_beside_the_words_does_not_change_them()
  local function of(words: string, was: string, ...: string): string
    local marks: {Drawing.Mark} = { one('<rect data-on="' .. words .. '"/>', was) }
    local body = was
    for _, now in ipairs({ ... }) do
      marks, body = change(marks, body, now).marks, now
    end
    local on = marks[1]!.on
    return if on.past == on.from then "gone" else tostring(on.from) .. " " .. on.text end
  end
  assert(of("cups", "the cups", "the ccups", "the cocups", "the cold cups") == "10 cups")
  assert(of("cups", "the cold cups", "the cups") == "5 cups")
  assert(of("cups", "the cups.", "the cupss.") == "5 cups")
  -- Other words, typed over these.
  assert(of("two cups", "Buy two cups.", "Buy t.", "Buy th.", "Buy three.", "Buy three .") == "5 three")
  assert(of("two cups", "Buy two cups.", "Buy t.", "Buy th.", "Buy t.", "Buy two cups.") == "5 two cups")
  assert(of("---", "a --- b", "a  b", "a --- b") == "3 ---")
  -- The second of two equal words, in a passage that is cut and put back.
  local cups = Drawing.read('<svg><rect data-on="cups" data-on-at="1:16"/></svg>', "Two cups, four cups. End")
  local less = change(assert(cups), "Two cups, four cups. End", "End").marks
  assert(change(less, "End", "Two cups, four cups. End").marks[1]!.on.from == 16)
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
  local arrow = taken({ kind = "arrow", points = { 60, 65, 60, 78 } })
  assert(arrow.on.text == "two" and arrow.to!.text == "the")
  assert(taken({ kind = "text", points = { 170, 75 }, text = "how many?" }).on.text == "beans")
  local on = taken({ kind = "box", points = { 36, 38, 125, 62 } }).on
  assert(on.from == TEXT:find("two cups", 1, true) and table.concat(on.box!, " ") == "40 40 80 20")
end

local function test_a_stroke_beside_no_words_or_on_a_picture()
  local empty = assert(Drawing.taken({}, { kind = "box", points = { 1, 2, 30, 40 }, near = near("") }, ""))
  assert(empty.on.text == "")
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
  local named = Drawing.sent({ one('<rect data-on="![a](a.png)"/>', body) }, body)[1]!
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
  local gone = change({ drawn }, TEXT, less).marks[1]!
  local its = sent(gone, less)
  assert(its.pale == true and less:sub(its.on.from + 1, its.on.to) == "o" and points(gone, less) == "[[0,0,-4,-2],[0,0,85,23]]", points(gone, less))
  local short = "# Soup\n\nBuy é.\n"
  its = sent(change({ drawn }, TEXT, short).marks[1]!, short)
  assert(its.pale == true and its.on.from == 12 and its.on.to == 13)
  its = sent(change({ drawn }, TEXT, "# Soup\n\nBuy ").marks[1]!, "# Soup\n\nBuy ")
  assert(its.pale == true and its.on.from == 10 and its.on.to == 11)
  -- A program can write only the words. The numbers of a file without a rectangle count from the start of the text.
  assert(points(one('<rect data-on="two cups"/>', TEXT)) == "[[0,0,-4,-2],[1,1,4,2]]")
  assert(sent(one('<line data-on="Buy" data-to="Cook"/>', TEXT)).points == nil)
  its = sent(one('<rect data-on="two cups" x="7" y="8" width="10" height="10"/>', TEXT))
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
  -- The numbers of an arrow in a file can count from the start of the text. The other end keeps them.
  local loose = one('<line id="m1" data-on="two" data-to="Cook" x1="60" y1="90" x2="10" y2="100"/>', TEXT)
  local its = Drawing.sent({ taken({ kind = "arrow", id = "m1", moved = 2, points = { 60, 90, 100, 62 }, on = { 0, 0, 0, 0 } }, { loose }) }, TEXT)[1]!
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

local function test_the_host_gets_what_it_cannot_move_itself()
  local cups: {Drawing.Mark} = { one('<rect data-on="cups"/>', "the cups") }
  assert(not change(cups, "the cups", "at the cups").touched)
  assert(not change(cups, "the cups", "the cups.").touched)
  assert(change(cups, "the cups", "the cup").touched)
  -- The host takes this letter for a part of the word.
  assert(change(cups, "the cups", "the ccups").touched)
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

local function test_a_file_finds_the_words_nearest_to_the_old_place()
  -- `beans` is there three times.
  local at = one('<path d="M0 0L9 9" data-on="beans" data-on-at="5:10"/>', TEXT)
  assert(at.on.from == TEXT:find("beans.\n$"))
  local text = assert(Drawing.write({ at }, TEXT, "soup.md"))
  assert(text:find('data-on-at="5:10"', 1, true) ~= nil and text:find("<title>Drawing on “beans”</title>", 1, true) ~= nil, text)
  local longer = "é line\n\n" .. TEXT
  assert(assert(Drawing.read(text, longer))[1]!.on.from == longer:find("beans.\n$"))
end

local function test_a_file_keeps_each_kind_of_mark()
  local body = "a \"b\" <c>\nd 😀 e\n"
  local marks = assert(Drawing.read('<svg xmlns="http://www.w3.org/2000/svg"><defs/><rect id="m3" data-on="&quot;b&quot; &lt;c>&#10;d" data-on-box="1 2 3 4" x="1.5" y="2" width="30" height="20"/><line data-on="d" data-on-box="1 1 1 1" data-to="e" data-to-box="2 2 2 2" x1="1" y1="2" x2="3" y2="-4"/><text data-on="😀" x="5" y="6">is it &amp; so?</text><path d="M1 2L3 4M5 6" data-on=""/></svg>', body))
  local again = assert(Drawing.read(assert(Drawing.write(marks, body, "x")), body))
  assert(assert(Json.encode_any(Drawing.sent(marks, body))) == assert(Json.encode_any(Drawing.sent(again, body))))
  assert(marks[1]!.points![3] == 31.5 and marks[1]!.id == "m3" and marks[2]!.id:find("^%l%w%w%w%w%w%w%w$") ~= nil and marks[3]!.text == "is it & so?")
  -- The page counts in UTF-16 units.
  local sent = Drawing.sent(marks, body)
  assert(sent[2]!.to!.from == 15, tostring(sent[2]!.to!.from))
end

local function test_a_file_with_something_else_says_so()
  local function why(mark: string): string
    local marks, fault = Drawing.read("<svg>" .. mark .. "</svg>", TEXT)
    assert(marks == nil)
    return tostring(fault)
  end
  assert(why("<circle/>"):find("<circle> is not a mark. Write rect, line, text, path or g", 1, true) ~= nil)
  assert(why('<path id="p" d="M1 1C2 2"/>'):find("can contain only M, L and numbers", 1, true) ~= nil)
  assert(why('<rect x="1" y="a" width="2" height="3"/>'):find("numbers", 1, true) ~= nil)
  assert(why("<text/>"):find("it has no words", 1, true) ~= nil)
  assert(why("<g><text>why?</text></g>"):find("it needs an id", 1, true) ~= nil and why('<g id="c.1"><text>why?</text></g>'):find("it needs an id", 1, true) ~= nil)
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

local function test_the_tag_has_the_tools_while_the_person_draws()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:commands("s.md", "Edit Get Del")
    desk:press("s.md", "Draw")
    desk:commands("s.md", "Edit Get Del Pen Arrow Box Text Erase Done")
    assert(drawn(desk, "s.md", "").tool == "pen")
    desk:press("s.md", "Box")
    assert(drawn(desk, "s.md", "").tool == "box")
    box(desk, "s.md", "two cups")
    box(desk, "s.md", "Cook")
    drawn(desk, "s.md", "two cups Cook")
    assert(desk:file("s.md.marks.svg")!:find("Box around “two cups”", 1, true) ~= nil)
    -- `Undo` is about the marks now.
    desk:commands("s.md", "Edit Get Del Undo Pen Arrow Box Text Erase Done")
    desk:press("s.md", "Undo")
    drawn(desk, "s.md", "two cups")
    desk:press("s.md", "Redo")
    local both = drawn(desk, "s.md", "two cups Cook").marks!
    desk:press("s.md", "Erase")
    desk:text("+Errors", "Erase: click a mark first")
    desk:window("s.md").held = { mark = both[1]!.id }
    desk:press("s.md", "Erase")
    drawn(desk, "s.md", "Cook")
    desk:press("s.md", "Done")
    desk:commands("s.md", "Edit Get Del")
    assert(drawn(desk, "s.md", "Cook").tool == nil)
    -- The last mark takes the file with it.
    desk:ctl("s.md", "erase " .. both[2]!.id)
    assert(desk:file("s.md.marks.svg") == nil)
  end, { files = { ["s.md"] = TEXT } })
end

local function test_the_marks_follow_an_edit_and_stay_after_a_reload()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:press("s.md", "Edit")
    box(desk, "s.md", "two cups")
    desk:type("s.md", "Now:\n" .. TEXT)
    -- The host moves the marks itself. The file follows when the text rests.
    desk:wait("the new place in the file", function(): true?
      return if desk:file("s.md.marks.svg")!:find('data-on-at="4:5"', 1, true) ~= nil then true else nil end
    end)
    desk:type("s.md", "Now:\n" .. TEXT:gsub("two cups ", ""))
    drawn(desk, "s.md", "-")
    desk:press("s.md", "Undo")
    drawn(desk, "s.md", "two cups")
    local again = Desk.again(desk)
    drawn(again, "s.md", "two cups")
    again:close()
  end, { files = { ["s.md"] = TEXT } })
end

local function test_lines_soon_after_each_other_are_one_mark()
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
    -- One that is far away is another mark, and `Undo` takes back one line.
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
    desk:line("home.md", "echo '<svg><rect data-on=\"two cups\"/></svg>' > " .. desk:at("s.md") .. "/drawing; cat " .. desk:at("s.md") .. "/drawing")
    drawn(desk, "s.md", "two cups")
    desk:text("+echo", "Box around “two cups”")
    -- The file works too, and a fault in it does not remove the marks.
    desk:put("s.md.marks.svg", '<svg><line data-on="Cook" data-to="two cups"/></svg>')
    drawn(desk, "s.md", "Cook")
    desk:put("s.md.marks.svg", "<svg><circle/></svg>")
    desk:text("+Errors", "<circle> is not a mark")
    desk:ctl("s.md", "erase " .. drawn(desk, "s.md", "Cook").marks![1]!.id)
    assert(desk.refused ~= nil and desk:file("s.md.marks.svg") == "<svg><circle/></svg>")
    desk:ctl("s.md", "draw")
    desk:press("s.md", "Undo")
    assert(desk:file("s.md.marks.svg") == "<svg><circle/></svg>")
  end, { files = { ["s.md"] = TEXT } })
end

local function test_undo_leaves_the_other_marks_on_their_words()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:press("s.md", "Edit")
    box(desk, "s.md", "beans, and")
    box(desk, "s.md", "Cook")
    desk:type("s.md", (TEXT:gsub("beans, and", "peas, and")))
    drawn(desk, "s.md", "peas, and Cook")
    desk:ctl("s.md", "draw")
    desk:press("s.md", "Undo")
    drawn(desk, "s.md", "peas, and")
  end, { files = { ["s.md"] = TEXT } })
end

local function test_an_empty_text_keeps_the_marks_of_its_file()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    drawn(desk, "s.md", "-")
    box(desk, "s.md", "")
    assert(desk:file("s.md.marks.svg")!:find('data-on-was="Cook"', 1, true) ~= nil)
  end, { files = { ["s.md"] = "", ["s.md.marks.svg"] = '<svg><rect data-on="Cook"/></svg>' } })
end

local function test_a_window_without_a_name_has_no_marks()
  Desk.run(function(desk)
    desk:line("home.md", "New")
    local ids = desk:ids()
    for _, id in ipairs(ids) do
      if desk:window(id).tag:match("^%s*Get") ~= nil or desk:window(id).tag:match("^%s*View") ~= nil then
        desk:press(id, "Draw")
        assert((desk.refused or ""):find("Type one at its start", 1, true) ~= nil, desk.refused)
        return
      end
    end
    error(desk:picture())
  end)
end

local function test_the_marks_on_output_go_with_it()
  Desk.run(function(desk)
    desk:line("home.md", "echo one two")
    desk:text("+echo", "one two")
    desk:over("+echo")
    box(desk, "+echo", "two")
    assert(desk:file("+echo.marks.svg") ~= nil)
    desk:press("+echo", "Del")
    assert(desk:file("+echo.marks.svg") == nil)
  end)
end

--- Waits until the program of the windows has looked at the last change of a file, so that only the next change makes it look again.
local function rest() assert(Clock.sleep(Clock.ms(700))) end

local function test_marks_follow_a_change_in_a_form()
  Desk.run(function(desk)
    desk:line("home.md", "plumb s.md")
    desk:press("s.md", "Draw")
    box(desk, "s.md", "Soup")
    rest()
    local before = desk:file("s.md.marks.svg")!:match('data%-on%-at="[^"]*"')
    desk:ctl("s.md", 'change {"block":1,"from":3,"was":"[ ]","now":"[x] Really","name":"Soup"}')
    desk:wait("the file has the new place of the mark", function(): boolean?
      local text = desk:file("s.md.marks.svg")
      return if text ~= nil and text:match('data%-on%-at="[^"]*"') ~= before then true else nil end
    end)
  end, { files = { ["s.md"] = "```form\n- [ ] Soup\n```\n" } })
end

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
