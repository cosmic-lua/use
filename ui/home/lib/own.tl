--- What the person can change: the files in the home folder. Each came with the page, and lies in /use as it came.

local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Settings = require("cosmic.settings")

local record Own
  HOME: string
  CAME: string
  --- The keys of the agents, by company: of each only the name `key:HOST`, which a program can send to HOST, and the browser puts the key in its place (keys.mjs).
  KEYS: string
  --- The host of each company, and how its keys begin.
  HOSTS: {string: string}
  BEGINS: {string: string}
end

Own.HOME = Env.get("HOME") or "/home"
Own.CAME = "/use"
Own.KEYS = Own.HOME .. "/keys.json"
Own.HOSTS = { anthropic = "api.anthropic.com", gemini = "generativelanguage.googleapis.com", openai = "api.openai.com", openrouter = "openrouter.ai" }
Own.BEGINS = { anthropic = "sk-ant-", gemini = "(AIza|AQ\\.)", openai = "sk-(?!ant-|or-)", openrouter = "sk-or-" }

--- Where the file `name` is: the person's own, or the one that came where they removed theirs, and with `PLAIN=1`.
function Own.path(name: string): string
  local mine = Own.HOME .. "/" .. name
  return if Env.get("PLAIN") ~= "1" and Fs.stat(mine) ~= nil then mine else Own.CAME .. "/" .. name end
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
  return Fs.write(Own.HOME .. "/settings", Settings.keep(Own.text("settings"), whose, name, value))
end

--- The folder of the app `name`, whose program is `main.tl` there.
function Own.app(name: string): string
  return Fs.dirname(Own.path("apps/" .. name .. "/main.tl"))
end

--- Gives the app in `folder` the shared modules, as `lib` there. So a fault in one app is not one of another.
function Own.link(folder: string)
  if Fs.lstat(folder .. "/lib") == nil then
    local _, _ = Fs.symlink("../../lib", folder .. "/lib")
  end
end

--- The names of all apps.
function Own.apps(): {string}
  local out: mut {string} = {}
  local seen: mut {string: boolean} = {}
  for _, root in ipairs({ Own.HOME, Own.CAME }) do
    local names, _ = Fs.list(root .. "/apps")
    for _, name in ipairs(names or {}) do
      if seen[name] ~= true and name:find("^[%a_][%w_-]*$") ~= nil and Fs.stat(root .. "/apps/" .. name .. "/main.tl") ~= nil then
        seen[name] = true
        out[#out + 1] = name
      end
    end
  end
  return out
end

return Own
