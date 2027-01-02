--- Serves the files of several services in one program, which takes much less memory than one program for each (lib/served.tl).
---
---     services/all.tl now|later NAME...
---
--- With `later`, a first page shows before this loads the services that the page does not need from the start. If a service ends, this starts it again, and
--- writes a line of JSON that says why ([`Served.Ended`]).

local type Failure = require("cosmic.failure")
local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Served = require("lib.served")

--- Each loads its modules when it starts.
local RUNS <const>: {string: function(): (true) | (nil, Failure)} = {
  agent = function(): (true) | (nil, Failure) return require("lib.agents").run() end,
  bugs = function(): (true) | (nil, Failure) return require("lib.bugs").run() end,
  github = function(): (true) | (nil, Failure) return require("lib.github_files").run("github") end,
  marks = function(): (true) | (nil, Failure) return require("lib.marks").run() end,
  plumb = function(): (true) | (nil, Failure)
    return require("cosmic.service").run("plumb", require("lib.plumb").service)
  end,
}

Poll.run(function()
  for _, one in ipairs(Served.ALL) do
    local run = RUNS[one.name]
    local asked = false
    for i = 2, #arg do
      asked = asked or arg[i] == one.name
    end
    if run == nil or not asked then continue end
    Poll.spawn(function()
      if arg[1] == "later" and one.soon ~= true and Clock.sleep(Served.LATER) == nil then return end
      Served.again(function(): string?
        local ok, why = run()
        -- A signal ends all of them.
        return if ok == nil then tostring(why) else nil end
      end, function(why: string, rest: integer)
        local _, _ = Fs.stdout:write(assert(Json.encode({ at = one.at, why = why, rest = rest })) .. "\n")
      end)
    end)
  end
end)
