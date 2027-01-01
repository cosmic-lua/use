--- Serves the conversations with agents as files ([`cosmic.agent.files`]), at /mnt/agent for all programs (lib/served.tl).
---
--- Each socket of the computer (`cosmic machine --page --socket`) is an agent service, at /n/NAME, but for `computer`. Its first use mounts it, so one that
--- starts later is found too.

local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.files")
local Fs = require("cosmic.fs")
local Machine = require("cosmic.machine")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Service = require("cosmic.service")
local Sessions = require("cosmic.agent.sessions")

local agents: Files.Set? = nil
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

assert(Service.run("agent", function(): (Service.At) | (nil, Failure)
  local folder = assert(Fs.data_dir("cosmic")) .. "/agent"
  assert(Fs.mkdirs(folder))
  -- Not the database of the app Agent, which keeps the conversations of its windows itself.
  local db, unopened = Sessions.open(folder .. "/served.db")
  if db == nil then return nil, unopened end
  local set, why = Files.open({ db = db, cwd = Own.HOME, service = service })
  if set == nil then return nil, why end
  agents = set
  return set.at
end, function()
  if agents ~= nil then agents!.ends() end
end))
