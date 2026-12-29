--- Exchanges the column with another one, `Swap 1`, or the window with another window: `Swap b` in its column, `Swap 3b` in column 3.

local Link = require("lib.link")

Link.does(Link.from, "swap " .. table.concat(arg, " "))
