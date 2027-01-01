--- `plumb ADDRESS` does what a press on that address does, such as `plumb home.md:5` or `plumb https://example.com`. The app `plumber` decides what that
--- is.

local Win = require("lib.win")

Win.acts(Win.own, "plumb " .. table.concat(arg, " "))
