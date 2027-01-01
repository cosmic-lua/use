--- The programs that serve files to all other programs, such as the conversations with agents at /mnt/agent. Each is `services/NAME.tl`, which listens at the
--- socket of the service NAME ([`cosmic.service`]). The program of the windows starts them, and starts one again that has ended. A person can change
--- the program of one, or write an own one and add its line here.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local Dumps = require("lib.dumps")
local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
local String = require("cosmic.string")

local record Served
  --- A service, and the folder where its files are for all programs.
  record One
    name: string
    at: string
  end
  ALL: {One}
end

Served.ALL = { { name = "agent", at = "/mnt/agent" }, { name = "bugs", at = "/mnt/bugs" }, { name = "dump", at = Dumps.AT }, { name = "marks", at = "/mnt/marks" } }

--- The first and the longest time between the end of a service and its next start. The time doubles after each run that was shorter than `LONG`.
local SOON <const>, LATE <const>, LONG <const> = Clock.ms(500), Clock.seconds(60), Clock.seconds(30)

--- Returns whether a line of the file `namespace` mounts something at `at` (static/boot.tl), such as the same service of another machine.
local function taken(at: string): boolean
  if Env.get("PLAIN") == "1" then return false end
  for line in Own.text("namespace"):gmatch("[^\n]+") do
    if line:match("^%s*mount%s+%S+%s+([^%s#]+)") == at then return true end
  end
  return false
end

--- Returns the services that can run here: a home folder that is not on a disk of cosmic, as in a test, has no earlier texts. One that `namespace` mounts from
--- another machine does not run here.
function Served.here(): {Served.One}
  local out: mut {Served.One} = {}
  for _, one in ipairs(Served.ALL) do
    if (one.at ~= Dumps.AT or Dumps.able()) and not taken(one.at) then out[#out + 1] = one end
  end
  return out
end

--- Puts the files of all services at their folders, for this program and those that it starts. Nothing connects before a program uses one.
function Served.mount(): (true) | (nil, Failure)
  for _, one in ipairs(Served.here()) do
    local path, unmade = Service.socket(one.name)
    if path == nil then return nil, unmade end
    local mounted, why = Directory.mount(one.at, Net.unix(path))
    if mounted == nil then return nil, why end
  end
  return true
end

--- Runs the program of `one` in the time zone `zone` until it ends. Returns the end of what it wrote about its errors, or nil if this task is cancelled.
local function run(one: Served.One, zone: string): string?
  local program = Own.CAME .. "/services/" .. one.name .. ".tl"
  local env = Env.all()
  -- A machine in a page does not know the zone, and the page does.
  env["TZ"] = zone
  -- After the first child with a process group of its own, each wait for any child wakes this program once a second.
  local handle, why = Child.start({ assert(Proc.executable()), program }, { cwd = Own.CAME, env = env, stdin = "null", stdout = "null", stderr = "capture", capture_limit = 4096, ends_with_parent = true, process_group = false, timeout_ns = Child.FOREVER })
  if handle == nil then return tostring(why) end
  local held <close> = handle
  local result, lost = held:wait()
  if result == nil then return if lost.kind == "cancelled" then nil else tostring(lost) end end
  return String.trim(String.as_utf8(result.stderr or "") .. "\nexit " .. tostring(Child.shell_status(result)))
end

--- Keeps the service `one` running, in a task of its own. `ended` gets the reason when it ended, and the time until its next start. If the service ends
--- again and again for one reason, `ended` gets that once. `zone` is the name of the time zone of the person.
function Served.keep(one: Served.One, zone: string, ended: function(why: string, rest: integer))
  local rest, last = SOON, ""
  repeat
    local began = Clock.monotonic_ns()
    local why = run(one, zone)
    if why == nil then return end
    if Clock.monotonic_ns() - began > LONG then rest, last = SOON, "" end
    if why ~= last then ended(why, rest) end
    last = why
    local now = rest
    rest = math.min(rest * 2, LATE)
  until Clock.sleep(now) == nil
end

return Served
