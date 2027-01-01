--- Shows the time at the right of the page's tag: `Clock`. It needs no window, so press `Show` in `List` to see its window. The window has a form for
--- the time zone and the format, and `Stop` there ends the clock. Until then, it starts again with the page. The form is stored in ~/clock.md.

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Time = require("cosmic.time")
local Win = require("lib.win")

local own = Win.own
local KEPT <const> = (Env.get("HOME") or "/machine") .. "/clock.md"
local FIRST <const> = "```form\nzone: America/Los_Angeles\nhours: (x) 12 ( ) 24\nseconds: [ ]\nminutes fast: 0\n```\n"

--- Returns the values of the form.
local function values(): {string: Json.Value}
  local text, _ = Win.read(own .. "/values")
  local out, _ = Json.decode_object(text or "")
  return out or {}
end

--- Formats the current time according to the form.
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
  local events = Win.events()
  local kept, _ = Fs.read(KEPT)
  -- A line in ~/start.sh can start it too, beside the one that goes on.
  if Fs.read("/prog/self/resume") == nil then
    for _, row in ipairs(assert(Win.all())) do
      if row.ran == "Clock" and row.id ~= own and Fs.read("/prog/resume/" .. row.id) ~= nil then
        return
      end
    end
    Win.resumes()
  end
  assert(Win.write(own .. "/ctl", "hide"))
  assert(Win.write(own .. "/ctl", "view"))
  assert(Win.write(own .. "/body", kept or FIRST))
  local form = values()
  local shown = ""
  local function show()
    local text = now(form)
    if text ~= shown then assert(Win.write(Win.SCREEN .. "/status", text)) end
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
      assert(Fs.write(KEPT, assert(Win.read(own .. "/body"))))
    end
  end
end)
