--- Serves the marks on texts as files, for /mnt/marks (lib/marks.tl). It listens at the socket of the service `marks`, or at the address in its first
--- argument: the path of a socket, or a host and a port such as `127.0.0.1:7301`.

local Fs = require("cosmic.fs")
local Marks = require("lib.marks")
local Net = require("cosmic.net")
local Dumps = require("lib.dumps")
local Failure = require("cosmic.failure")
local Service = require("cosmic.service")

local address: Net.Address? = nil
local words = arg[1]
if words ~= nil then
  local host, port = words:match("^([^/]+):(%d+)$")
  address = if host ~= nil and port ~= nil then Net.tcp(host, assert(math.tointeger(tonumber(port)))) else Net.unix(words) end
end
local marks: Marks.Open? = nil
assert(Service.run("marks", function(): (Service.At) | (nil, Failure)
  local opened, why = Marks.open(assert(Fs.state_dir("cosmic")) .. "/marks.db", Dumps.keep)
  if opened == nil then return nil, why end
  marks = opened
  return opened.at
end, function()
  if marks ~= nil then local _, _ = marks!.close() end
end, address))
