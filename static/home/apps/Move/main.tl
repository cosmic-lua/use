--- Moves the window to a column: `Move 3`.

local Link = require("lib.link")

Link.does(Link.from, "move " .. table.concat(arg, " "))
