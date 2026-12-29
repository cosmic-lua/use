--- Opens `home.md`, which lists the parts of the guide: `Help`. The app `Info` tells about the system.

local Link = require("lib.link")

Link.does(if Link.from ~= "" then Link.from else "page" end, "plumb ~/home.md")
