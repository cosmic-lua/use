--- Serves the conversations with agents as files ([`cosmic.agent.files`]), which boot.tl puts at /mnt/agent for all programs. This is for the trial branch alone: which
--- program does this in the end is open.
---
--- Each socket of the computer (`cosmic machine --page --socket`) is an agent service here, at /n/NAME, but for `computer`. Its first use mounts it, so one
--- that starts later is found too.

local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.files")
local Machine = require("cosmic.machine")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Sessions = require("cosmic.agent.sessions")

Poll.run(function()
  local mounts: mut {string: Directory.Served} = {}
  -- A new name, because the program refuses a database of an older version.
  local agents <close> = assert(Files.open({
    db = assert(Sessions.open((Env.get("DISK") or "/disk") .. "/agents-14.db")),
    cwd = Own.HOME,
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
  local served <close> = assert(Directory.listen(Net.tcp("127.0.0.1", 564), agents.at))
  while not served.closed do
    local _, _ = Clock.sleep(Clock.seconds(3600))
  end
end)
