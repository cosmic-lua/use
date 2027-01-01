--- `Claude [MODEL] [EFFORT]` or `Claude ID` starts the app Agent with the agent service `claude`, which is the Claude Code of the person's computer. `Agent anthropic` uses the API of Anthropic with a key.

local App = require("lib.app")

App.become("Agent", { "claude", arg[1] or "", arg[2] or "" })
