-- The number of columns in view and of windows in view in each of them, and how a new column and a new agent begin. A value that you leave out is the one that came with cosmic.
--
-- This file can hold only one table of values. cosmic reads it and never runs it.

local Settings = require("lib.settings")

local settings: Settings.File = {
  -- Enter sends a message to an agent, and Shift+Enter begins a new line. With `enter = "line"`, Enter begins a new line, and Cmd+Enter sends.
  page = { columns = 2, windows = 3, enter = "send" },
  -- `tag` has the words after the name.
  column = { tag = "New Sort Delcol" },
  -- `Model` and `Effort` in the tag of an agent write `model`, such as "opus" for the API of Anthropic or "claude/opus" for Claude Code, and `effort`, such as "high".
  agent = { tag = "Comments Model Effort Key", model = "", effort = "" },
}

return settings
