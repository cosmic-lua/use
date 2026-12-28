--- The command of `cosmic agent` that the program behind the page does: what else that verb has runs as any program.
--- @tree

local Flags = require("cosmic.flags")

local command: Flags.Command = {
  about = "ask a model, which may use this desktop",
  usage = "key ...",
  subcommands = {
    key = { about = "keep a provider's API key (anthropic, openai, gemini, openrouter), asked for and not shown, or sign in to github; with none, say which are set",
      usage = "[--clear] [--app id] [provider]", spec = { ["--clear"] = { about = "forget the kept key" },
        ["--app"] = { value = "id", about = "the client id of a GitHub App to sign in by in place of cosmic's" } } },
  },
}

return command
