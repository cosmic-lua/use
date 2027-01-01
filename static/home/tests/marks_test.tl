--- The marks on texts as files (lib/marks.tl).

local Clock = require("cosmic.clock")
local Conversations = require("cosmic.service.conversations")
local Directory = require("cosmic.directory")
local Entries = require("cosmic.service.entries")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Marks = require("lib.marks")
local Poll = require("cosmic.poll")
local sys = require("cosmic.sys")
local Test = require("cosmic.test")

Test.policy{ loopback = { "127.0.0.1" } }

--- Runs `body` with a folder that has the text `plan.md`, and the folder `m` with the marks. The marks of an earlier call for `tmp` are there.
local function served(tmp: string, body: function(string, string))
  Poll.run(function()
    assert(Fs.write(tmp .. "/plan.md", "# Plan\n\nBring two cups.\n"))
    local marks = assert(Marks.open(tmp .. "/kept/marks.db"))
    local files <close> = assert(Directory.serve(tmp .. "/m", marks.at))
    body(tmp .. "/m", tmp .. "/plan.md")
    files:close()
    assert(marks.close())
  end)
end

--- Makes the mark `draft`, and returns its id.
local function made(at: string, draft: {string: Json.Value}): string
  local fd = assert(sys.open(at .. "/new", sys.O_RDWR))
  assert(sys.write(fd, assert(Json.encode(draft))))
  local id, why = sys.read(fd, 100)
  assert(sys.close(fd))
  return assert(id, why):match("^(%l%w+)\n$")!
end

