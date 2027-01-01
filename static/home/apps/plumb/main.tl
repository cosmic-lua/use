--- Opens an address, as a press on it does: `plumb home.md:5` or `plumb https://example.com`. The app `plumber` decides what that is.

local Win = require("lib.win")

Win.acts(Win.own, "plumb " .. table.concat(arg, " "))
