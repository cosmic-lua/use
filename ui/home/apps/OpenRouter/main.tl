--- `OpenRouter [MODEL] [EFFORT]`: an agent of one company. It is the app Agent, which then does not ask for the model.

local App = require("lib.app")

App.become("Agent", { "openrouter", arg[1] or "", arg[2] or "" })
