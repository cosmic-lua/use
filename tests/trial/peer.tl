local Fs = require("cosmic.fs")
local Poll = require("cosmic.poll")
local Tailnet = require("cosmic.tailnet")
local Json = require("cosmic.json")
local TailKey = require("cosmic.tailnet.key")
Poll.run(function()
  local key = assert(TailKey.parse_public("machine", Json.string_of(assert(Json.decode_object(assert(Fs.read("/tmp/w/ckey"))))["publicKey"])!))
  local node = assert(Tailnet.new({ hostname = "gopeer", state = "/tmp/w/peerstate", control_url = "http://127.0.0.1:8080", control_key = key,
    auth_key = (assert(Fs.read("/tmp/w/key")):gsub("%s", "")), derp_http = true }))
  assert(node:up())
  print("up", node:suffix())
  local listener = assert(node:listen(80))
  while true do
    local conn = assert(listener:accept())
    Poll.spawn(function()
      local asked = conn:read()
      if asked is string then
        local _, _ = conn:write("HTTP/1.1 200 OK\r\nContent-Length: 9\r\nConnection: close\r\n\r\nfrom peer")
      end
      local _, _ = conn:close()
    end)
  end
end)
