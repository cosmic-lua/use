--- Moves the window to another place: `Move 3` to column 3, `Move b` before the window b of its column, and `Move 3b` or `Move 3 before b` for both.

local Link = require("lib.link")

Link.does(Link.from, "move " .. table.concat(arg, " "))
