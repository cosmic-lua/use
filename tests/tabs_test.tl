--- The columns of a text with tabs line up in the page.

local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The stops of the tabs fit the widest cell, in the field and in the layer with the colors behind it.
local function test_columns_line_up()
  Page.run({}, function(it: Page)
    it:line("home.md", [[printf 'NAME\tLENGTH\nGo\tshort\nProgramming Language\tlong\n']])
    it:text("+printf", "long")
    it:is("the tab stops", "getComputedStyle(its.field('+printf')).tabSize", "24")
    it:is("those of the layer with the colors", "getComputedStyle(its.window('+printf').querySelector('.under')).tabSize", "24")
  end)
end
