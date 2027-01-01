--- Starts the Claude Code of your computer as an agent: `Claude [MODEL] [EFFORT]`. `Claude ID` shows the conversation with that id. `Agent anthropic`
--- uses the API of Anthropic with your key.

local App = require("lib.app")

App.become("Agent", { "claude", arg[1] or "", arg[2] or "" })
