--- Sorts the windows of the column by name: `Sort`. In the window of a folder, `Sort size` sorts its files.

local Link = require("lib.link")

Link.does(Link.from, "sort " .. table.concat(arg, " "))
