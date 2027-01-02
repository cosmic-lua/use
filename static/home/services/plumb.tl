--- Opens things by name, for /mnt/plumb (lib/plumb_service.tl). It listens at the socket of the service `plumb`.

local PlumbService = require("lib.plumb_service")
local Service = require("cosmic.service")

assert(Service.run("plumb", PlumbService.files))
