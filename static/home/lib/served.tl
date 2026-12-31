--- The programs that serve files to all other programs, such as the conversations with agents at /mnt/agent. Each is `services/NAME.tl`, which listens at the
--- socket of the service NAME ([`cosmic.service`]). The program of the windows starts them, and starts one again that has ended. A person can change
--- the program of one, or write an own one and add its line here.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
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

Served.ALL = { { name = "agent", at = "/mnt/agent" }, { name = "marks", at = "/mnt/marks" } }

--- The first and the longest time between the end of a service and its next start. The time doubles after each run that was shorter than `LONG`.
local SOON <const>, LATE <const>, LONG <const> = Clock.ms(500), Clock.seconds(60), Clock.seconds(30)

--- Puts the files of all services at their folders, for this program and those that it starts. Nothing connects before a program uses one.
function Served.mount(): (true) | (nil, Failure)
  for _, one in ipairs(Served.ALL) do
    local path, unmade = Service.socket(one.name)
    if path == nil then return nil, unmade end
    local mounted, why = Directory.mount(one.at, Net.unix(path))
    if mounted == nil then return nil, why end
  end
  return true
end

--- Runs the program of `one` until it ends. Returns the end of what it wrote about its errors.
local function run(one: Served.One): string
  local program = Own.path("services/" .. one.name .. ".tl")
  local handle, why = Child.start({ assert(Proc.executable()), program }, { cwd = Fs.dirname(Fs.dirname(program)), env = Env.all(), stdin = "null", stdout = "null", stderr = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER })
  if handle == nil then return tostring(why) end
  local held <close> = handle
  local errors, said = assert(held.stderr_stream), ""
  while true do
    local data = errors:read(4096)
    if data == nil or data == false then break end
    said = (said .. data):sub(-4096)
  end
  local result, _ = held:wait()
  local status = if result ~= nil then Child.shell_status(result) else 1 end
  return String.trim(String.as_utf8(said) .. "\nexit " .. tostring(status))
end

--- Keeps the service `one` running, in a task of its own. `ended` gets the reason when it ended, and the time until its next start. If the service ends
--- again and again for one reason, `ended` gets that once.
function Served.keep(one: Served.One, ended: function(why: string, rest: integer))
  local rest, last = SOON, ""
  repeat
    local began = Clock.monotonic_ns()
    local why = run(one)
    if Clock.monotonic_ns() - began > LONG then rest, last = SOON, "" end
    if why ~= last then ended(why, rest) end
    last = why
    local now = rest
    rest = math.min(rest * 2, LATE)
  until Clock.sleep(now) == nil
end

return Served
