--- Opens a shell in a window, in the folder of the window where the line runs: `win`. `win LINE` runs one line of the shell there, and the command
--- reads what you type below its output (lib/shell.tl).

local Proc = require("cosmic.proc")
local Shell = require("lib.shell")

-- One word is a line, such as `win 'ls | wc'`, and several are the words of one command.
local words: mut {string} = {}
for i, word in ipairs(arg) do
  words[i] = "'" .. word:gsub("'", "'\\''") .. "'"
end
Proc.exit(Shell.run(if #arg > 1 then table.concat(words, " ") else arg[1] or "" end))
