--- Serves the laid site on this computer: `cosmic serve.tl PORT`.

local Net = require("cosmic.net")
local Server = require("cosmic.http.server")
local Site = require("site")

local port = assert(math.tointeger(tonumber(arg[1] or "8190")))
print("http://localhost:" .. tostring(port) .. "/")
assert(Server.serve({ listeners = { Net.tcp("127.0.0.1", port) }, handle = Site.answers() }))
