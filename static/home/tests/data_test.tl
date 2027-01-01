--- Tests of [`lib/data.tl`]: a value that an app changes in a file of the person.

local Data = require("lib.data")
local Directory = require("cosmic.directory")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Shortcuts = require("lib.shortcuts")
local Test = require("cosmic.test")

Test.policy{ grants = { { path = "settings.tl", letters = "r" } } }

assert(Directory.bind(assert(Fs.absolute(".")), "/use/original"))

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

local function test_a_value_that_is_not_there_goes_after_what_the_file_takes_in()
  local text = 'local came = require("original.settings")\nlocal a: T = {\n  ...came,\n  -- here\n}\nreturn a\n'
  local new = assert(Data.set("a.tl", text, { "agent", "effort" }, "high"))
  assert(new:find('  ...came, agent = { ...came.agent!, effort = "high" },\n  -- here', 1, true) ~= nil, new)
  local page = Json.object_of(assert(Json.object_of(Data.read(new).value))["agent"])!
  assert(page["effort"] == "high" and page["model"] == "" and page["tag"] ~= nil)
  new = assert(Data.set("a.tl", new, { "agent", "model" }, "opus"))
  assert(new:find('agent = { ...came.agent!, model = "opus", effort = "high" }', 1, true) ~= nil, new)
  new = assert(Data.set("a.tl", 'local came = require("original.settings") local a: T = { ...came, agent = came.agent! } return a', { "agent", "model" }, "opus"))
  assert(new:find('agent = { ...came.agent!, model = "opus" } }', 1, true) ~= nil and Data.read(new).fault == nil, new)
  new = assert(Data.set("a.tl", text, { "other", "one" }, 1))
  assert(new:find("...came, other = { one = 1 },", 1, true) ~= nil, new)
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
  does = Shortcuts.read('local a: T = { ["Alt+Up"] = "A", ["Option+Up"] = "" }\nreturn a\n').does
  assert(next(does) == nil)
end

local function test_a_file_that_lacks_an_original_key_says_so()
  local came = 'local a: T = { ["Cmd+K"] = "Bar", F1 = "Help" }\nreturn a\n'
  assert(Shortcuts.read('local a: T = { F2 = "Put" }\nreturn a\n', came).faults[1]!:find("`Cmd+K` is missing", 1, true) ~= nil)
  assert(#Shortcuts.read('local a: T = { ["Command+K"] = "", F1 = "Put" }\nreturn a\n', came).faults == 0)
end

local function test_a_file_with_an_error_is_not_changed()
  local text, why = Data.set("a.tl", "local a: T = { b = f() }\nreturn a\n", { "b" }, "x")
  assert(text == nil and tostring(why):find("a.tl:1:", 1, true) ~= nil, tostring(why))
end
