--- Serves the conversations with agents, for /mnt/agent (lib/agents.tl).
---
---     services/agent.tl [ID FOLDER]
---
--- With an ID, it gives the agent of that conversation its tools, and serves nothing.

local Agents = require("lib.agents")

local id <const>, folder <const> = arg[1], arg[2]
if id ~= nil and folder ~= nil then Agents.hold(id, folder) end
assert(Agents.run())
