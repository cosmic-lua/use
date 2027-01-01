--- Serves the conversations with agents as files ([`cosmic.agent.files`]), at /mnt/agent for all programs (lib/served.tl). The app Agent shows one in a window.
---
---     services/agent.tl [ID]
---
--- The window that shows a conversation runs its agent (lib/loops.tl). If there is none, this program starts itself again with the id for that. Each socket of
--- the computer (`cosmic machine --page --socket`) is an agent service, at /n/NAME, but for `computer`. Its first use mounts it, so one that starts later is
--- found too.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.files")
local Fs = require("cosmic.fs")
local Loops = require("lib.loops")
local Machine = require("cosmic.machine")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
local Sessions = require("cosmic.agent.sessions")
local type Sqlite = require("cosmic.sqlite")

--- Opens the database of `cosmic agent`. One that this version cannot read goes to another name, and this program then
--- ends: the person gets the reason, and the next start makes a new one.
local function database(): (Sqlite.Handle) | (nil, Failure)
  local path = Loops.DB
  local made, unmade = Fs.mkdirs(Fs.dirname(path))
  if made == nil then return nil, unmade end
  local db, why = Sessions.open(path)
  if db ~= nil then return db end
  -- Any other failure, such as a full disk, is not one of the file.
  local said = tostring(why)
  local unread = false
  for _, words in ipairs({ "an older cosmic made", "a newer one, made it", "not a database", "malformed" }) do
    unread = unread or said:find(words, 1, true) ~= nil
  end
  if not unread then return nil, why end
  local old = path .. ".old-" .. tostring(Clock.now_ns() // Clock.seconds(1))
  local moved, unmoved = Fs.rename(path, old)
  if moved == nil then return nil, unmoved end
  for _, part in ipairs({ "-wal", "-shm" }) do
    local _, _ = Fs.rename(path .. part, old .. part)
  end
  return nil, Failure.new(said .. ". The file is now " .. old)
end

--- Runs the agent of the conversation `talk` in a program of its own, which gets the mounts of this one, until it has answered.
local function loop(talk: string): (true) | (nil, Failure)
  local ran, why = Child.run({ assert(Proc.executable()), Own.CAME .. "/services/agent.tl", talk }, { cwd = Own.CAME, stdin = "null", stdout = "null", stderr = "capture", capture_limit = 4096, timeout_ns = Child.FOREVER })
  if ran == nil then return nil, why end
  local status = Child.shell_status(ran)
  if status ~= 0 then return nil, Failure.new((ran.stderr or "") .. "exit " .. tostring(status)) end
  return true
end

local mounts: mut {string: Directory.Served} = {}
--- Returns the folder with the files of the agent service `name`.
local function service(name: string): (string) | (nil, Failure)
  if mounts[name] == nil then
    local path = Machine.sockets()[name]
    if path == nil or name == "computer" then
      return nil, Failure.new("there is no agent service " .. name .. " at this machine: start one on the computer, and open the page of `cosmic machine --page`")
    end
    local mount, why = Directory.mount("/n/" .. name, Net.unix(path))
    if mount == nil then return nil, why end
    mounts[name] = mount
  end
  return "/n/" .. name
end

local id <const> = arg[1]
if id ~= nil then
  Poll.run(function() assert(Loops.hold(id, Own.HOME, true)) end)
  Proc.exit(0)
end

local agents: Files.Set? = nil
assert(Service.run("agent", function(): (Service.At) | (nil, Failure)
  local db, unopened = database()
  if db == nil then return nil, unopened end
  local set, why = Files.open({ db = db, cwd = Own.HOME, loop = loop, service = service })
  if set == nil then return nil, why end
  agents = set
  return set.at
end, function()
  if agents ~= nil then agents!.ends() end
end))
