--- Starts an agent of OpenRouter, which uses your key: `OpenRouter [MODEL] [EFFORT]`. Without a model, it has the one of this
--- company that you chose last, or its first one. `Agent --help` tells more.

local App = require("lib.app")

App.become("Agent", { "openrouter", arg[1] or "", arg[2] or "" })
