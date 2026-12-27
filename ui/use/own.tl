--- What the person can configure: files in the home folder, each a copy of one that came with this until the person changes it.

local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Keys = require("cosmic.agent.keys")
local Settings = require("cosmic.settings")

local HOME <const> = Env.get("HOME") or "/home"
local HERE <const> = Fs.dirname(arg[0] or "/use/windows.tl")
--- The copies as they were made, which say whether the person changed one.
local MADE <const> = HOME .. "/.made"
local NAMES <const>: {string} = { "home.md", "style.css", "commands.sh", "settings", "shortcuts", "agent.md", "plumb.tl", "themes/acme.css", "themes/night.css" }

local record Own
  --- The keys of the agents, by company: of each only the name `key:HOST`, which a program can send to HOST, and the browser puts the key in its place (vault.js).
  KEYS: string
  --- The host of each company, and how its keys begin.
  HOSTS: {string: string}
  BEGINS: {string: string}
end

Own.KEYS = HOME .. "/keys.json"
Own.HOSTS = { anthropic = "api.anthropic.com", gemini = "generativelanguage.googleapis.com", openai = "api.openai.com", openrouter = "openrouter.ai" }
Own.BEGINS = { anthropic = "sk-ant-", gemini = "(AIza|AQ\\.)", openai = "sk-(?!ant-|or-)", openrouter = "sk-or-" }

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

--- Has `keep` take each key itself out of keys.json, where the name of the key then is.
local function keys_out(keep: function(host: string, key: string)): (true) | (nil, Failure)
  local keys, why = Keys.read(Own.KEYS)
  if keys == nil then return nil, why end
  for company, key in pairs(keys) do
    local host = Own.HOSTS[company]
    if host ~= nil and key ~= "key:" .. host then
      keep(host, key)
      local ok, unkept = Keys.keep(Own.KEYS, company, "key:" .. host)
      if ok == nil then return nil, unkept end
    end
  end
  return true
end

--- Puts each file in the home folder that is not there. One that the person never changed becomes the present one. A key that is in a file goes to `keep`.
function Own.begin(keep: function(host: string, key: string)): (true) | (nil, Failure)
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
  local out, still = keys_out(keep)
  if out == nil then return nil, still end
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
