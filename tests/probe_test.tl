local Clock = require("cosmic.clock")
local Page = require("tests.page")
local Test = require("cosmic.test")
Test.policy{ timeout = 600, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }
local function loads(name: string)
  for n = 1, 2 do
    local done, first, start = 0, 0.0, Clock.monotonic_ns()
    local function since(): number return (Clock.monotonic_ns() - start) / 1e9 end
    local ok, why = pcall(function()
      Page.run({ timeout_ns = 40000000000 }, function(it: Page)
        it:go("try/cosmic.csv.decode")
        first = since()
        for _ = 1, 4 do
          it:is("the example", "its.names().some(it => /try\\/.*csv.*decode/i.test(it))", true)
          it:go("your/desk")
          done = done + 1
          it:go("try/cosmic.csv.decode")
          done = done + 1
        end
      end, true)
    end)
    print(("LOADS %s.%d %d first %.1f all %.1f %s"):format(name, n, done, first, since(), if ok then "good" else "BAD " .. tostring(why):gsub("\n", " // "):sub(1, 700) end))
  end
end
local function test_loads_0() loads("0") end
local function test_loads_1() loads("1") end
local function test_loads_2() loads("2") end
local function test_loads_3() loads("3") end
local function test_loads_4() loads("4") end
