--- The files that came with cosmic, in /use, and the person's own versions in the home folder.
---
--- Programs run from /use. The start of the machine puts the person's folders, such as ~/apps and ~/lib, before those of /use (the script `namespace`), so /use/apps
--- has the person's version of an app if there is one. A settings file, such as theme.tl, has its own version beside it in the home folder: [`Own.text`].

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Service = require("cosmic.service")
local Json = require("cosmic.json")
local String = require("cosmic.string")
local Watch = require("cosmic.watch")

local record Own
  HOME: string
  CAME: string
  --- The files of the service that keeps the person's keys (`cosmic docs cosmic.factotum.srv`). A program sends the name `key:HOST` to HOST, and the host of
  --- the machine replaces it with the key.
  FACTOTUM: string
  --- The host of each company, and a pattern for the start of its keys.
  HOSTS: {string: string}
  BEGINS: {string: string}
end

Own.HOME = Env.get("HOME") or "/machine"
Own.CAME = "/use"
Own.FACTOTUM = "/mnt/factotum"
Own.HOSTS = { anthropic = "api.anthropic.com", gemini = "generativelanguage.googleapis.com", openai = "api.openai.com", openrouter = "openrouter.ai" }
Own.BEGINS = { anthropic = "sk-ant-", gemini = "(AIza|AQ\\.)", openai = "sk-(?!ant-|or-)", openrouter = "sk-or-" }

--- Returns the hosts that have a key or a sign-in at [`Own.FACTOTUM`], in order. Returns nil and why if its list cannot be read.
function Own.hosts(): (mut {string}) | (nil, Failure)
  local text, why = Fs.read(Own.FACTOTUM .. "/ctl")
  if text == nil then return nil, why end
  local out: mut {string} = {}
  for line in text:gmatch("key (%b{})") do
    local one, bad = Json.decode_object(line)
    if one == nil then return nil, bad end
    local host = Json.string_of(one["host"])
    if host ~= nil then out[#out + 1] = host end
  end
  return out
end

--- Returns the names of the keys of the agents, `key:HOST`, by company. Returns nil and why if the list of them cannot be read.
function Own.keys(): ({string: string}) | (nil, Failure)
  local hosts, why = Own.hosts()
  if hosts == nil then return nil, why end
  local out: mut {string: string} = {}
  for company, host in pairs(Own.HOSTS) do
    for _, one in ipairs(hosts) do
      if one == host then out[company] = "key:" .. host end
    end
  end
  return out
end

--- Returns the path of the file `name`: the person's version, or the original if there is none or `PLAIN=1` is set.
function Own.path(name: string): string
  local mine = Own.HOME .. "/" .. name
  return if Env.get("PLAIN") ~= "1" and Fs.stat(mine) ~= nil then mine else Own.CAME .. "/" .. name end
end

--- Returns the contents of the file `name`.
function Own.text(name: string): string
  local text, _ = Fs.read(Own.path(name))
  return text or ""
end

--- Returns where the files at `at` are from, such as `tcp://agent:564`, if another machine serves them: what this program had there when it started, such
--- as by the script `namespace` (static/boot.tl). After `bind /n/NAME AT`, or for the socket NAME.sock, that is NAME.
--- Returns nil if the service is one of this page or of its machine (/dev/machine).
function Own.mounted(at: string): string?
  -- The last one is the newest.
  local there: string? = nil
  -- The folders with the sockets of the machine: /dev/machine, and what is mounted there.
  local machine: mut {string: boolean} = { ["/dev/machine"] = true }
  local mounts, _ = Fs.read("/prog/self/ns")
  for line in (mounts or ""):gmatch("[^\n]+") do
    local one, _ = Json.decode_object(line)
    if one == nil then continue end
    local path, from = Json.string_of(one["path"]), Json.string_of(one["from"])
    if path == "/dev/machine" and from ~= nil then machine[from] = true end
    if path ~= at then continue end
    there = from
    -- What is at /n/NAME is the part NAME of the folder with all sockets.
    local part = Json.string_of(one["part"])
    if there ~= nil and String.ends_with(there, "/") and part ~= nil then there = there .. part end
  end
  if there ~= nil then
    if there:find("^%l+://") ~= nil then return there end
    local own, _ = Service.socket(Fs.basename(at))
    if there == own or machine[Fs.dirname(there)] == true then return nil end
    return (Fs.basename(there):gsub("%.sock$", ""))
  end
  return nil
end

--- Returns whether [`Own.mounted`] has something at `at`.
function Own.mounts(at: string): boolean
  return Own.mounted(at) ~= nil
end

--- Calls `look` now, and again after each change of the files or folders `names`, until this task is cancelled. A name that is no full path is one in
--- the home folder. Where the system cannot watch a file, it calls `look` each 300 ms.
function Own.follow(names: {string}, look: function())
  local paths: mut {string} = {}
  for i, name in ipairs(names) do
    paths[i] = if String.starts_with(name, "/") then name else Own.HOME .. "/" .. name end
  end
  local watch, _ = Watch.open(paths)
  if watch == nil then
    repeat look() until Clock.sleep(Clock.ms(300)) == nil
    return
  end
  local held <close> = watch
  repeat
    look()
    -- A wait that fails for another reason than the end of this task can work the next time.
    local _, _ = held:wait()
    -- A program that writes a file with `>` makes it empty first.
  until Clock.sleep(Clock.ms(50)) == nil
end

--- Returns the contents of the file `name` as it came with cosmic.
function Own.original(name: string): string
  return assert(Fs.read(Own.CAME .. "/" .. name))
end

--- Returns `text`, a program, and the source of each module in lib/ and in an app that it requires, also by another one.
function Own.modules(text: string): mut {string}
  local all: mut {string} = { text }
  local seen: mut {string: boolean} = {}
  local at = 1
  while all[at] ~= nil do
    for module in assert(all[at]):gmatch('require%("([%w_.-]+)"%)') do
      if seen[module] ~= true and (String.starts_with(module, "lib.") or String.starts_with(module, "apps.")) then
        seen[module] = true
        all[#all + 1] = Own.text(module:gsub("%.", "/") .. ".tl")
      end
    end
    at = at + 1
  end
  return all
end

--- Returns the source of the app `name`, with that of each module in lib/ and in an app that it requires.
function Own.source(name: string): string
  return table.concat(Own.modules(Own.text("apps/" .. name .. "/main.tl")), "\0")
end

--- Returns the path of the program of the app `name`. It starts in [`Own.CAME`], because cosmic finds the modules of a program, such as [`lib.win`], from
--- the folder where the program starts. It reads only those that the program requires, so an error in one app does not affect another.
function Own.app(name: string): string
  return Own.CAME .. "/apps/" .. name .. "/main.tl"
end

--- Returns true if there is a file of an app with that name. A word of the tags has none ([`Apps.has`]).
function Own.has(name: string): boolean
  return name:find("^[%a_][%w_-]*$") ~= nil and Fs.stat(Own.app(name)) ~= nil
end

--- Returns true if the person has their own version of the app `name`.
function Own.mine(name: string): boolean
  return Own.has(name) and String.starts_with(Own.path("apps/" .. name .. "/main.tl"), Own.HOME .. "/")
end

--- Returns the names of the apps of which the person has an own version.
function Own.own(): {string}
  local out: mut {string} = {}
  local names, _ = Fs.list(Own.HOME .. "/apps")
  for _, name in ipairs(names or {}) do
    if Own.mine(name) then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

return Own
