--- Serves the laid site on this computer: `cosmic serve.tl PORT`.

local Server = require("cosmic.http.server")
local Site = require("site")

local port = assert(math.tointeger(tonumber(arg[1] or "8190")))
print("http://localhost:" .. tostring(port) .. "/")
assert(Server.serve({ listen = { "127.0.0.1:" .. tostring(port) }, handle = Site.answers() }))
