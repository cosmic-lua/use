--- Tests of [`lib/data.tl`]: a value that an app changes in a file of the person.

local Data = require("lib.data")
local Shortcuts = require("lib.shortcuts")

local TEXT <const> = '-- Mine.\nlocal a: T = {\n  -- The first.\n  agent = { model = "", tag = "x" }, -- here\n}\nreturn a\n'

local function test_a_value_is_replaced_and_the_comments_stay()
  local text = assert(Data.set("a.tl", TEXT, { "agent", "model" }, 'o"p\\us'))
  assert(text == TEXT:gsub('model = ""', function(): string return 'model = "o\\"p\\\\us"' end), text)
  local read = Data.read(text)
  assert(read.fault == nil, read.fault)
end

local function test_a_value_that_is_not_there_is_added()
  local text = assert(Data.set("a.tl", TEXT, { "agent", "effort" }, "high"))
  assert(text:find('agent = { effort = "high", model = "", tag = "x" }, -- here', 1, true) ~= nil, text)
  text = assert(Data.set("a.tl", TEXT, { "page", "columns" }, 3))
  assert(text:find("page = { columns = 3 },", 1, true) ~= nil, text)
  assert(Data.read(text).fault == nil, text)
  text = assert(Data.set("a.tl", "local a: T = {}\nreturn a\n", { "page", "columns" }, 3))
  assert(Data.read(text).fault == nil, text)
end

local function test_a_value_goes_only_into_a_table()
  for _, page in ipairs({ "3", "true", '"two"' }) do
    local text, why = Data.set("a.tl", "local a: T = { page = " .. page .. " }\nreturn a\n", { "page", "columns" }, 4)
    assert(text == nil and tostring(why):find("page.columns needs a table", 1, true) ~= nil, text or tostring(why))
  end
end

local function test_of_two_names_for_one_thing_the_last_one_counts()
  local does = Shortcuts.read('local a: T = { ["Alt+Up"] = "A", x = "C", ["Option+Up"] = "B" }\nreturn a\n').does
  assert(does["alt+arrowup"] == "B" and does["x"] == "C")
end

local function test_shortcuts_lie_over_those_that_came()
  local came = { ["cmd+k"] = "Bar", ["cmd+z"] = "Undo", ["cmd+f"] = "Look" }
  local does = Shortcuts.read('local a: T = { ["Cmd+F"] = "Find", ["Cmd+K"] = "", F2 = "Put" }\nreturn a\n', came).does
  assert(does["cmd+z"] == "Undo" and does["cmd+f"] == "Find" and does["f2"] == "Put" and does["cmd+k"] == nil)
  assert(came["cmd+k"] == "Bar")
end

local function test_a_file_with_an_error_is_not_changed()
  local text, why = Data.set("a.tl", "local a: T = { b = f() }\nreturn a\n", { "b" }, "x")
  assert(text == nil and tostring(why):find("a.tl:1:", 1, true) ~= nil, tostring(why))
end
