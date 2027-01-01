--- The services that a person can sign in to, such as GitHub. services.json has them, one in each line: its `name`, the `host` that gets the token, and the
--- `variable` that has the name of the token for programs. The other fields are for the relay of the page (cmd/sign_in), which passes the sign-in on.
---
--- The service of the keys ([`Own.FACTOTUM`]) signs in, and knows only GitHub. It keeps the token. A program has `key:HOST` in its place, which every program
--- can send to the host of the service.

local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Shape = require("cosmic.shape")
local sys = require("cosmic.sys")
local Win = require("lib.win")

local record Service
  name: string
  host: string
  variable: string
end

local record Services
  type Service = Service
end

local SERVICES <const> = Shape.list(Shape.record_of("Service").spec)

--- Returns the service `name` of the list.
function Services.named(name: string): Service
  local list, why = Shape.decode_into(Own.original("services.json"), SERVICES)
  if list == nil then error("services.json: " .. tostring(why), 0) end
  for _, one in ipairs(list) do
    if one.name == name then return one end
  end
  error("services.json has no service " .. name)
end

--- Returns the object in the next line of `file`, or false at its end.
local function told(file: Fs.File): ({string: Json.Value} | false) | (nil, Failure)
  local line, why = file:read(4096)
  if line == nil then return nil, why end
  if line == false then return false end
  return Json.decode_object(line)
end

--- Signs in to `service`. Gives `show` the code and the address where the person enters it, and returns when they have done that.
function Services.sign_in(service: Service, show: function(code: string, address: string)): (true) | (nil, Failure)
  local path <const> = Own.FACTOTUM .. "/signin"
  local asks = true
  while true do
    if asks then
      local asked, refused = Fs.write(path, service.host)
      if asked == nil then return nil, refused end
    end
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
    local ended = why ~= nil and why.errno == sys.ECONNRESET
    -- Another window can have asked too, which ends this sign-in. The file has the newest one then, and both windows wait for it. If not, the file says
    -- again why this one ended.
    if not ended and not asks then
      return nil, why or Failure.new("the sign-in has ended")
    end
    asks = ended
  end
end

--- Runs the window of the app that signs in to the service `name`. `about` returns the text for a person who is signed in, or "" for one who is not.
function Services.window(name: string, about: function(token: string): (string) | (nil, Failure))
  local service = Services.named(name)
  local own = Win.own
  local function show(text: string)
    assert(Win.write(own .. "/body", text .. "\n"))
  end
  -- No sign-in takes the place of another one, and only the person can delete one.
  local delete <const> = "[Delete the sign-in](!delete)"
  --- Shows the text for a person who is signed in. Returns false if nobody is.
  local function signed_in(): boolean
    local text, why = about("key:" .. service.host)
    if text == "" then return false end
    show(if text ~= nil then text .. "\n\n" .. delete else "**" .. name .. " did not answer:** " .. tostring(why) .. "\n\n[Try again](!look)" end)
    return true
  end
  local function start()
    show(name .. " makes a code...")
    local done, why = Services.sign_in(service, function(code: string, address: string)
      show("Enter this code at [" .. address:gsub("^https://", "") .. "](" .. address .. "):\n\n# " .. code .. "\n\nThis window shows when you are signed in. The code is valid for a few minutes.")
    end)
    -- The answer with the token can be lost on its way to this program, and the host has it then.
    if signed_in() then return end
    show("**" .. (if done == nil then "The sign-in did not finish.** " .. why.message .. "." else name .. " refused the new token.**" end) .. "\n\n[Try again](!again) " .. delete)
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
