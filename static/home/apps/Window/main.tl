--- Goes to a window of this column by its letter: `Window b`.

local Link = require("lib.link")

Link.does(Link.from, "window " .. (arg[1] or ""))