local function names(path: string): string
  local list = assert(Fs.list(path))
  local all = table.move(list, 1, #list, 1, {})
  table.sort(all)
  return table.concat(all, " ")
end

--- Returns the mark in the first line of the file `path`.
local function first(path: string): {string: Json.Value}
  return assert(Json.decode_object(assert(Fs.read(path)):match("^[^\n]*")!))
end

local function refused(path: string, text: string, words: string)
  local ok, why = Fs.append(path, text)
  assert(ok == nil and tostring(why):find(words, 1, true) ~= nil, tostring(why))
end

local function test_a_program_for_other_conversations_works_with_marks(tmp: string)
  served(tmp, function(at: string, plan: string)
    Conversations.check(at, assert(Json.encode({ path = plan, on = { quote = "two cups" }, text = "which ones?" })))
  end)
end

local function test_marks_are_made_and_deleted_as_in_each_service(tmp: string)
  served(tmp, function(at: string, plan: string)
    Entries.check(at, { text = assert(Json.encode({ path = plan, on = { quote = "two cups" }, text = "which ones?" })), closes = "state closed" })
  end)
end

local function test_a_comment_and_its_answers(tmp: string)
  local id = ""
  served(tmp, function(at: string, plan: string)
    id = made(at, { path = plan, on = { quote = "two cups" }, text = "which ones?" })
    local all = " " .. names(at) .. " "
    for _, name in ipairs({ "README", "archive", "event", "index", "new", id }) do
      assert(all:find(" " .. name .. " ", 1, true) ~= nil, all)
    end
    assert(names(at .. "/" .. id) == "as ctl mark said")
    local mark = first(at .. "/index")
    local on = assert(Json.object_of(mark["on"]))
    assert(mark["id"] == id and mark["path"] == plan and mark["state"] == "open")
    assert(on["quote"] == "two cups" and on["offset"] == 14 and on["line"] == 3 and on["before"] == "Plan\n\nBring ", tostring(on["before"]))
    assert(Fs.append(at .. "/" .. id .. "/as/+Claude", "The blue ones.\n"))
    assert(Fs.write(at .. "/" .. id .. "/said", "Good.\nThanks.\n"))
    assert(Fs.append(at .. "/" .. id .. "/said", "\n"))
  end)
  -- The service was started again.
  served(tmp, function(at: string, plan: string)
    local lines = assert(Json.decode_lines(assert(Fs.read(at .. "/" .. id .. "/said"))))
    assert(#lines == 3)
    local second, third = assert(Json.object_of(lines[2])), assert(Json.object_of(lines[3]))
    assert(second["by"] == "+Claude" and second["text"] == "The blue ones.")
    assert(third["by"] == nil and third["text"] == "Good.\nThanks.")
    assert(assert(Fs.read(at .. "/index")) == assert(Fs.read(at .. "/" .. id .. "/mark")) and first(at .. "/index")["path"] == plan)
    assert(names(at .. "/" .. id .. "/as") == "+Claude")
  end)
end

local function test_a_mark_knows_its_old_text(tmp: string)
  Poll.run(function()
    local plan = tmp .. "/plan.md"
    assert(Fs.write(plan, "Bring two cups.\n"))
    local count = 0
    local marks = assert(Marks.open(tmp .. "/kept/marks.db", function(path: string): (string) | (nil, Failure)
      count = count + 1
      return "/n/dump/2026/1231" .. (if count > 1 then tostring(count - 1) else "" end) .. path
    end))
    local at = tmp .. "/m"
    local files <close> = assert(Directory.serve(at, marks.at))
    local id = made(at, { path = plan, on = { quote = "two cups" }, text = "which ones?" })
    local file = at .. "/" .. id .. "/mark"
    assert(first(file)["dump"] == "/n/dump/2026/1231" .. plan, tostring(first(file)["dump"]))
    -- An answer is about the same text, and so is a new drawing at the same point. At another point, the text of now counts.
    assert(Fs.append(at .. "/" .. id .. "/said", "the blue ones"))
    assert(first(file)["dump"] == "/n/dump/2026/1231" .. plan)
    local again: mut {string: Json.Value} = {}
    for name, value in pairs(first(file)) do
      again[name] = value
    end
    assert(Fs.append(file, assert(Json.encode(again))))
    assert(first(file)["dump"] == "/n/dump/2026/1231" .. plan and count == 1, tostring(first(file)["dump"]))
    assert(Fs.append(file, '{"on": {"quote": "Bring"}, "shapes": []}'))
    assert(first(file)["dump"] == "/n/dump/2026/12311" .. plan, tostring(first(file)["dump"]))
    files:close()
    assert(marks.close())
  end)
end

local function test_a_closed_mark_is_in_the_archive(tmp: string)
  served(tmp, function(at: string, plan: string)
    local id = made(at, { path = plan, on = { offset = 20 }, text = "why?", by = "+Claude" })
    assert(Fs.append(at .. "/" .. id .. "/ctl", "state closed\n"))
    assert(Fs.read(at .. "/index") == "" and names(at) == "README archive event index new", names(at))
    assert(first(at .. "/archive/index")["id"] == id and names(at .. "/archive"):find(id, 1, true) ~= nil)
    assert(Fs.read(at .. "/archive/" .. id .. "/ctl") == "state closed\n")
    assert(Fs.read(at .. "/" .. id .. "/ctl") == "state closed\n")
    -- An answer opens it again, and `event` says both.
    local fd = assert(sys.open(at .. "/event", sys.O_RDONLY))
    assert(Fs.append(at .. "/" .. id .. "/said", "one more thing\n"))
    assert(assert(sys.read(fd, 1000)):find('"op":"open"', 1, true) ~= nil and assert(sys.read(fd, 1000)):find('"op":"said"', 1, true) ~= nil)
    assert(sys.close(fd))
    assert(first(at .. "/index")["state"] == "open")
    assert(names(at .. "/archive") == "index" and Fs.read(at .. "/archive/index") == "" and Fs.stat(at .. "/archive/" .. id) == nil)
    refused(at .. "/" .. id .. "/ctl", "closed\n", "no such command. Use state")
    assert(Fs.remove_tree(at .. "/" .. id))
    assert(Fs.stat(at .. "/" .. id) == nil and Fs.read(at .. "/index") == "")
    -- Its id can come back, as after an `Undo`.
    assert(made(at, { id = id, path = plan, on = { offset = 20 }, text = "why?" }) == id)
    refused(at .. "/new", assert(Json.encode({ id = id, path = plan, on = { offset = 1 }, text = "x" })), "already")
  end)
end

local function test_a_drawing_of_several_shapes_is_one_mark(tmp: string)
  served(tmp, function(at: string, plan: string)
    local box: {string: Json.Value} = { kind = "box", on = { quote = "two cups", box = { 10, 20, 60, 15 } }, points = { 75, 15, 5, 40 } }
    local arrow: {string: Json.Value} = { kind = "arrow", on = { quote = "Plan" }, to = { quote = "cups" }, points = { 0, 0, 9, 9 } }
    local id = made(at, { path = plan, shapes = { box, arrow, { kind = "text", text = "no numbers" } } })
    local file = at .. "/" .. id .. "/mark"
    assert(names(at .. "/" .. id) == "as ctl mark said svg")
    -- The mark is at the point of its first shape.
    assert(assert(Json.object_of(first(file)["on"]))["quote"] == "two cups" and Fs.read(at .. "/" .. id .. "/said") == "")
    -- A mark that was read can be written again.
    local third = assert(Json.object_of(assert(Json.array_of(first(file)["shapes"]))[3]))
    assert(assert(Json.object_of(third["on"]))["quote"] == "two cups")
    local mark = assert(Fs.read(file)):gsub("%[5,15,75,40%]", "[1,2,3,4]")
    assert(mark:find("[1,2,3,4]", 1, true) ~= nil, mark)
    assert(Fs.write(file, mark))
    local again = assert(Fs.read(file))
    assert(again:gsub('"at":"[^"]*"', "") == mark:gsub('"at":"[^"]*"', ""), again)
    local svg = assert(Fs.read(at .. "/" .. id .. "/svg"))
    assert(svg:find('<rect[^>]*id="' .. id .. '"') ~= nil and svg:find('<line[^>]*id="' .. id .. '%-2"') ~= nil, svg)
    assert(svg:find('data-on="two cups"', 1, true) ~= nil and svg:find('data-to="cups"', 1, true) ~= nil, svg)
    assert(svg:find("no numbers", 1, true) == nil and svg:find('width="2"', 1, true) ~= nil, svg)
    refused(file, '{"on":{"offset":1}}', "draw something")
    -- An answer to a drawing makes a conversation, and then the drawing can go.
    assert(Fs.append(at .. "/" .. id .. "/as/+Claude", "Why these?\n"))
    refused(file, '{"on":{"offset":1},"path":"/other"}', "stay as they are")
    assert(Fs.write(file, '{"on":{"quote":"Plan"}}'))
    assert(names(at .. "/" .. id) == "as ctl mark said")
    -- A comment can get a drawing. A shape without a point is at that of its mark.
    assert(Fs.write(file, '{"on":{"quote":"cups"},"shapes":[{"kind":"pen","pen":"M0-1L9. 9"}]}'))
    assert(Fs.remove(plan))
    -- The text is gone, and its marks are not.
    local alone = assert(Fs.read(at .. "/" .. id .. "/svg"))
    assert(alone:find("“cups” (deleted)", 1, true) ~= nil and alone:find("M0-1L9. 9", 1, true) ~= nil, alone)
    assert(assert(Fs.read(file)):find("Why these?", 1, true) ~= nil)
  end)
end

local function test_a_wrong_mark_is_refused(tmp: string)
  served(tmp, function(at: string, plan: string)
    local nowhere: {string: Json.Value} = {}
    local function wrong(draft: {string: Json.Value}, words: string)
      refused(at .. "/new", assert(Json.encode(draft)), words)
    end
    wrong({ path = "plan.md", on = { offset = 1 }, text = "x" }, "whole path")
    wrong({ path = plan, on = { quote = "three" }, text = "x" }, "does not have the words")
    wrong({ path = plan .. "x", on = { quote = "three" }, text = "x" }, "plan.mdx")
    wrong({ path = plan, on = nowhere, text = "x" }, "say where")
    wrong({ path = plan, on = { offset = 1 } }, "write what you say")
    wrong({ path = plan, on = { offset = 1 }, words = "x" }, "words")
    wrong({ path = plan, on = { offset = 1 }, shapes = { { kind = "pen", pen = "M0 0<x" } } }, "only M, L")
    wrong({ path = plan, on = { offset = 1 }, shapes = { { kind = "arrow" } } }, "arrow ends")
    for _, pen in ipairs({ "M10", "M1 2L3", "M1 2L", "M1 2L3 4-", "L1 2" }) do
      wrong({ path = plan, on = { offset = 1 }, shapes = { { kind = "pen", pen = pen } } }, "only M, L")
    end
    wrong({ path = plan, shapes = { { kind = "box" } } }, "say where")
    wrong({ path = plan, on = { offset = 1 }, shapes = { { kind = "box", size = 3 } } }, "size")
    refused(at .. "/new", "hello", "")
    assert(Fs.read(at .. "/index") == "")
  end)
end

local function test_event_has_each_change(tmp: string)
  served(tmp, function(at: string, plan: string)
    local before = made(at, { path = plan, on = { offset = 9 }, text = "before" })
    local fd = assert(sys.open(at .. "/event", sys.O_RDONLY))
    local got = ""
    local reader = Poll.spawn(function()
      while got:find('"del"[^\n]*\n') == nil do got = got .. assert(sys.read(fd, 7)) end
    end)
    assert(Clock.sleep(Clock.ms(10)))
    assert(got == "", "a read waits for the next change")
    local id = made(at, { path = plan, on = { offset = 9 }, text = "why?", by = "+Claude" })
    assert(Fs.append(at .. "/" .. id .. "/said", "because\n"))
    assert(Fs.append(at .. "/" .. id .. "/ctl", "state closed\nstate closed\nstate open\n"))
    assert(Fs.write(at .. "/" .. id .. "/mark", '{"on":{"quote":"cups"}}'))
    assert(Fs.remove_tree(at .. "/" .. id))
    assert(reader:join())
    assert(sys.close(fd))
    local ops: mut {string} = {}
    for i, one in ipairs(assert(Json.decode_lines(got))) do
      local event = assert(Json.object_of(one))
      assert(event["id"] == id and event["path"] == plan and event["id"] ~= before)
      ops[i] = assert(Json.string_of(event["op"])) .. (if event["text"] ~= nil then "=" .. assert(Json.string_of(event["text"])) else "" end)
    end
    assert(table.concat(ops, " ") == "new=why? said=because closed open mark del", table.concat(ops, " "))
  end)
end

local function test_a_mark_that_is_deleted_while_its_text_is_read_is_not_drawn(tmp: string)
  served(tmp, function(at: string, _: string)
    local go = Poll.notifier()
    local asked = false
    local slow <close> = assert(Directory.serve(tmp .. "/slow", function(path: string): Directory.File?
      if path == "" then return { names = function(): {string} return { "body" } end } end
      return { read = function(): string
        asked = true
        assert(go:wait())
        return "some words"
      end }
    end))
    local text = tmp .. "/slow/body"
    local id = made(at, { path = text, on = { offset = 0, quote = "some", before = "", after = "" }, text = "x" })
    local why = ""
    local writer = Poll.spawn(function()
      local _, refusal = Fs.write(at .. "/" .. id .. "/mark", '{"on":{"quote":"words"}}')
      why = tostring(refusal)
    end)
    while not asked do assert(Clock.sleep(Clock.ms(1))) end
    assert(Fs.remove_tree(at .. "/" .. id))
    go:notify_all()
    assert(writer:join())
    assert(why:find("was deleted", 1, true) ~= nil, why)
    slow:close()
  end)
end
