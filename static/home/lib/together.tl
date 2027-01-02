--- Starts the services of [`lib.served`] with as few programs as it can: each program takes about 13 MB of a page. The small ones that came with cosmic
--- run in one program, services/all.tl. One that a person has changed in ~/services, or has added, is a program of its own. So is the service of the agents: it
--- needs many modules, and after a change of one of these the others would wait until all are compiled.
---
--- If the program of several ends, each of them is a program of its own from then on. So a fault of one, such as an error in a module that the person
--- changed, keeps none of the others away.

local Clock = require("cosmic.clock")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Served = require("lib.served")

local record Together
  --- How long a service waits that the page does not need from the start.
  LATER: integer
  --- The names of those that can share a program.
  SHARED: {string: boolean}
end

Together.LATER = Clock.seconds(2)
Together.SHARED = { bugs = true, marks = true, github = true, plumb = true }

--- Starts all services that run here, and keeps them running. Returns the tasks that do that. If `later` is set, those that the page does not need from the
--- start wait for [`Together.LATER`]. `ended` gets the end of each program: the folder of its files, or several, the reason, and the time until the next start.
function Together.start(later: boolean, ended: function(at: string, why: string, rest: integer)): {Poll.Task}
  local tasks: mut {Poll.Task} = {}
  local words: mut {string} = { if later then "later" else "now" end }
  local folders: mut {string} = {}
  -- It is told when the program of several has ended.
  local apart = Poll.notifier()
  for _, one in ipairs(Served.here()) do
    local file = "services/" .. one.name .. ".tl"
    local shared = Together.SHARED[one.name] == true and Own.path(file) == Own.CAME .. "/" .. file
    if shared then
      words[#words + 1] = one.name
      folders[#folders + 1] = one.at
    end
    tasks[#tasks + 1] = Poll.spawn(function()
      if shared then
        if apart:wait() == nil then return end
      elseif later and one.soon ~= true and Clock.sleep(Together.LATER) == nil then
        return
      end
      Served.keep(one, function(why: string, rest: integer) ended(one.at, why, rest) end)
    end)
  end
  if #folders > 0 then
    tasks[#tasks + 1] = Poll.spawn(function()
      local why = Served.run("all", words)
      if why == nil then return end
      ended(table.concat(folders, ", "), why, 0)
      apart:notify_all()
    end)
  end
  return tasks
end

return Together
