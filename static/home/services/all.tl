--- Serves the files of several services in one program, which takes much less memory than one program for each (lib/together.tl).
---
---     services/all.tl now|later NAME...
---
--- With `later`, a first page shows before this loads the services that the page does not need from the start. When one service ends, so does this program.

local type Failure = require("cosmic.failure")
local Clock = require("cosmic.clock")
local Poll = require("cosmic.poll")
local Served = require("lib.served")
local Together = require("lib.together")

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
  local tasks: mut {Poll.Task} = {}
  for i = 2, #arg do
    local name = arg[i]!
    local run = RUNS[name]
    if run == nil then error("there is no service " .. name, 0) end
    local soon = false
    for _, one in ipairs(Served.ALL) do
      if one.name == name then soon = one.soon == true end
    end
    local task = Poll.spawn(function()
      if arg[1] == "later" and not soon and Clock.sleep(Together.LATER) == nil then
        return
      end
      local ok, why = run()
      if ok == nil then error(name .. ": " .. tostring(why), 0) end
      -- A signal came. One that had not begun to listen does not see it.
      for _, other in ipairs(tasks) do
        other:cancel()
      end
    end)
    tasks[#tasks + 1] = task
  end
end)
