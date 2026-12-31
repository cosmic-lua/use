--- The marks on texts as files (lib/marks.tl).

local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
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

local function test_a_comment_and_its_answers(tmp: string)
  local id = ""
  served(tmp, function(at: string, plan: string)
    id = made(at, { path = plan, on = { quote = "two cups" }, text = "which ones?" })
    local all = " " .. names(at) .. " "
    for _, name in ipairs({ "drawings", "event", "files", "index", "new", id }) do
      assert(all:find(" " .. name .. " ", 1, true) ~= nil, all)
    end
    assert(names(at .. "/" .. id) == "as ctl mark said")
    local mark = first(at .. "/index")
    local on = assert(Json.object_of(mark["on"]))
    assert(mark["id"] == id and mark["path"] == plan and mark["kind"] == "comment" and mark["state"] == "open")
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
    assert(assert(Fs.read(at .. "/files" .. plan)) == assert(Fs.read(at .. "/" .. id .. "/mark")))
    assert(names(at .. "/" .. id .. "/as") == "+Claude")
  end)
end

local function test_a_closed_comment_is_only_with_its_text(tmp: string)
  served(tmp, function(at: string, plan: string)
    local id = made(at, { path = plan, on = { offset = 20 }, text = "why?", by = "+Claude" })
    assert(Fs.append(at .. "/" .. id .. "/ctl", "state closed\n"))
    assert(Fs.read(at .. "/index") == "" and names(at):find(id, 1, true) == nil)
    assert(first(at .. "/files" .. plan)["state"] == "closed")
    assert(Fs.read(at .. "/" .. id .. "/ctl") == "state closed\n")
    -- An answer opens it again, and `event` says both.
    local fd = assert(sys.open(at .. "/event", sys.O_RDONLY))
    assert(Fs.append(at .. "/" .. id .. "/said", "one more thing\n"))
    assert(assert(sys.read(fd, 1000)):find('"op":"open"', 1, true) ~= nil and assert(sys.read(fd, 1000)):find('"op":"said"', 1, true) ~= nil)
    assert(sys.close(fd))
    assert(first(at .. "/index")["id"] == id)
    refused(at .. "/" .. id .. "/ctl", "closed\n", "state closed")
    assert(Fs.append(at .. "/" .. id .. "/ctl", "delete\n"))
    assert(Fs.stat(at .. "/" .. id) == nil and Fs.stat(at .. "/files" .. plan) == nil and Fs.read(at .. "/index") == "")
    -- Its id can come back, as after an `Undo`.
    assert(made(at, { id = id, path = plan, on = { offset = 20 }, text = "why?" }) == id)
    refused(at .. "/new", assert(Json.encode({ id = id, path = plan, on = { offset = 1 }, text = "x" })), "already")
  end)
end

local function test_the_folders_follow_the_paths(tmp: string)
  served(tmp, function(at: string, plan: string)
    local function on(path: string): string
      return made(at, { path = path, on = { offset = 0, quote = "a", before = "", after = "" }, text = "x" })
    end
    assert(names(at .. "/files") == "")
    on("/w/a/new")
    on("/w/a//./index")
    on("/w/b c/../b c/x.md")
    on("/w/b-c")
    assert(names(at .. "/files") == "w" and names(at .. "/files/w") == "a b c b-c", names(at .. "/files/w"))
    assert(names(at .. "/files/w/a") == "index new" and names(at .. "/drawings/w/b c") == "x.md")
    assert(Fs.stat(at .. "/files" .. plan) == nil)
  end)
end

local function test_a_mark_that_is_drawn(tmp: string)
  served(tmp, function(at: string, plan: string)
    local box = made(at, { path = plan, kind = "box", on = { quote = "two cups", box = { 10, 20, 60, 15 } }, points = { 5, 15, 75, 40 } })
    made(at, { path = plan, kind = "arrow", on = { quote = "Plan" }, to = { quote = "cups" } })
    assert(names(at .. "/" .. box) == "ctl mark")
    -- A mark that was read can be written again.
    local file = at .. "/" .. box .. "/mark"
    local mark = assert(Fs.read(file)):gsub("%[5,15,75,40%]", "[1,2,3,4]")
    assert(mark:find("[1,2,3,4]", 1, true) ~= nil, mark)
    assert(Fs.write(file, mark))
    local again = assert(Fs.read(file))
    assert(again:gsub('"at":"[^"]*"', "") == mark:gsub('"at":"[^"]*"', ""), again)
    local svg = assert(Fs.read(at .. "/drawings" .. plan))
    assert(svg:find('<rect[^>]*id="' .. box) ~= nil and svg:find('data-on="two cups"', 1, true) ~= nil and svg:find('data-to="cups"', 1, true) ~= nil, svg)
    -- The text is gone, and its marks are not.
    assert(Fs.remove(plan))
    assert(assert(Fs.read(at .. "/drawings" .. plan)):find("(deleted)", 1, true) ~= nil)
    refused(at .. "/" .. box .. "/mark", '{"kind":"pen","on":{"offset":1}}', "stay as they are")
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
    wrong({ path = plan, on = { offset = 1 } }, "what the comment says")
    wrong({ path = plan, on = { offset = 1 }, words = "x" }, "words")
    wrong({ path = plan, on = { offset = 1 }, kind = "pen", pen = "M0 0<x" }, "only M, L")
    wrong({ path = plan, on = { offset = 1 }, kind = "arrow" }, "arrow ends")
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
    assert(Fs.append(at .. "/" .. id .. "/ctl", "state closed\nstate closed\nstate open\ndelete\n"))
    assert(reader:join())
    assert(sys.close(fd))
    local ops: mut {string} = {}
    for i, one in ipairs(assert(Json.decode_lines(got))) do
      local event = assert(Json.object_of(one))
      assert(event["id"] == id and event["path"] == plan and event["id"] ~= before)
      ops[i] = assert(Json.string_of(event["op"])) .. (if event["text"] ~= nil then "=" .. assert(Json.string_of(event["text"])) else "" end)
    end
    assert(table.concat(ops, " ") == "new=why? said=because closed open del", table.concat(ops, " "))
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
    assert(Fs.append(at .. "/" .. id .. "/ctl", "delete\n"))
    go:notify_all()
    assert(writer:join())
    assert(why:find("was deleted", 1, true) ~= nil, why)
    slow:close()
  end)
end
