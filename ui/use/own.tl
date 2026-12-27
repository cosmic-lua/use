--- What the person can configure: files in the home folder, each a copy of one that came with this until the person changes it.

local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Settings = require("cosmic.settings")

local HOME <const> = Env.get("HOME") or "/home"
local HERE <const> = Fs.dirname(arg[0] or "/use/windows.tl")
--- The copies as they were made, which say whether the person changed one.
local MADE <const> = HOME .. "/.made"
local NAMES <const>: {string} = { "home.md", "style.css", "commands.sh", "settings", "agent.md", "plumb.tl", "themes/acme.css", "themes/night.css" }

local record Own
  --- The keys of the agents.
  KEYS: string
end

Own.KEYS = HOME .. "/keys.json"

--- Where the file `name` is: the person's own, or the one that came with this where they removed theirs.
function Own.path(name: string): string
  local own = HOME .. "/" .. name
  return if Fs.stat(own) ~= nil then own else HERE .. "/" .. name end
end

--- What the file `name` holds.
function Own.text(name: string): string
  local text, _ = Fs.read(Own.path(name))
  return text or ""
end

--- The value that the person's `settings` give to `name` of `whose`, or "".
function Own.setting(whose: string, name: string): string
  return Settings.kept(Own.text("settings"), whose, name) or ""
end

--- Writes a value into `settings`.
function Own.set(whose: string, name: string, value: string): (true) | (nil, Failure)
  return Fs.write(HOME .. "/settings", Settings.keep(Own.text("settings"), whose, name, value))
end

--- Puts each file in the home folder that is not there. One that the person never changed becomes the present one.
function Own.begin(): (true) | (nil, Failure)
  for _, name in ipairs(NAMES) do
    local first, unread = Fs.read(HERE .. "/" .. name)
    if first == nil then return nil, unread end
    local mine, _ = Fs.read(HOME .. "/" .. name)
    local made, _ = Fs.read(MADE .. "/" .. name)
    if mine == nil or (mine == made and mine ~= first) then
      for _, path in ipairs({ HOME .. "/" .. name, MADE .. "/" .. name }) do
        local folder, unmade = Fs.mkdirs(Fs.dirname(path))
        if folder == nil then return nil, unmade end
        local ok, unwritten = Fs.write(path, first)
        if ok == nil then return nil, unwritten end
      end
    end
  end
  -- Where the keys and the model were until 2026-12-27.
  local before = HOME .. "/.config/cosmic"
  if Fs.stat(Own.KEYS) == nil and Fs.stat(before .. "/agent-keys.json") ~= nil then
    local ok, why = Fs.rename(before .. "/agent-keys.json", Own.KEYS)
    if ok == nil then return nil, why end
  end
  local old, _ = Fs.read(before .. "/settings")
  local model = if old ~= nil then Settings.kept(old, "agent", "model") else nil end
  if model ~= nil then
    local ok, why = Own.set("agent", "model", model)
    if ok == nil then return nil, why end
    return Fs.remove(before .. "/settings")
  end
  return true
end

return Own
