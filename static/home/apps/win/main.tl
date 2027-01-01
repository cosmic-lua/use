--- `win` runs a shell in a window, in the folder of the window where the line runs, and `win LINE` runs a line of the shell there (lib/shell.tl). The
--- command reads what the person types below its output.

local Proc = require("cosmic.proc")
local Shell = require("lib.shell")

-- One word is a line, such as `win 'ls | wc'`, and several are the words of one command.
local words: mut {string} = {}
for i, word in ipairs(arg) do
  words[i] = "'" .. word:gsub("'", "'\\''") .. "'"
end
Proc.exit(Shell.run(if #arg > 1 then table.concat(words, " ") else arg[1] or "" end))
