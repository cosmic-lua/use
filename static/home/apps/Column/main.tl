--- Goes to a column: `Column 3`.

local Link = require("lib.link")

Link.does("page", "column " .. table.concat(arg, " "))
