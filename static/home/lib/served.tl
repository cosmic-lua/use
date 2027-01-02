--- The programs that serve files to all other programs, such as the conversations with agents at /mnt/agent. Each listens at the
--- socket of the service NAME ([`cosmic.service`]). The program of the windows starts them, and one that ends starts again. Those that came with cosmic run in
--- one program, services/all.tl. A person can change `services/NAME.tl`, or write an own one and add its line here: it then is a program of its own.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
local Shape = require("cosmic.shape")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")

local record Served
  --- A service, and the folder where its files are for all programs.
  record One
    name: string
    at: string
    --- Whether the page needs it from the start. Otherwise a first page shows before the service starts.
    soon?: boolean
  end
  --- What the program of several services writes when one has ended: the folder of its files, why it ended, and the time until its next start.
  record Ended
    at: string
    why: string
    rest: integer
  end
  ALL: {One}
  --- How long a service waits that the page does not need from the start.
  LATER: integer
end

local ENDED <const> = Shape.record_of("Served.Ended").spec

Served.ALL = { { name = "agent", at = "/mnt/agent" }, { name = "bugs", at = "/mnt/bugs" }, { name = "marks", at = "/mnt/marks" }, { name = "github", at = "/mnt/github" }, { name = "plumb", at = "/mnt/plumb", soon = true } }

Served.LATER = Clock.seconds(2)

--- The first and the longest time between the end of a service and its next start. The time doubles after each run that was shorter than `LONG`.
local SOON <const>, LATE <const>, LONG <const> = Clock.ms(500), Clock.seconds(60), Clock.seconds(30)

--- Returns the services that run here. One that `namespace` mounts from another machine does not.
function Served.here(): {Served.One}
  local out: mut {Served.One} = {}
  for _, one in ipairs(Served.ALL) do
    if not Own.mounts(one.at) then out[#out + 1] = one end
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

--- Runs the program `services/NAME.tl` with `words` until it ends. `told` gets each line that it writes. Returns the end of what it wrote about its
--- errors, or nil if this task is cancelled.
local function run(name: string, words: {string}, told: function(line: string)): string?
  local argv: mut {string} = { assert(Proc.executable()), Own.CAME .. "/services/" .. name .. ".tl" }
  for _, word in ipairs(words) do
    argv[#argv + 1] = word
  end
  -- After the first child with a process group of its own, each wait for any child wakes this program once a second.
  local handle, why = Child.start(argv, { cwd = Own.CAME, env = Env.all(), stdin = "null", stdout = "stream", stderr = "capture", capture_limit = 4096, ends_with_parent = true, process_group = false, timeout_ns = Child.FOREVER })
  if handle == nil then return tostring(why) end
  local held <close> = handle
  for line in Stream.lines(assert(held.stdout_stream)):each() do
    told(line)
  end
  local result, lost = held:wait()
  if result == nil then return if lost.kind == "cancelled" then nil else tostring(lost) end end
  return String.trim(String.as_utf8(result.stderr or "") .. "\nexit " .. tostring(Child.shell_status(result)))
end

--- Calls `runs`, and again each time that it returns why it ended, until this task is cancelled or `runs` returns nil. `ended` gets the reason, and the time
--- until the next call. If it ends again and again for one reason, `ended` gets that once.
function Served.again(runs: function(): string?, ended: function(why: string, rest: integer))
  local rest, last = SOON, ""
  repeat
    local began = Clock.monotonic_ns()
    local why = runs()
    if why == nil then return end
    if Clock.monotonic_ns() - began > LONG then rest, last = SOON, "" end
    if why ~= last then ended(why, rest) end
    last = why
    local now = rest
    rest = math.min(rest * 2, LATE)
  until Clock.sleep(now) == nil
end

--- Starts all services that run here, and keeps them running. Returns the tasks that do that. If `later` is set, those that the page does not need from the
--- start wait for [`Served.LATER`]. `ended` gets the end of each: the folder of its files, or several, the reason, and the time until the next start.
function Served.start(later: boolean, ended: function(at: string, why: string, rest: integer)): {Poll.Task}
  local tasks: mut {Poll.Task} = {}
  local words: mut {string} = { if later then "later" else "now" end }
  local folders: mut {string} = {}
  for _, one in ipairs(Served.here()) do
    local file = "services/" .. one.name .. ".tl"
    if Own.path(file) == Own.CAME .. "/" .. file then
      words[#words + 1] = one.name
      folders[#folders + 1] = one.at
      continue
    end
    tasks[#tasks + 1] = Poll.spawn(function()
      if later and one.soon ~= true and Clock.sleep(Served.LATER) == nil then return end
      Served.again(function(): string? return run(one.name, {}, function(_: string) end) end, function(why: string, rest: integer)
        ended(one.at, why, rest)
      end)
    end)
  end
  if #folders == 0 then return tasks end
  tasks[#tasks + 1] = Poll.spawn(function()
    Served.again(function(): string?
      return run("all", words, function(line: string)
        local one, _ = Shape.decode_into(line, ENDED)
        if one ~= nil then ended(one.at, one.why, one.rest) end
      end)
    end, function(why: string, rest: integer) ended(table.concat(folders, ", "), why, rest) end)
  end)
  return tasks
end

return Served
