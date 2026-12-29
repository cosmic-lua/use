--- Shows the text of the window for editing: `Edit`. With a command such as `,s/old/new/`, changes the text.

local Link = require("lib.link")

Link.does(Link.from, "edit " .. table.concat(arg, " "))
