--- Shows that many columns: `Columns 3`.

local Link = require("lib.link")

Link.does("page", "columns " .. table.concat(arg, " "))
