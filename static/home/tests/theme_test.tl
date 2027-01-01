--- The file `theme.tl`, which is read and never run, and what the host gets from it.

local Data = require("lib.data")
local Directory = require("cosmic.directory")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Test = require("cosmic.test")
local Theme = require("lib.theme")

Test.policy{ grants = { { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" } } }

local CAME <const> = assert(Fs.read("theme.tl"))
assert(Directory.bind(assert(Fs.absolute(".")), "/use/original"))

--- Checks that `text` holds the value that `wanted` is in JSON.
local function holds(text: string, wanted: string)
  local read = Data.read(text)
  assert(read.fault == nil, read.fault)
  local is = Json.encode(read.value!)
  assert(is == wanted, text .. " holds " .. tostring(is) .. " and not " .. wanted)
end

--- Checks that `text` is refused with an error that begins with `wanted`.
local function refused(text: string, wanted: string)
  local read = Data.read(text)
  assert(read.value == nil and read.fault ~= nil and read.fault:sub(1, #wanted) == wanted, text .. ": " .. tostring(read.fault))
end

--- Checks the errors of a theme.
local function faults(text: string, wanted: {string}?, each?: string)
  local read = Theme.read(CAME, text)
  if wanted == nil then
    assert(#read.faults > 0)
    for _, one in ipairs(read.faults) do
      assert(one:sub(1, #each!) == each, one)
    end
    return
  end
  local is, was = table.concat(read.faults, "\n"), table.concat(wanted, "\n")
  assert(is == was, is .. "\nand not\n" .. was)
  assert(read.theme == nil)
end

--- Returns the file that holds `values`.
local function file(values: string): string
  return "local a: T = " .. values .. "\nreturn a\n"
end

--- Returns the file that holds `values`, where `came` is the original theme.
local function mine(values: string): string
  return 'local came = require("original.theme") ' .. file(values)
end

local function test_what_a_file_takes_in()
  holds(mine('{ ...came.sizes!, pad = 1, size = came.sizes!.pad }'), '{"column_width":20,"mono_size":14,"pad":1,"round":3,"size":16,"spacing":1.4,"width":40}')
  holds(mine('{ a = { ... came.sizes ; }, b = came.mono }'), '{"a":{"column_width":20,"mono_size":14,"pad":16,"round":3,"size":16,"spacing":1.4,"width":40},"b":["Plex Mono","ui-monospace","Menlo","monospace"]}')
  refused(mine('{ tags = "x", ...came }'), "1: write `...` once, and first in its table")
  refused(mine('{ ...came, ...came }'), "1: write `...` once, and first in its table")
  refused(mine('{ ...came, 3 }'), "1: this table has values with a name and values without one")
  refused(mine('{ ...other }'), "1: after `...`, write what")
  refused(mine('{ mono = { ...came.mono! } }'), "1: `...` takes in only a table whose values have names")
  refused(mine('{ ...came.colour }'), "1: `original.theme` has no value `colour` there")
  refused(mine('{ ...came tags = "x" }'), "1: write a comma after `...came`")
  refused(mine('{ a = came() }'), "1: write a comma after the value of `a`")
  refused('local came = require("theme")\n' .. file("{ ...came }"), "2: `theme` is no original.")
  refused('local came = require("original.none")\n' .. file("{ ...came }"), "2: ")
end

local function test_a_theme_that_lacks_a_value_says_how_to_keep_the_original()
  faults(file('{ scheme = "dark" }'), { "theme.tl:1: `colors` is missing. To keep the other original values, begin this table with `...came,` and the file with `local came = require(\"original.theme\")`" })
  faults(mine('{ ...came,\n colors = { paper = "#fff" } }'), { "theme.tl:2: colors: `c_added` is missing. To keep the other original values, begin this table with `...came.colors!,` and the file with `local came = require(\"original.theme\")`" })
end

local function test_an_error_in_what_was_taken_in_has_the_line_of_that()
  faults(mine('{ ...came,\n  sizes = {\n    ...came.colors!, } }'):gsub("local a", "\nlocal a"), nil, "theme.tl:4: sizes.")
end

local function test_a_file_holds_values()
  holds(file("{}"), "{}")
  holds('-- A.\nlocal Host = require("lib.host")\n--[==[ B ]]\n]==] local _x1: Host.Theme = { a = 1, [\'b c\'] = -2.5; c = { "x", \'y\\\'\\n\', }, d = true, e = {{}}, -- C\r\n f = 1e+1 }\nreturn _x1 -- D',
    '{"a":1,"b c":-2.5,"c":["x","y\'\\n"],"d":true,"e":[{}],"f":10.0}')
  holds('local Host <const> = require("lib.host")\nlocal a <const>: Host.Theme = {}\nreturn a', "{}")
end

local function test_code_is_refused()
  refused(file("{ a = f() }"), "1: `f` is no value.")
  refused(file("{\n  a = os.exit(1),\n}"), "2: `os.exit` is no value.")
  refused(file("{ a = function() end }"), "1: `function` is no value.")
  refused(file("{ a = 1 + 1 }"), "1: write a comma after the value of `a`")
  refused(file("{ a = 'x' .. 'y' }"), "1: write a comma after the value of `a`")
  refused(file("{ a = \"x\":rep(9) }"), "1: write a comma after the value of `a`")
  refused(file("{ [f()] = 1 }"), "1: write the name of a value in quotes")
  refused(file("f()"), "1: write a table")
  refused(file("{}()"), "1: end with `return a`")
  refused(file("{}") .. "()", "3: nothing can come after `return a`")
  refused("while true do end", "1: write `local NAME: TYPE = {`")
  refused('local x = require("a")()\n' .. file("{}"), "1: write `local NAME: TYPE = {`")
  refused("local b = f()\n" .. file("{}"), "1: write `local NAME: TYPE = {`")
end

local function test_a_broken_file_is_refused_with_its_line()
  refused("", "1: write `local NAME: TYPE = {`")
  refused("local a: T =", "1: write a table")
  refused("local a: T = {}\nreturn b", "2: end with `return a`")
  refused("local a: T = {\n  a = 1,\n", "3: a value is missing")
  refused(file("{\n  a = \"x\n}"), "2: this string has no end")
  refused(file("{\n  a = 1,\n  a = 2,\n}"), "3: `a` is there twice")
  refused(file("{ a = 1, 2 }"), "1: this table has values with a name and values without one")
  refused(file("{ --[[ a }"), "1: this comment has no end")
  refused(file("{ a = '\\065' }"), "1: a string can have only the escapes")
  refused(file("{ a = \u{201C}x\u{201D} }"), "1: `\u{201C}` is no value.")
  refused(file("{ a = [[x]] }"), "1: write this string in quotes")
  refused(file("{\r a = f }"), "2: `f` is no value.")
  refused("-- a\n" .. file("{ a = \"\xFF\" }"), "2: this is not UTF-8")
end

local function test_the_themes_that_came_are_valid()
  for _, name in ipairs({ "theme", "themes/acme", "themes/day-night" }) do
    local read = Theme.read(CAME, assert(Fs.read(name .. ".tl")))
    assert(#read.faults == 0, name .. ": " .. table.concat(read.faults, "\n"))
    assert((read.theme!.night ~= nil) == (name == "themes/day-night"), name)
  end
end

local function test_a_theme_takes_in_the_original()
  local theme = Theme.read(CAME, mine('{ ...came, scheme = "both", colors = { ...came.colors!, paper = "#ABC" }, night = { paper = "#11223344" }, sizes = { ...came.sizes!, size = 20 }, rendered = { ...came.rendered!, h1 = 2 } }')).theme!
  local colors, night, sizes = theme.colors!, theme.night!, theme.sizes!
  assert(colors.paper == "#aabbcc" and colors.ink == "#fafafa" and colors.line == "#333333")
  assert(night.paper == "#11223344" and night.ink == "#fafafa")
  assert(theme.rendered!.h1 == 2 and theme.rendered!.h2 == 1.19)
  assert(sizes.size == 20 and sizes.mono_size == 14 and theme.mono![1] == "Plex Mono" and theme.tags == "top")
end

local function test_the_night_is_there_exactly_if_the_scheme_is_both()
  assert(Theme.read(CAME, mine('{ ...came, scheme = "both" }')).theme!.night!.paper == "#0a0a0a")
  assert(Theme.read(CAME, mine('{ ...came, night = { paper = "#fff" } }')).theme!.night == nil)
end

local function test_a_wrong_value_is_named_with_its_line()
  faults(file('{\n  colors = {\n    paper = "red",\n    ink = 3,\n  },\n  sizes = { size = -1,\n    pad = "x" },\n}'), {
    "theme.tl:3: colors.paper: write a color such as #0059b3",
    "theme.tl:4: colors.ink: want string, got integer",
    "theme.tl:6: sizes.size: write a number of 0 or more",
    "theme.tl:7: sizes.pad: want number, got string",
  })
  faults(file('{\n  colour = 1 }'), { "theme.tl:2: colour: unknown key" })
  faults(file('{ scheme = "night" }'), { "theme.tl:1: scheme: want one of \"both\", \"dark\", \"light\", got \"night\"" })
  faults(file('{ colors = { foo = "red" } }'), { "theme.tl:1: colors.foo: unknown key" })
  faults(file("{ rendered = { h1 = -1, h9 = 2 } }"), { "theme.tl:1: rendered.h1: write a number of 0 or more", "theme.tl:1: rendered.h9: unknown key" })
  faults(file("{ sans = {} }"), { "theme.tl:1: sans: write the name of a font" })
  faults(file('{ scheme = "both",\n  colors = { paper = "red" },\n  night = { ink = "#fff" } }'), { "theme.tl:2: colors.paper: write a color such as #0059b3" })
  faults(file('{ "dark" }'), { "theme.tl:1: want record, got array" })
  faults(file("{ colors = 3 }"), { "theme.tl:1: colors: want record, got integer" })
end
