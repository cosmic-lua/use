--- What the word after `Agent`, `Claude` or `Served` says: a conversation of /mnt/agent, or an agent service of the computer. This is for the trial branch alone.

local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Machine = require("cosmic.machine")
local sys = require("cosmic.sys")

local record Talks
end

--- Returns the agent service of the conversation `id`, "" if it has none yet, or nil if there is no such conversation.
function Talks.of(id: string): string?
  -- Each id has a digit, and `new/ctl` begins one.
  if id:find("^%w*%d%w*$") == nil then return nil end
  local path = "/mnt/agent/" .. id .. "/ctl"
  local ctl, why = Fs.read(path)
  -- Just after a start of the page, nothing answers there yet.
  for _ = 1, 25 do
    if ctl ~= nil or why.errno == sys.ENOENT or why.errno == sys.ENOTDIR or Clock.sleep(Clock.ms(200)) == nil then
      break
    end
    ctl, why = Fs.read(path)
  end
  if ctl == nil then return nil end
  return ("\n" .. ctl):match("\nmodel ([^/\n]+)") or ""
end

--- Returns whether the computer has the agent service `name`, and /mnt/agent is there to use it.
function Talks.offers(name: string): boolean
  return name ~= "computer" and Fs.stat("/mnt/agent/index") ~= nil and Machine.sockets()[name] ~= nil
end

return Talks
