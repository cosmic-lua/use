--- Serves the conversations with agents as files ([`cosmic.agent.srv`]), at /mnt/agent for all programs (lib/served.tl). The app Agent shows one in a window.
---
--- A model such as `opus` answers by the API of its company with the person's key ([`Talks.backend`]), which this program asks. For the tools of an
--- agent (lib/loops.tl), it starts services/agent.tl with the id of the conversation. That program stays as long as the window does, because its
--- start takes longer than most actions. A service of the computer (`cosmic machine --page --service NAME`), at /n/NAME, can be an agent service too.

local type Agent = require("cosmic.agent")
local Apps = require("lib.apps")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.srv")
local Fs = require("cosmic.fs")
local Loops = require("lib.loops")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
local Sessions = require("cosmic.agent.sessions")
local sys = require("cosmic.sys")
local type Sqlite = require("cosmic.sqlite")
local Stream = require("cosmic.stream")
local Talks = require("lib.talks")
local Win = require("lib.win")

local record Agents
end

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

--- Gives the tools to the conversation `talk` by a program of its own, until it is needed no more. That program has the mounts of this one and those of the window
--- that shows the conversation. It does not run without the latter, because the agent would use other files than the person wants.
local function loop(talk: string): (true) | (nil, Failure)
  local cosmic <const> = assert(Proc.executable())
  local place = Talks.place(talk)
  local env = Env.all()
  env["winid"], env["BINDS"] = place.window, place.binds
  local argv: mut {string} = { cosmic, Own.CAME .. "/services/agent.tl", talk, place.folder }
  local binds = Apps.bound(place.binds)
  if binds ~= "" then
    argv = { cosmic, "sh", "-c", "{ " .. binds .. "; } || exit; exec \"$@\"", "sh", table.unpack(argv) }
  end
  local ran, why = Child.run(argv, { cwd = Own.CAME, env = env, stdin = "null", stdout = "null", stderr = "capture", capture_limit = 4096, timeout_ns = Child.FOREVER })
  if ran == nil then return nil, why end
  local status = Child.shell_status(ran)
  if status ~= 0 then return nil, Failure.new((ran.stderr or "") .. "exit " .. tostring(status)) end
  return true
end

--- Calls `leave` once the programs of the conversation `talk` belong to no window, or to another one than this program ([`Talks.place`]).
--- `folder` is the folder of its window.
local function stays(talk: string, folder: string, leave: function())
  if Win.own == "" then
    leave()
    return
  end
  local function look()
    local now = Talks.place(talk)
    if now.window ~= Win.own or now.folder ~= folder or now.binds ~= (Env.get("BINDS") or "") then
      leave()
    end
  end
  Poll.spawn(function()
    local each = Win.every()
    look()
    for event in each do
      if event["id"] == Win.own and (event["op"] == "del" or event["op"] == "state") then
        look()
      end
    end
  end)
  Poll.spawn(function()
    local event = assert(Stream.open(Talks.AT .. "/" .. talk .. "/event"))
    look()
    for line in Stream.lines(event, 1 << 20):each() do
      if line:find('"files/window"', 1, true) ~= nil then look() end
    end
  end)
end

--- Returns the folder with the files of the agent service `name`.
local function service(name: string): (string) | (nil, Failure)
  local folder <const> = "/n/" .. name
  if Fs.stat(folder) == nil then
    return nil, Failure.new("there is no agent service " .. name .. " at this machine: start one on the computer, and open the page of `cosmic machine --page 8100 --service " .. name .. "`")
  end
  return folder
end

--- Returns how to ask the model `model` for the conversation `talk`, which works in the folder `dir`.
local function api(talk: string, model: string, dir: string): (Agent.Options) | (nil, Failure)
  local on, why = Talks.backend(if model:find("/", 1, true) ~= nil then "openrouter" else Talks.company(model) or "" end, model)
  if on == nil then return nil, why end
  return { provider = on.provider, model = on.model, sign = on.sign, base_url = on.base_url, cwd = dir, tools = Loops.tools(), modules = Loops.MODULES, system = Loops.told(talk), where = Loops.place(talk, dir) }
end

--- Gives the agent of the conversation `id` its tools, until they are needed no more, in `folder`, the one of the window that shows it. Then this program ends.
function Agents.hold(id: string, folder: string)
  -- The modules are in /use, where this program starts. The names that an agent gives are relative to its folder.
  -- The folder of the window can be gone.
  local there, _ = sys.chdir(folder)
  local dir = if there then folder else Own.HOME end
  if dir ~= folder then assert(sys.chdir(dir)) end
  Poll.run(function()
    assert(Loops.hold(id, dir, function(leave: function()) stays(id, folder, leave) end))
    Proc.exit(0)
  end)
end

--- Serves the conversations as the service `agent` until a signal comes ([`Service.run`]).
function Agents.run(): (true) | (nil, Failure)
  local agents: Files.Set? = nil
  return Service.run("agent", function(): (Service.At) | (nil, Failure)
    local db, unopened = database()
    if db == nil then return nil, unopened end
    local set, why = Files.open({ db = db, cwd = Own.HOME, loop = loop, api = api, service = service })
    if set == nil then return nil, why end
    agents = set
    return set.at
  end, function()
    if agents ~= nil then agents!.ends() end
  end)
end

return Agents
