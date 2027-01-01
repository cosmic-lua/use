--- Opens things by name, for /mnt/plumb (lib/plumb.tl). It listens at the socket of the service `plumb`.

local Plumb = require("lib.plumb")
local Service = require("cosmic.service")

assert(Service.run("plumb", Plumb.service))
