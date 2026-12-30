local Fs = require("cosmic.fs")
local Page = require("tests.page")
local Test = require("cosmic.test")
Test.policy{ timeout = 300, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }
local function test_trial()
  Page.run({ timeout_ns = 200000000000 }, function(it: Page)
    it:put("trial.tl", assert(Fs.read("/tmp/w/trial.tl")))
    print(it:sh("cosmic trial.tl"))
  end)
end
