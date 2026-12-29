--- Passes the sign-in of the page to a service on. A web page cannot read the answers of most services, but it can read those of this Worker. For the
--- service with the addresses `https://github.com/login/device/code` and `https://github.com/login/oauth/access_token`:
---
---     POST /github.com/login/device/code           returns a code that the person enters at the service
---     POST /github.com/login/oauth/access_token    returns the token after that, or a new token for a refresh token
---
--- It serves only the services in static/home/services.json, each with the client named there, and has no secret. Anyone can send the same requests to a
--- service from their own computer, so it answers the pages of every origin. A token passes through it, and it neither stores nor logs a token.

local Clock = require("cosmic.clock")
local Cors = require("cosmic.web.cors")
local Input = require("cosmic.web.input")
local Oauth = require("cosmic.oauth")
local Shape = require("cosmic.shape")
local type Url = require("cosmic.url")
local Web = require("cosmic.web")

--- What this Worker reads of a service.
local record Service
  name: string
  code: string
  token: string
  client: string
  scope?: string
end

local record Relay
  type Service = Service
  --- The options of [`Relay.app`].
  record Spec
    services: {Service}
    --- Sends a request. The default is [`Http.request`], and a test gives its own.
    request?: Oauth.Request
  end
end

local SERVICES <const> = Shape.list(Shape.record_of("Service").spec)
--- The fields that a request for a token can have besides the client, and the kinds of grant.
local FIELDS <const>: {string} = { "grant_type", "device_code", "refresh_token" }
local GRANTS <const>: {string: boolean} = { ["urn:ietf:params:oauth:grant-type:device_code"] = true, refresh_token = true }
--- The maximum size in bytes of a request and of an answer.
local MOST <const> = 16 * 1024

--- Returns the services in `text`, the contents of services.json.
function Relay.services(text: string): {Service}
  local list, why = Shape.decode_into(text, SERVICES)
  if list == nil then error("services.json: " .. tostring(why), 0) end
  return list
end

--- Returns an error in the form of OAuth.
local function refuse(status: integer, why: string): Web.Response
  return Web.json({ error = why }, { status = status })
end

--- Returns the route to `address`. `passed` returns the fields to send for those that came, or an error.
local function route(spec: Relay.Spec, service: Service, address: string, passed: function(asked: {string: string}): {Url.Pair}, string): Web.Route
  return Web.post(address:gsub("^https:/", ""), function(req: Web.Request): Web.Response
    local form = Input.form(req, { max_bytes = MOST })
    if form.value == nil then return refuse(form.invalid!.status, "the body is not a form") end
    local asked: mut {string: string} = {}
    for name, values in pairs(form.value!.by_name) do
      asked[name] = values[1]!
    end
    if asked["client_id"] ~= service.client then
      return refuse(400, "this serves only the client of use.cosmic.as at " .. service.name)
    end
    local fields, wrong = passed(asked)
    if wrong ~= "" then return refuse(400, wrong) end
    -- Not every service has a hybrid key exchange yet.
    local got, _ = Oauth.post(address, fields, { client_id = service.client, timeout_ns = Clock.seconds(20), max_bytes = MOST, classical = true, request = spec.request })
    if got == nil then return refuse(502, service.name .. " did not answer") end
    return Web.text(got.body, { status = got.status, headers = { ["Content-Type"] = "application/json" } })
  end, { body_limit = MOST })
end

--- Returns the web app.
function Relay.app(spec: Relay.Spec): Web.App
  local routes: mut {Web.Route} = {}
  for _, service in ipairs(spec.services) do
    routes[#routes + 1] = route(spec, service, service.code, function(_: {string: string}): {Url.Pair}, string
      return if service.scope ~= nil then { { name = "scope", value = service.scope! } } else {} end, ""
    end)
    routes[#routes + 1] = route(spec, service, service.token, function(asked: {string: string}): {Url.Pair}, string
      if GRANTS[asked["grant_type"] or ""] ~= true then return {}, "unknown grant type" end
      local fields: mut {Url.Pair} = {}
      for _, name in ipairs(FIELDS) do
        local value = asked[name]
        if value ~= nil then fields[#fields + 1] = { name = name, value = value } end
      end
      return fields, ""
    end)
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
