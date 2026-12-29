--- The services that a person can sign in to, such as GitHub, and the sign-in itself: the device flow of OAuth (RFC 8628). services.json has them, one in each
--- line: its `name`, the `host` that gets the token, the addresses that give a `code` and then a `token`, the id of the `client`, which is not secret,
--- the `scope` if the service needs one, and the `variable` that has the name of the token for programs. `drops` has the headers that a page cannot send.
---
--- The host of the machine takes the token out of the answer and keeps it. This program receives `key:HOST` in its place, which every program can send
--- to the host of the service.

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("lib.link")
local Oauth = require("cosmic.oauth")
local Own = require("lib.own")
local Shape = require("cosmic.shape")
local type Url = require("cosmic.url")

local record Service
  name: string
  host: string
  code: string
  token: string
  client: string
  scope?: string
  variable: string
  drops?: {string}
end

local record Services
  type Service = Service
end

local SERVICES <const> = Shape.list(Shape.record_of("Service").spec)
--- The folder with the sign-ins that wait, one file for each service. The device codes in it are only names, so they are not secret.
local WAITS <const> = Own.HOME .. "/.sign-in"
--- How long the person has to enter a code, in seconds, if the service does not say it.
local LASTS <const> = 900
--- A stored code is used again only if it lasts so many seconds more.
local LEFT <const> = 120

local function form(address: string, fields: {Url.Pair}, client: string): ({string: Json.Value}) | (nil, Failure)
  -- Not every service has a key exchange that a quantum computer cannot break.
  local got, why = Oauth.post(address, fields, { client_id = client, timeout_ns = Clock.seconds(30), classical = true })
  if got == nil then return nil, why end
  if got.status >= 500 or got.status == 429 then
    return nil, Failure.new("status " .. tostring(got.status))
  end
  return Json.decode_object(got.body)
end

--- Returns the service `name` of the list.
function Services.named(name: string): Service
  local list, why = Shape.decode_into(Own.original("services.json"), SERVICES)
  if list == nil then error("services.json: " .. tostring(why), 0) end
  for _, one in ipairs(list) do
    if one.name == name then return one end
  end
  error("services.json has no service " .. name)
end

--- Signs in to `service`. Gives `show` the code and the address where the person enters it, and returns when they have done that.
function Services.sign_in(service: Service, show: function(code: string, address: string)): (true) | (nil, Failure)
  if Env.get(service.variable) ~= "key:" .. service.host then
    return nil, Failure.new("This app cannot sign in to " .. service.name .. " yet")
  end
  -- A phone often drops the page while the person is at the service. This program then starts again and goes on with the same code.
  local file = WAITS .. "/" .. service.name
  local stored, _ = Fs.read(file)
  local asked = Json.decode_object(stored or "")
  if asked == nil or (Json.integer_of(asked["ends"]) or 0) < Clock.now_ns() + Clock.seconds(LEFT) then
    local got, unasked = form(service.code, if service.scope ~= nil then { { name = "scope", value = service.scope! } } else {} end, service.client)
    if got == nil then
      return nil, Failure.new(service.name .. " did not answer: " .. unasked.message)
    end
    local new: mut {string: Json.Value} = { ends = Clock.now_ns() + Clock.seconds(Json.integer_of(got["expires_in"]) or LASTS) }
    for name, value in pairs(got) do
      new[name] = value
    end
    asked = new
  end
  local device, code = Json.string_of(asked["device_code"]), Json.string_of(asked["user_code"])
  local address, ends = Json.string_of(asked["verification_uri"]), assert(Json.integer_of(asked["ends"]))
  if device == nil or code == nil or address == nil then
    return nil, Failure.new(service.name .. " gave no code: " .. (Json.string_of(asked["error"]) or "the answer is not complete"))
  end
  assert(Fs.mkdirs(WAITS))
  assert(Fs.save(file, assert(Json.encode(asked))))
  show(code, address)
  local every = Json.integer_of(asked["interval"]) or 5
  --- Forgets the code, which gives no token any more.
  local function over(why: string): (true) | (nil, Failure)
    local _, _ = Fs.remove(file)
    if why == "" then return true end
    return nil, Failure.new(why)
  end
  while Clock.now_ns() < ends do
    local slept, cancelled = Clock.sleep(Clock.seconds(every))
    if slept == nil then return nil, cancelled end
    -- The connection can fail while the person is at the service, so no answer is the same as one that says to wait.
    local got = form(service.token, { { name = "grant_type", value = "urn:ietf:params:oauth:grant-type:device_code" }, { name = "device_code", value = device } }, service.client)
    if got == nil then continue end
    if got["access_token"] ~= nil then return over("") end
    local why = Json.string_of(got["error"])
    if why == "slow_down" then
      every = Json.integer_of(got["interval"]) or (every + 5)
    elseif why == "access_denied" then
      return over("You cancelled the sign-in")
    elseif why == "expired_token" then
      break
    elseif why ~= "authorization_pending" then
      return over(service.name .. " refused the sign-in: " .. (why or "the answer has no token"))
    end
  end
  return over("The code has expired, or another window has a newer one")
end

--- Runs the window of the app that signs in to the service `name`. `about` returns the text for a person who is signed in, or "" for one who is not.
function Services.window(name: string, about: function(token: string): (string) | (nil, Failure))
  local service = Services.named(name)
  local own = Link.own
  local function show(text: string)
    assert(Link.write(own .. "/body", text .. "\n"))
  end
  --- Shows the text for a person who is signed in. Returns false if nobody is.
  local function signed_in(): boolean
    local text, why = about("key:" .. service.host)
    if text == "" then return false end
    show(if text ~= nil then text .. "\n\n[Sign in again](!again)" else "**" .. name .. " did not answer:** " .. tostring(why) .. "\n\n[Try again](!again)" end)
    return true
  end
  local function start()
    show(name .. " makes a code...")
    local done, why = Services.sign_in(service, function(code: string, address: string)
      show("Enter this code at [" .. address:gsub("^https://", "") .. "](" .. address .. "):\n\n# " .. code .. "\n\nThis window shows when you are signed in. The code is valid for a few minutes.")
    end)
    -- The answer with the token can be lost on its way to this program, and the host has it then.
    if signed_in() then return end
    show("**" .. (if done == nil then "The sign-in did not finish.** " .. why.message .. "." else name .. " refused the new token.**" end) .. "\n\n[Try again](!again)")
  end

  local events = assert(Link.follow(own))
  assert(Link.write(own .. "/ctl", "view"))
  if not signed_in() then start() end
  for event in events do
    if event["kind"] == "press" and event["text"] == "again" then start() end
  end
end

return Services
