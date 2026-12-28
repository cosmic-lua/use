--- Tests [`cmd.sign_in.relay`] with a GitHub that the test plays.
local Failure = require("cosmic.failure")
local GithubDevice = require("cosmic.github_device")
local GithubSignIn = require("cosmic.agent.github_sign_in")
local type Http = require("cosmic.http")
local Json = require("cosmic.json")
local Relay = require("cmd.sign_in.relay")
local Web = require("cosmic.web")

local DEVICE <const>, TOKEN <const> = "/login/device/code", "/login/oauth/access_token"
local JSON <const>: {string: string} = { ["Content-Type"] = "application/json", ["Origin"] = "https://use.cosmic.as" }

--- A request that GitHub received.
local record Sent
  url: string
  body: {string: Json.Value}
end

--- Returns a client of the Worker. GitHub answers each request with the next of `replies`, and `sent` receives the requests.
local function relay(replies: {string}, sent: mut {Sent}): Web.TestClient
  return Web.test_client(Relay.app{ request = function(_: string, url: string, how: Http.RequestOptions): (Http.Reply) | (nil, Failure)
    local reply, body = replies[#sent + 1], how.body
    local read = assert(Json.decode_object(if body is string then body else "" end))
    sent[#sent + 1] = { url = url, body = read }
    if reply == nil then return nil, Failure.new("no reply for " .. url) end
    return { status = 200, headers = {}, body = reply }
  end })
end

local function test_a_sign_in_goes_through()
  local sent: mut {Sent} = {}
  local client = relay({ '{"device_code":"dc1","user_code":"WDJB-MJHT","verification_uri":"https://github.com/login/device"}',
    '{"error":"authorization_pending"}', '{"access_token":"ghu_1","refresh_token":"ghr_1","expires_in":28800}',
    '{"access_token":"ghu_2","refresh_token":"ghr_2","expires_in":28800}' }, sent)
  local opts: GithubDevice.Options = { timeout_ns = 1, web = "https://relay.example", request = function(method: string, url: string, how: Http.RequestOptions): (Http.Reply) | (nil, Failure)
    local body = how.body
    local got = client:request(method, (url:gsub("^https://relay%.example", "")), { body = if body is string then body else "" end, headers = JSON })
    assert(got.headers["access-control-allow-origin"] == "*" and got.headers["cache-control"] == "no-store")
    return { status = got.status, headers = {}, body = got.body }
  end }
  local code = assert(GithubDevice.start(GithubSignIn.CLIENT, opts))
  assert(code.user_code == "WDJB-MJHT")
  assert(assert(GithubDevice.poll(GithubSignIn.CLIENT, code.device_code, opts)).token == nil)
  assert(assert(GithubDevice.poll(GithubSignIn.CLIENT, code.device_code, opts)).token!.token == "ghu_1")
  assert(assert(GithubDevice.refresh(GithubSignIn.CLIENT, "ghr_1", opts)).token == "ghu_2")
  assert(sent[1]!.url == "https://github.com" .. DEVICE and sent[4]!.url == "https://github.com" .. TOKEN)
  assert(sent[2]!.body["device_code"] == "dc1" and sent[4]!.body["refresh_token"] == "ghr_1")
end

local function test_nothing_else_goes_through()
  local sent: mut {Sent} = {}
  local client = relay({}, sent)
  local function status(path: string, body: {string: Json.Value} | string): integer
    return client:request("POST", path, { headers = JSON, body = if body is string then body else assert(Json.encode(body)) end }).status
  end
  assert(status(DEVICE, { client_id = "Iv23liOfAnother" }) == 400)
  assert(status(DEVICE, "no JSON") == 400)
  assert(status(DEVICE, ("x"):rep(20000)) == 400, "more than a sign-in asks")
  assert(status(TOKEN, { client_id = GithubSignIn.CLIENT, grant_type = "authorization_code", code = "x" }) == 400)
  assert(status("/login/oauth/authorize", {}) == 404)
  local read = client:request("GET", DEVICE, {}).status
  assert(read == 405, tostring(read))
  assert(#sent == 0)
end

local function test_what_a_request_adds_stays_behind()
  local sent: mut {Sent} = {}
  local client = relay({ "{}" }, sent)
  client:request("POST", DEVICE, { headers = JSON, body = assert(Json.encode({ client_id = GithubSignIn.CLIENT, scope = "repo", client_secret = "s" })) })
  assert(sent[1]!.body["scope"] == nil and sent[1]!.body["client_secret"] == nil)
end
