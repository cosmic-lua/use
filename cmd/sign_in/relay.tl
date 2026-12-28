--- Passes the sign-in to GitHub of the page on ([`cosmic.github_device`]). A web page cannot read the answers of github.com, but it can read
--- those of this Worker.
---
---     POST /login/device/code           returns a code that the person enters at GitHub
---     POST /login/oauth/access_token    returns the token after that, or a new token for a refresh token
---
--- It serves only cosmic's own App ([`GithubSignIn.CLIENT`]) and has no secret. Anyone can send the same requests to GitHub from their own computer,
--- so it answers the pages of every origin. A token passes through it, and it neither stores nor logs a token.

local Clock = require("cosmic.clock")
local Cors = require("cosmic.web.cors")
local GithubSignIn = require("cosmic.agent.github_sign_in")
local Http = require("cosmic.http")
local Json = require("cosmic.json")
local Web = require("cosmic.web")
local type Github = require("cosmic.github")

local record Relay
  --- The options of [`Relay.app`].
  record Spec
    --- Sends a request. The default is [`Http.request`], and a test gives its own.
    request?: Github.Request
  end
end

--- The fields that each address accepts besides the client id, and the kinds of grant.
local FIELDS <const>: {string: {string}} = {
  ["/login/device/code"] = {},
  ["/login/oauth/access_token"] = { "grant_type", "device_code", "refresh_token" },
}
local GRANTS <const>: {string: boolean} = { ["urn:ietf:params:oauth:grant-type:device_code"] = true, refresh_token = true }
--- The maximum size in bytes of a request and of an answer.
local MOST <const> = 16 * 1024

--- Returns an error in the form that GitHub uses.
local function refuse(status: integer, why: string): Web.Response
  return Web.json({ error = why }, { status = status })
end

--- Returns the web app.
function Relay.app(spec: Relay.Spec): Web.App
  local send: Github.Request = spec.request or Http.request
  local routes: mut {Web.Route} = {}
  for path, fields in pairs(FIELDS) do
    routes[#routes + 1] = Web.post(path, function(req: Web.Request): Web.Response
      local body, _ = req:bytes()
      local asked = if body ~= nil then Json.decode_object(body) else nil end
      if asked == nil then return refuse(400, "the body is not a JSON object") end
      if asked["client_id"] ~= GithubSignIn.CLIENT then
        return refuse(400, "this serves only cosmic's own App")
      end
      local grant = Json.string_of(asked["grant_type"])
      if #fields > 0 and not (grant ~= nil and GRANTS[grant] == true) then
        return refuse(400, "unknown grant type")
      end
      local passed: mut {string: Json.Value} = { client_id = GithubSignIn.CLIENT }
      for _, name in ipairs(fields) do
        local value = Json.string_of(asked[name])
        if value ~= nil then passed[name] = value end
      end
      local got, _ = send("POST", "https://github.com" .. path, { timeout_ns = Clock.seconds(20), body = assert(Json.encode(passed)), follow = false,
        -- github.com has no hybrid key exchange yet.
        classical = true, max_bytes = MOST,
        headers = { Accept = "application/json", ["Content-Type"] = "application/json", ["User-Agent"] = "cosmic" } })
      if got == nil then return refuse(502, "GitHub did not answer") end
      return Web.text(got.body, { status = got.status, headers = { ["Content-Type"] = "application/json" } })
    end, { body_limit = MOST })
  end
  return Web.app{
    routes = routes,
    middleware = {
      function(inner: Web.Handler): Web.Handler
        return function(req: Web.Request): Web.Response
          local res = inner(req)
          Web.set_header(res, "Cache-Control", "no-store")
          Web.set_header(res, "X-Content-Type-Options", "nosniff")
          return res
        end
      end,
      Cors.middleware{ allow_origins = { "*" }, allow_methods = { "POST" }, allow_headers = { "Content-Type", "User-Agent" }, max_age_seconds = 86400 },
    },
    trailing_slash = "strict",
    builtin = false,
  }
end

return Relay
