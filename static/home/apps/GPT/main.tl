--- `GPT [MODEL] [EFFORT]` starts the app Agent for this company, without the question about the model.

local App = require("lib.app")

App.become("Agent", { "openai", arg[1] or "", arg[2] or "" })
