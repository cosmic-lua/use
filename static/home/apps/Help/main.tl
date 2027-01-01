--- Opens `home.md`, which lists the parts of the guide: `Help`. The app `Info` tells about the system.

local Win = require("lib.win")

Win.acts(Win.from(), "plumb ~/home.md")
