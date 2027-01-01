--- Serves the files of the home folder as they were on earlier days, at /n/dump for all programs (lib/dumps.tl), and makes a snapshot each day. It
--- listens at the socket of the service `dump`.

local Dump = require("cosmic.volume.srv")
local Dumps = require("lib.dumps")
local Own = require("lib.own")

assert(Dump.run("dump", Own.HOME, { without = Dumps.without() }))
