--- `plumb ADDRESS` does what a press on that address does, such as `plumb home.md:5` or `plumb https://example.com`. The rules in /mnt/plumb/rules decide
--- what that is.

local Fs = require("cosmic.fs")
local Plumb = require("lib.plumb")
local Proc = require("cosmic.proc")
-- This goes to the folder where the person ran the line.
local _ = require("lib.win")

local ok, why = Plumb.open(table.concat(arg, " "))
if ok == nil then
  local _, _ = Fs.stderr:write(tostring(why) .. "\n")
  Proc.exit(1)
end
