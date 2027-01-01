--- The files of the home folder as they were on earlier days, at /n/dump ([`cosmic.volume.srv`]). `cosmic machine` serves them, as only it has the disk. The
--- `README` there lists the files. The program of the windows makes a snapshot each day, and the service of the marks makes one when a text gets a mark that
--- the newest snapshot does not have as it is. No snapshot has the files in ~/.cache.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Own = require("lib.own")
local sys = require("cosmic.sys")
local Time = require("cosmic.time")

local record Dumps
  --- The folder of the files.
  AT: string
end

Dumps.AT = "/n/dump"

--- The time between two looks at the date.
local LOOK <const> = Clock.seconds(600)

--- Makes a snapshot of `path`, or of today if it is empty, and returns where it is. Returns nil and a Failure if no disk keeps it.
local function new(path: string): (string) | (nil, Failure)
  -- The disk of another machine has other files.
  if Own.mounts(Dumps.AT) then
    return nil, Failure.new("the earlier texts are those of another machine", Dumps.AT)
  end
  local fd, why, errno = sys.open(Dumps.AT .. "/new", sys.O_RDWR)
  if fd == nil then return nil, Failure.of_errno(errno, why) end
  local sent, unsent, code = sys.write(fd, path .. "\n")
  local answer, unread, reason = sys.read(fd, 8192)
  local _, _ = sys.close(fd)
  if sent == nil then return nil, Failure.of_errno(code, unsent) end
  if answer == nil then return nil, Failure.of_errno(reason, unread) end
  return Dumps.AT .. "/" .. (answer:gsub("\n$", ""))
end

--- Keeps the file `path` as it is now, and returns the path where it stays. Returns nil and a Failure if no disk keeps it.
function Dumps.keep(path: string): (string) | (nil, Failure)
  if not Fs.within(path, Own.HOME) then
    return nil, Failure.new("no earlier texts of this file are kept", path)
  end
  return new(path)
end

--- Makes a snapshot on each day that has none, until this task is cancelled. A home folder that is not on a disk of cosmic, as in a test, has none.
function Dumps.daily()
  if Fs.stat(Dumps.AT) == nil then return end
  -- As that of the snapshots.
  local zone, _ = Time.local_zone()
  repeat
    local date = Time.format_date(Clock.now_ns(), zone or Time.UTC)
    local year, day = date:sub(1, 4), date:sub(6, 7) .. date:sub(9, 10)
    local taken = false
    local days, _ = Fs.list(Dumps.AT .. "/" .. year)
    for _, one in ipairs(days or {}) do
      taken = taken or one:sub(1, 4) == day
    end
    -- After a failure, such as on a full disk, the next look tries again.
    if not taken then local _, _ = new("") end
  until Clock.sleep(LOOK) == nil
end

return Dumps
