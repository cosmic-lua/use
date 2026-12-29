--- The files in the home folder, which the person can change. The original of each file is in /use, or in the folder that CAME names in a test.

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Watch = require("cosmic.watch")

local record Own
  HOME: string
  CAME: string
  --- The file with the keys of the agents, by company. It holds only names, `key:HOST`. A program sends the name to HOST, and the browser replaces it
  --- with the key (keys.mjs).
  KEYS: string
  --- The host of each company, and a pattern for the start of its keys.
  HOSTS: {string: string}
  BEGINS: {string: string}
end

Own.HOME = Env.get("HOME") or "/home"
Own.CAME = Env.get("CAME") or "/use"
Own.KEYS = Own.HOME .. "/keys.json"
Own.HOSTS = { anthropic = "api.anthropic.com", gemini = "generativelanguage.googleapis.com", openai = "api.openai.com", openrouter = "openrouter.ai" }
Own.BEGINS = { anthropic = "sk-ant-", gemini = "(AIza|AQ\\.)", openai = "sk-(?!ant-|or-)", openrouter = "sk-or-" }

--- Returns the path of the file `name`: the person's version, or the original if the person deleted theirs or `PLAIN=1` is set.
function Own.path(name: string): string
  local mine = Own.HOME .. "/" .. name
  return if Env.get("PLAIN") ~= "1" and Fs.stat(mine) ~= nil then mine else Own.CAME .. "/" .. name end
end

--- Returns the contents of the file `name`.
function Own.text(name: string): string
  local text, _ = Fs.read(Own.path(name))
  return text or ""
end

--- Calls `look` now, and again after each change of the files or folders `names` in the home folder, until this task is cancelled. Where the system
--- cannot watch a file, it calls `look` each 300 ms.
function Own.follow(names: {string}, look: function())
  local paths: mut {string} = {}
  for i, name in ipairs(names) do
    paths[i] = Own.HOME .. "/" .. name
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

--- Returns the source of the app `name`, with that of each module in lib/ that it requires.
function Own.source(name: string): string
  local all: mut {string} = { Own.text("apps/" .. name .. "/main.tl") }
  local seen: mut {string: boolean} = {}
  local at = 1
  while all[at] ~= nil do
    for module in assert(all[at]):gmatch('require%("lib%.([%w_]+)"%)') do
      if seen[module] ~= true then
        seen[module] = true
        all[#all + 1] = Own.text("lib/" .. module .. ".tl")
      end
    end
    at = at + 1
  end
  return table.concat(all, "\0")
end

--- Returns the folder of the app `name`, which contains its `main.tl`.
function Own.app(name: string): string
  return Fs.dirname(Own.path("apps/" .. name .. "/main.tl"))
end

--- Links the shared modules into the app in `folder` as `lib`. Each app is a separate project, so an error in one app does not affect another.
function Own.link(folder: string)
  if Fs.lstat(folder .. "/lib") == nil then
    local _, _ = Fs.symlink("../../lib", folder .. "/lib")
  end
end

--- Returns the names of all apps.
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
