--- Serves the record of faults and ideas as files, for /mnt/bugs (lib/bugs.tl). It listens at the socket of the service `bugs`, which is /srv/bugs in the
--- page and in the apps.

local Bugs = require("lib.bugs")
local Dumps = require("lib.dumps")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Service = require("cosmic.service")

local bugs: Bugs.Open? = nil
assert(Service.run("bugs", function(): (Service.At) | (nil, Failure)
  local opened, why = Bugs.open(assert(Fs.state_dir("cosmic")) .. "/bugs.db", Dumps.keep)
  if opened == nil then return nil, why end
  bugs = opened
  return opened.at
end, function()
  if bugs ~= nil then local _, _ = bugs!.close() end
end))
