--- The services that a person can sign in to, such as GitHub, and the sign-in itself: the device flow of OAuth (RFC 8628). services.json has them, one in each
--- line: its `name`, the `host` that gets the token, the addresses that give a `code` and then a `token`, the id of the `client`, which is not secret,
--- the `scope` if the service needs one, and the `variable` that has the name of the token for programs. `drops` has the headers that a page cannot send, and
--- `how` tells the person what to do if a program needs a sign-in.
---
--- The host of the machine takes the token out of the answer and keeps it. This program receives `key:HOST` in its place, which every program can send
--- to the host of the service.
---
--- If the host of the machine has the service of the keys ([`Own.FACTOTUM`]), that signs in, and knows only GitHub.
--- TODO: remove the other way, and all but `host`, `variable` and `drops` of services.json, once the apps for the Mac and the iPhone have that service too.

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Oauth = require("cosmic.oauth")
local Own = require("lib.own")
local Shape = require("cosmic.shape")
local sys = require("cosmic.sys")
local Win = require("lib.win")

local record Service
  name: string
  host: string
  code: string
  token: string
  client: string
  scope?: string
  variable: string
  drops?: {string}
  how?: string
end

local record Services
  type Service = Service
end

local CODE <const> = Shape.record_of("cosmic.oauth.DeviceCode")
local SERVICES <const> = Shape.list(Shape.record_of("Service").spec)
--- The folder with the sign-ins that wait, one file for each service. The device codes in it are only names, so they are not secret.
local WAITS <const> = Own.HOME .. "/.sign-in"
--- A stored code is used again only if it lasts so many seconds more.
local LEFT <const> = 120

--- Returns the service `name` of the list.
function Services.named(name: string): Service
  local list, why = Shape.decode_into(Own.original("services.json"), SERVICES)
  if list == nil then error("services.json: " .. tostring(why), 0) end
  for _, one in ipairs(list) do
    if one.name == name then return one end
  end
  error("services.json has no service " .. name)
end

--- Returns the message of `why` for a person.
local function said(why: Failure): string
  return (why.message:gsub("^oauth: ", ""))
end

--- Returns the object in the next line of `file`, or false at its end.
local function told(file: Fs.File): ({string: Json.Value} | false) | (nil, Failure)
  local line, why = file:read(4096)
  if line == nil then return nil, why end
  if line == false then return false end
  return Json.decode_object(line)
end

--- Signs in as [`Services.sign_in`] does, by the service of the keys.
local function by_factotum(service: Service, show: function(code: string, address: string)): (true) | (nil, Failure)
  local path <const> = Own.FACTOTUM .. "/signin"
  while true do
    local asked, refused = Fs.write(path, service.host)
    if asked == nil then return nil, refused end
    local opened, unopened = Fs.open_read(path)
    if opened == nil then return nil, unopened end
    local file <close> = opened
    local begun, why = told(file)
    if begun ~= nil and begun ~= false then
      show(Json.string_of(begun["code"]) or "", Json.string_of(begun["url"]) or "")
      local done: ({string: Json.Value} | false)?
      done, why = told(file)
      if done ~= nil then return true end
    end
    -- The service ends with the page. That of the next page goes on with the same code.
    if why == nil or why.errno ~= sys.ECONNRESET then
      return nil, why or Failure.new("the sign-in has ended")
    end
  end
end

--- Signs in to `service`. Gives `show` the code and the address where the person enters it, and returns when they have done that.
function Services.sign_in(service: Service, show: function(code: string, address: string)): (true) | (nil, Failure)
  if Own.FACTOTUM ~= "" then return by_factotum(service, show) end
  if Env.get(service.variable) ~= "key:" .. service.host then
    return nil, Failure.new("This app cannot sign in to " .. service.name .. " yet")
  end
  -- A phone often drops the page while the person is at the service. This program then starts again and goes on with the same code.
  local file = WAITS .. "/" .. service.name
  -- Not every service has a key exchange that a quantum computer cannot break.
  local how: Oauth.PostOptions = { client_id = service.client, timeout_ns = Clock.seconds(30), classical = true }
  local stored, _ = Fs.read(file)
  local code = Shape.decode_into(stored or "", CODE.spec)
  if code == nil or code.expires_at < Clock.now_ns() // Clock.seconds(1) + LEFT then
    local got, why = Oauth.device_code(service.code, if service.scope ~= nil then { { name = "scope", value = service.scope! } } else {} end, how)
    if got == nil then
      return nil, Failure.new(service.name .. " gave no code: " .. said(why))
    end
    code = got
  end
  assert(Fs.mkdirs(WAITS))
  assert(Fs.save(file, assert(Json.encode_any(code))))
  show(code.user_code, code.verification_uri)
  local got, why = Oauth.device_tokens(service.token, code, how)
  if got == nil and why.kind == "cancelled" then return nil, why end
  -- The code gives no token any more.
  local _, _ = Fs.remove(file)
  if got ~= nil then return true end
  return nil, if why.kind == "timeout" then Failure.new("The code has expired, or another window has a newer one") else Failure.new(service.name .. ": " .. said(why)) end
end

--- Runs the window of the app that signs in to the service `name`. `about` returns the text for a person who is signed in, or "" for one who is not.
function Services.window(name: string, about: function(token: string): (string) | (nil, Failure))
  local service = Services.named(name)
  local own = Win.own
  local function show(text: string)
    assert(Win.write(own .. "/body", text .. "\n"))
  end
  -- No sign-in takes the place of another one, and only the person can delete one.
  local again <const> = if Own.FACTOTUM ~= "" then "[Delete the sign-in](!delete)" else "[Sign in again](!again)" end
  --- Shows the text for a person who is signed in. Returns false if nobody is.
  local function signed_in(): boolean
    local text, why = about("key:" .. service.host)
    if text == "" then return false end
    show(if text ~= nil then text .. "\n\n" .. again else "**" .. name .. " did not answer:** " .. tostring(why) .. "\n\n[Try again](!look)" end)
    return true
  end
  local function start()
    show(name .. " makes a code...")
    local done, why = Services.sign_in(service, function(code: string, address: string)
      show("Enter this code at [" .. address:gsub("^https://", "") .. "](" .. address .. "):\n\n# " .. code .. "\n\nThis window shows when you are signed in. The code is valid for a few minutes.")
    end)
    -- The answer with the token can be lost on its way to this program, and the host has it then.
    if signed_in() then return end
    show("**" .. (if done == nil then "The sign-in did not finish.** " .. why.message .. "." else name .. " refused the new token.**" end) .. "\n\n[Try again](!again)" .. (if Own.FACTOTUM ~= "" then " " .. again else "" end))
  end

  local events = Win.events()
  Win.resumes()
  assert(Win.write(own .. "/ctl", "view"))
  if not signed_in() then start() end
  for event in events do
    if event["text"] == "delete" then
      assert(Win.write(own .. "/ctl", "forget " .. service.host))
    elseif event["kind"] == "forgot" or (event["kind"] == "press" and (event["text"] == "again" or (event["text"] == "look" and not signed_in()))) then
      start()
    end
  end
end

return Services
