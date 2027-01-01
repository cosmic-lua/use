--- The files of the home folder as they were on earlier days, at /n/dump ([`cosmic.volume.srv`]). The `README` there lists the files. The service makes a
--- snapshot each day, and one when a text gets a mark that the newest snapshot does not have as it is.

local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Own = require("lib.own")
local Service = require("cosmic.service")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Volume = require("cosmic.volume")

local record Dumps
  --- The folder of the files.
  AT: string
end

Dumps.AT = "/n/dump"

--- Returns what no snapshot has, by its path in the home folder: the history of the clipboard. A pasted password is deleted there after a day, and a
--- snapshot would keep it.
function Dumps.without(): {string}
  local out: mut {string} = {}
  local named, _ = Fs.data_dir("cosmic")
  -- A snapshot knows files by their paths without links.
  local real, _, _ = sys.realpath(named or "")
  local folder = real or named
  local top, _, _ = sys.realpath(Own.HOME)
  local home = if real ~= nil then top or Own.HOME else Own.HOME end
  if folder ~= nil and String.starts_with(folder, home .. "/") then
    for _, ending in ipairs({ "", "-journal", "-wal", "-shm" }) do
      out[#out + 1] = folder:sub(#home + 1) .. "/snarf.db" .. ending
    end
  end
  return out
end

local able: boolean? = nil
--- Returns whether the home folder is on a disk that can keep earlier texts.
function Dumps.able(): boolean
  local known = able
  if known == nil then
    local volume, _ = Volume.mounted(Own.HOME)
    known = volume ~= nil
    if volume ~= nil then local _, _ = volume:close() end
    able = known
  end
  return known
end

--- Keeps the file `path` as it is now, and returns the path where it stays. Returns nil and a Failure if no disk keeps it, or if the service does not run.
function Dumps.keep(path: string): (string) | (nil, Failure)
  -- Before the service listens, each try to connect would be an error in the console of a browser.
  local socket, unnamed = Service.socket("dump")
  if socket == nil then return nil, unnamed end
  if not Fs.within(path, Own.HOME) or Fs.stat(socket) == nil then
    return nil, Failure.new("no earlier texts of this file are kept", path)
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

return Dumps
