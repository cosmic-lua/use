--- Tests [`cmd.sign_in.relay`] with services that the test plays.
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local type Http = require("cosmic.http")
local Relay = require("cmd.sign_in.relay")
local Test = require("cosmic.test")
local Url = require("cosmic.url")
local Web = require("cosmic.web")

Test.policy{ grants = { { path = "static/home/services.json", letters = "r" } } }

local DEVICE <const>, TOKEN <const> = "/github.com/login/device/code", "/github.com/login/oauth/access_token"
local GRANT <const> = "urn:ietf:params:oauth:grant-type:device_code"
local OTHER <const>: Relay.Service = { name = "Other", code = "https://id.other.example/device", token = "https://id.other.example/token", client = "app-1", scope = "read write" }

--- Returns a client of the Worker, which serves the published services and OTHER, and the client of GitHub. A service answers each request with the next
--- of `replies`, and `sent` receives the address and the form of each.
local function relay(replies: {string}, sent: mut {string}): Web.TestClient, string
  local services = Relay.services(assert(Fs.read("static/home/services.json")))
  local all: mut {Relay.Service} = { OTHER }
  local client = ""
  for _, one in ipairs(services) do
    all[#all + 1] = one
    if one.name == "GitHub" then client = one.client end
  end
  return Web.test_client(Relay.app{ services = all, request = function(method: string, url: string, how: Http.RequestOptions): (Http.Reply) | (nil, Failure)
    local reply, body = replies[#sent + 1], how.body
    sent[#sent + 1] = method .. " " .. url .. " " .. (if body is string then body else "" end)
    if reply == nil then return nil, Failure.new("no reply for " .. url) end
    return { status = 200, headers = {}, body = reply }
  end }), client
end

local function post(client: Web.TestClient, path: string, fields: {Url.Pair}): Web.TestResponse
  return client:request("POST", path, { headers = { ["Content-Type"] = "application/x-www-form-urlencoded", Origin = "https://use.cosmic.as" }, body = Url.encode_query(fields) })
end

local function test_a_sign_in_goes_through()
  local sent: mut {string} = {}
  local client, id = relay({ '{"device_code":"dc1"}', '{"access_token":"ghu_1"}', '{"access_token":"ghu_2"}', '{"device_code":"dc2"}' }, sent)
  local mine: Url.Pair = { name = "client_id", value = id }
  local got = post(client, DEVICE, { mine })
  assert(got.status == 200 and got.body == '{"device_code":"dc1"}')
  assert(got.headers["access-control-allow-origin"] == "*" and got.headers["cache-control"] == "no-store")
  assert(post(client, TOKEN, { mine, { name = "grant_type", value = GRANT }, { name = "device_code", value = "dc1" } }).body == '{"access_token":"ghu_1"}')
  assert(post(client, TOKEN, { mine, { name = "grant_type", value = "refresh_token" }, { name = "refresh_token", value = "ghr_1" } }).body == '{"access_token":"ghu_2"}')
  assert(sent[1] == "POST https://github.com/login/device/code client_id=" .. id, sent[1])
  assert(sent[2] == "POST https://github.com/login/oauth/access_token grant_type=" .. Url.escape(GRANT) .. "&device_code=dc1&client_id=" .. id, sent[2])
  assert(sent[3]!:find("grant_type=refresh_token&refresh_token=ghr_1&", 1, true) ~= nil, sent[3])
  assert(post(client, "/id.other.example/device", { { name = "client_id", value = "app-1" } }).status == 200)
  assert(sent[4] == "POST https://id.other.example/device scope=read+write&client_id=app-1", sent[4])
end

local function test_nothing_else_goes_through()
  local sent: mut {string} = {}
  local client, id = relay({}, sent)
  local mine: Url.Pair = { name = "client_id", value = id }
  assert(post(client, DEVICE, { { name = "client_id", value = "Iv23liOfAnother" } }).status == 400)
  assert(post(client, "/id.other.example/device", { mine }).status == 400, "the client of another service")
  assert(post(client, DEVICE, {}).status == 400)
  assert(post(client, DEVICE, { mine, { name = "x", value = ("x"):rep(20000) } }).status == 413, "more than a sign-in asks")
  assert(post(client, TOKEN, { mine, { name = "grant_type", value = "authorization_code" }, { name = "code", value = "x" } }).status == 400)
  assert(post(client, "/github.com/login/oauth/authorize", { mine }).status == 404)
  assert(post(client, "/evil.example/token", { mine }).status == 404)
  assert(client:request("GET", DEVICE, {}).status == 405)
  assert(#sent == 0)
end

local function test_what_a_request_adds_stays_behind()
  local sent: mut {string} = {}
  local client, id = relay({ "{}" }, sent)
  post(client, DEVICE, { { name = "client_id", value = id }, { name = "scope", value = "repo" }, { name = "client_secret", value = "s" } })
  assert(sent[1] == "POST https://github.com/login/device/code client_id=" .. id, sent[1])
end
