--- Finds words in the text of the window: `Look WORDS`. Without words, looks for the selected text.

local Link = require("lib.link")

Link.does(Link.from, "does Look " .. table.concat(arg, " "))
