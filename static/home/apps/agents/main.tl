--- Serves the conversations with agents as files ([`cosmic.agent.files`]), which boot.tl puts at /mnt/agent for all programs. The app Agent shows one in a
--- window.
---
---     agents [ID]
---
--- The window that shows a conversation runs its agent (lib/loops.tl). If there is none, this program starts itself again with the id for that. Each socket of the computer (`cosmic machine
--- --page --socket`) is an agent service, at /n/NAME, but for `computer`. Its first use mounts it, so one that starts later is found too.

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

--- Opens the database of `cosmic agent`. One that this version cannot read goes to another name, so that the agents can work.
local function database(): Sqlite.Handle
  local path = Loops.DB
  local db, why = Sessions.open(path)
  if db ~= nil then return db end
  -- Any other failure, such as a full disk, is not one of the file.
  local said = tostring(why)
  local unread = false
  for _, words in ipairs({ "an older cosmic made", "a newer one, made it", "not a database", "malformed" }) do
    unread = unread or said:find(words, 1, true) ~= nil
  end
  assert(unread, said)
  local old = path .. ".old-" .. tostring(Clock.now_ns() // Clock.seconds(1))
  assert(Fs.stderr:write("agents: " .. said .. ". The file is now " .. old .. "\n"))
  assert(Fs.rename(path, old))
  for _, part in ipairs({ "-wal", "-shm" }) do
    local _, _ = Fs.rename(path .. part, old .. part)
  end
  return assert(Sessions.open(path))
end

local id <const> = arg[1]
if id ~= nil then
  Poll.run(function()
    local done, why = Loops.hold(id, Own.HOME, true)
    if done == nil then
      assert(Fs.stderr:write("agents: " .. tostring(why) .. "\n"))
      Proc.exit(1)
    end
  end)
  Proc.exit(0)
end

Poll.run(function()
  -- The program of the windows serves them at /mnt/acme only to the programs that it starts. This one started before it.
  assert(Directory.mount("/mnt/acme", Net.unix(assert(Service.socket("acme")))))
  assert(Directory.mount("/mnt/snarf", Net.unix(assert(Service.socket("snarf")))))
  assert(Directory.mount("/dev/snarf", Net.unix(assert(Service.socket("snarf-text")))))
  local mounts: mut {string: Directory.Served} = {}
  local agents <close> = assert(Files.open({
    db = database(),
    cwd = Own.HOME,
    loop = function(talk: string): (true) | (nil, Failure)
      -- The program gets the mounts of this one.
      local ran, why = Child.run({ assert(Proc.executable()), Own.app("agents"), talk }, { cwd = Own.HOME, stdin = "null", stdout = "null", stderr = "inherit", timeout_ns = Child.FOREVER })
      if ran == nil then return nil, why end
      local status = Child.shell_status(ran)
      if status ~= 0 then return nil, Failure.new("exit " .. tostring(status)) end
      return true
    end,
    service = function(name: string): (string) | (nil, Failure)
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
    end,
  }))
  local served <close> = assert(Directory.listen(Net.unix(assert(Service.socket("agent"))), agents.at, { stale = "replace" }))
  while not served.closed do
    local _, _ = Clock.sleep(Clock.seconds(3600))
  end
end)
