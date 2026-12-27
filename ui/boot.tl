--- Starts the machine of the page. It puts what came with the page (all in /use) into the home folder, where the person can change it, and then
--- becomes the program that holds the windows: the person's own, or with `PLAIN=1` the one that came.
---
--- A file that the person never changed becomes the present one. An app and `lib` are taken whole: where the person changed one file of it, all of it stays.

local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Keys = require("cosmic.agent.keys")
local Own = require("lib.own")
local Proc = require("cosmic.proc")
local Settings = require("cosmic.settings")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

local HOME <const>, CAME <const> = Own.HOME, Own.CAME
--- The copies as they were made, which say whether the person changed one.
local MADE <const> = HOME .. "/.made"

local function text_of(path: string): string?
  local text, _ = Fs.read(path)
  return text
end

local function put(path: string, text: string)
  assert(Fs.mkdirs(Fs.dirname(path)))
  assert(Fs.write(path, text))
end

--- What is taken whole with the file `name`.
local function whole(name: string): string
  return name:match("^apps/[^/]+") or name:match("^lib/") or name
end

local function files()
  -- The plumber was a file of its own for an hour on 2026-12-27.
  local plumber = text_of(HOME .. "/plumb.tl")
  if plumber ~= nil and plumber ~= text_of(MADE .. "/plumb.tl") and Fs.stat(HOME .. "/apps/plumb/main.tl") == nil then
    put(HOME .. "/apps/plumb/main.tl", plumber)
    assert(Fs.remove(HOME .. "/plumb.tl"))
  end
  local names = assert(Fs.walk(CAME, { skip = function(entry: string): boolean
    return entry == "boot.tl"
  end }))
  local came: mut {string: boolean} = {}
  local changed: mut {string: boolean} = {}
  for _, name in ipairs(names) do
    came[name] = true
    local mine = text_of(HOME .. "/" .. name)
    if mine ~= nil and mine ~= text_of(MADE .. "/" .. name) then changed[whole(name)] = true end
  end
  for _, name in ipairs(names) do
    if changed[whole(name)] ~= true then
      local first = assert(text_of(CAME .. "/" .. name))
      if text_of(HOME .. "/" .. name) ~= first then put(HOME .. "/" .. name, first) end
      if text_of(MADE .. "/" .. name) ~= first then put(MADE .. "/" .. name, first) end
    end
  end
  -- What came once and does not any more.
  local made, _ = Fs.walk(MADE)
  for _, name in ipairs(made or {}) do
    if came[name] ~= true then
      if text_of(HOME .. "/" .. name) == text_of(MADE .. "/" .. name) then
        assert(Fs.remove(HOME .. "/" .. name))
      end
      assert(Fs.remove(MADE .. "/" .. name))
    end
  end
end

--- Has the browser keep each key itself that is in keys.json, where the name of the key then is.
local function keys()
  -- Where the keys and the model were until 2026-12-27.
  local before = HOME .. "/.config/cosmic"
  if Fs.stat(Own.KEYS) == nil and Fs.stat(before .. "/agent-keys.json") ~= nil then
    assert(Fs.rename(before .. "/agent-keys.json", Own.KEYS))
  end
  local model = Settings.kept(text_of(before .. "/settings") or "", "agent", "model")
  if model ~= nil then
    assert(Own.set("agent", "model", model))
    assert(Fs.remove(before .. "/settings"))
  end
  if Fs.stat(Own.KEYS) ~= nil then assert(Fs.chmod(Own.KEYS, 0x180)) end
  for company, key in pairs(assert(Keys.read(Own.KEYS))) do
    local host = Own.HOSTS[company]
    if host ~= nil and not String.starts_with(key, "key:") then
      assert(Fs.stdout:write(assert(Json.encode({ keep = { host = host, key = key } })) .. "\n"))
      assert(Keys.keep(Own.KEYS, company, "key:" .. host))
    end
  end
end

files()
-- A fault in keys.json, which the person can write, is no reason not to start.
local fine, why = pcall(keys)
if not fine then assert(Fs.stderr:write("keys.json: " .. tostring(why) .. "\n")) end
local folder = Own.app("windows")
Own.link(folder)
assert(sys.chdir(folder))
error(tostring(Proc.exec({ assert(Proc.executable()), "main.tl" }, { env = Env.all() })))
