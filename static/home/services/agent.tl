--- Serves the conversations with agents as files ([`cosmic.agent.srv`]), at /mnt/agent for all programs (lib/served.tl). The app Agent shows one in a window.
---
---     services/agent.tl [ID]
---
--- A model such as `opus` answers by the API of its company with the person's key ([`Talks.backend`]), which this program asks. The window that shows a
--- conversation gives the agent its tools (lib/loops.tl). If there is none, this program starts itself again with the id for that. A service of
--- the computer (`cosmic machine --page --service NAME`), at /n/NAME, can be an agent service too.

local type Agent = require("cosmic.agent")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.srv")
local Fs = require("cosmic.fs")
local Loops = require("lib.loops")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
local Sessions = require("cosmic.agent.sessions")
local type Sqlite = require("cosmic.sqlite")
local Talks = require("lib.talks")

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

--- Gives the tools to the conversation `talk` by a program of its own, which gets the mounts of this one, until it has answered.
local function loop(talk: string): (true) | (nil, Failure)
  local ran, why = Child.run({ assert(Proc.executable()), Own.CAME .. "/services/agent.tl", talk }, { cwd = Own.CAME, stdin = "null", stdout = "null", stderr = "capture", capture_limit = 4096, timeout_ns = Child.FOREVER })
  if ran == nil then return nil, why end
  local status = Child.shell_status(ran)
  if status ~= 0 then return nil, Failure.new((ran.stderr or "") .. "exit " .. tostring(status)) end
  return true
end

--- Returns the folder with the files of the agent service `name`.
local function service(name: string): (string) | (nil, Failure)
  local folder <const> = "/n/" .. name
  -- /n/agent is this program.
  if name == "agent" or Fs.stat(folder) == nil then
    return nil, Failure.new("there is no agent service " .. name .. " at this machine: start one on the computer, and open the page of `cosmic machine --page 8100 --service " .. name .. "`")
  end
  return folder
end

--- Returns how to ask the model `model` for the conversation `talk`, which works in the folder `dir`.
local function api(talk: string, model: string, dir: string): (Agent.Options) | (nil, Failure)
  local on, why = Talks.backend(if model:find("/", 1, true) ~= nil then "openrouter" else Talks.company(model) or "" end, model)
  if on == nil then return nil, why end
  return { provider = on.provider, model = on.model, sign = on.sign, base_url = on.base_url, cwd = dir, tools = Loops.tools(Talks.AT), modules = Loops.MODULES, system = Loops.told(talk), where = Loops.place(Talks.AT, talk, dir) }
end

local id <const> = arg[1]
if id ~= nil then
  Poll.run(function() assert(Loops.hold(Talks.AT, id, Own.HOME, true)) end)
  Proc.exit(0)
end

local agents: Files.Set? = nil
assert(Service.run("agent", function(): (Service.At) | (nil, Failure)
  local db, unopened = database()
  if db == nil then return nil, unopened end
  local set, why = Files.open({ db = db, cwd = Own.HOME, loop = loop, api = api, service = service })
  if set == nil then return nil, why end
  agents = set
  return set.at
end, function()
  if agents ~= nil then agents!.ends() end
end))
