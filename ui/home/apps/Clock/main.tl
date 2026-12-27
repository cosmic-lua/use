--- The time at the right of the tag of the page: `win run Clock`. Its window is hidden: press `Clock` beside the time to show it. It is a form that says how the time looks, and `Stop` there ends it.
--- To have it each time the page loads, put `win run Clock` in ~/start.sh. The form is kept in ~/clock.md.

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("lib.link")
local Poll = require("cosmic.poll")
local Time = require("cosmic.time")

local own = Link.own
local KEPT <const> = (Env.get("HOME") or "/home") .. "/clock.md"
local FIRST <const> = "```form\nzone: America/Los_Angeles\nhours: (x) 12 ( ) 24\nseconds: [ ]\nminutes fast: 0\n```\n"

--- What stands in the form.
local function values(): {string: Json.Value}
  local text, _ = Link.read(own .. "/values")
  local out, _ = Json.decode_object(text or "")
  return out or {}
end

--- The time now, as the form says.
local function now(form: {string: Json.Value}): string
  local zone, why = Time.zone(Json.string_of(form["zone"]) or "UTC")
  if zone == nil then return "**" .. tostring(why) .. "**" end
  local fast = tonumber(Json.string_of(form["minutes fast"]) or "") or 0
  local its = Time.civil(Clock.now_ns() + math.floor(fast * 60) * 1000000000, zone)
  local seconds = if form["seconds"] == true then (":%02d"):format(its.second) else "" end
  if form["hours"] == "24" then return ("%02d:%02d%s"):format(its.hour, its.minute, seconds) end
  return ("%d:%02d%s %s"):format((its.hour + 11) % 12 + 1, its.minute, seconds, if its.hour < 12 then "AM" else "PM" end)
end

Poll.run(function()
  local events = assert(Link.follow(own))
  local kept, _ = Fs.read(KEPT)
  assert(Link.write(own .. "/ctl", "hide"))
  assert(Link.write(own .. "/ctl", "view"))
  assert(Link.write(own .. "/body", kept or FIRST))
  local form = values()
  local shown = ""
  local function show()
    local text = now(form)
    if text ~= shown then assert(Link.write("page/status", text)) end
    shown = text
  end
  Poll.spawn(function()
    repeat
      show()
    until Clock.sleep(Clock.ms(200)) == nil
  end)
  for event in events do
    if event["kind"] == "body" then
      form = values()
      show()
      assert(Fs.write(KEPT, assert(Link.read(own .. "/body"))))
    end
  end
end)
