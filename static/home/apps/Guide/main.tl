--- Shows a part of the guide in the windows of the page, step by step: `Guide` or `Guide 1` shows part 1, and `Guide 2` part 2. Each part is a list of steps
--- in lib/, such as lib/tour_windows.tl, and lib/tour.tl runs them. Change a step, click `Put`, and run `Guide` again.

local Commands = require("lib.tour_commands")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")
local Tour = require("lib.tour")
local Windows = require("lib.tour_windows")

local PARTS <const>: {Tour.Part} = { Windows, Commands }

local first = math.tointeger(tonumber(arg[1] or "1"))
if first == nil or PARTS[first] == nil then
  local _, _ = Fs.stderr:write("Guide: write the number of a part, from 1 to " .. tostring(#PARTS) .. ", such as Guide 2\n")
  Proc.exit(2)
end
Tour.run(PARTS, first)
