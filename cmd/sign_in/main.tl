--- Runs the Worker `cosmic-sign-in` ([`cmd.sign_in.relay`]). It listens on PORT of the loopback, or on 8793.

local Env = require("cosmic.env")
local Log = require("cosmic.log")
local Net = require("cosmic.net")
local Relay = require("cmd.sign_in.relay")
local Web = require("cosmic.web")

return function(): integer
  local port = math.tointeger(tonumber(Env.get("PORT") or "8793")) or 0
  local ok, trouble = Web.serve(Relay.app{}, { server = { listeners = { Net.tcp("127.0.0.1", port) } } })
  if not ok then
    Log.new("sign_in"):complain(tostring(trouble))
    return 1
  end
  return 0
end
