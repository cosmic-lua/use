--- Serves the conversations with agents, for /mnt/agent (lib/agents.tl).
---
---     services/agent.tl [ID]
---
--- With an ID, it gives the agent of that conversation its tools, until the agent has answered (lib/loops.tl).

local id <const> = arg[1]
if id ~= nil then
  local Loops = require("lib.loops")
  local Own = require("lib.own")
  local Proc = require("cosmic.proc")
  require("cosmic.poll").run(function() assert(Loops.hold(id, Own.HOME, true)) end)
  Proc.exit(0)
end

assert(require("lib.agents").run())
