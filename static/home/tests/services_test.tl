--- The sign-in to a service (lib/services.tl), with a key service that only signs in.

local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Directory = require("cosmic.directory")
local Fs = require("cosmic.fs")
local Failure = require("cosmic.failure")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Service = require("cosmic.service")
local Services = require("lib.services")
local Test = require("cosmic.test")

Test.policy{ timeout = 20 }

--- After `Restart` the window of GitHub starts again, and the person can run `GitHub` once more.
local function test_two_windows_wait_for_one_sign_in()
  Poll.run(function()
    local logs: mut {Service.Log} = {}
    local _served <close> = assert(Directory.serve(Own.FACTOTUM, Service.folder({
      signin = Service.exchange(function(_: string): Service.Log
        local before, log = logs[#logs], Service.log()
        logs[#logs + 1] = log
        if before ~= nil then
          before:finish(Failure.new("a newer sign-in took the place of this one"))
        end
        log:append(('{"host":"github.com","code":"CODE-%d","url":"https://github.com/login/device"}\n'):format(#logs))
        return log
      end, function(): Service.Log? return logs[#logs] end),
    })))
    local shown: mut {string} = {}
    local done: mut {boolean} = {}
    local first = Poll.spawn(function()
      done[1] = Services.sign_in({ name = "GitHub", host = "github.com", variable = "GITHUB_TOKEN" }, function(code: string, _: string)
        shown[#shown + 1] = code
      end) == true
    end)
    local _ <close> = Defer.new(function() first:cancel() end)
    while #shown < 1 do assert(Clock.sleep(Clock.ms(5))) end
    assert(Fs.write(Own.FACTOTUM .. "/signin", "github.com"))
    while #shown < 2 do assert(Clock.sleep(Clock.ms(5))) end
    assert(table.concat(shown, " ") == "CODE-1 CODE-2", table.concat(shown, " "))
    logs[2]!:append('{"host":"github.com","signed_in":true}\n')
    logs[2]!:finish()
    assert(first:join())
    assert(done[1] == true, "the first window has the sign-in of the second one")
    assert(#logs == 2, "the window that waits does not ask again: " .. tostring(#logs))
  end)
end
