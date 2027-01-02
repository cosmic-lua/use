--- Serves the marks on texts as files, for /mnt/marks (lib/marks.tl). It listens at the socket of the service `marks`, or at the address in its first
--- argument: the path of a socket, or a host and a port such as `127.0.0.1:7301`.

local Marks = require("lib.marks")
local Net = require("cosmic.net")

local address: Net.Address? = nil
local words = arg[1]
if words ~= nil then
  local host, port = words:match("^([^/]+):(%d+)$")
  address = if host ~= nil and port ~= nil then Net.tcp(host, assert(math.tointeger(tonumber(port)))) else Net.unix(words) end
end
assert(Marks.run(address))
