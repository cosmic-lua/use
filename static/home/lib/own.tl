--- The files in the home folder, which the person can change. The original of each file is in /use, or in the folder that CAME names in a test.

local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local String = require("cosmic.string")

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

--- Returns `line` without its comment, which starts with a `#` between spaces, so that `#ff0000` can be a value.
local function said(line: string): string
  local bare = (line .. " "):gsub("%s#%s.*$", "")
  return String.trim(bare)
end

--- Returns the thing, the name and the value of a line of `settings.txt`, or three empty strings if the line holds no setting.
local function parts(line: string): (string, string, string)
  local whose, name, value = said(line):match("^([^#:%s][^:]-)%s*:%s*([^%s#]%S*)%s*(.*)$")
  if whose == nil or name == nil or value == nil then return "", "", "" end
  return whose, name, value
end

--- Returns the value that `text`, in the form of `settings.txt`, gives to `name` for `whose`, or nil if it gives none. The last line counts.
function Own.kept(text: string, whose: string, name: string): string?
  local found: string? = nil
  for line in String.lines(text) do
    local its, set, value = parts(line)
    if its == whose and set == name then found = value end
  end
  return found
end

--- Returns the value of `name` for `whose` in the person's `settings.txt`, or "" if it is not set.
function Own.setting(whose: string, name: string): string
  return Own.kept(Own.text("settings.txt"), whose, name) or ""
end

--- Writes a value to `settings.txt`, in the place of the first line that sets it. A comment on that line stays, and later lines that set it are removed.
--- Returns nil and a Failure if the file cannot be written.
function Own.set(whose: string, name: string, value: string): (true) | (nil, Failure)
  -- The value must stay on its line, and no part of it may read as a comment.
  local plain = " " .. value:gsub("%c+", " ") .. " "
  while plain:find("%s#%s") ~= nil do
    plain = plain:gsub("%s#%s", " ")
  end
  local wanted: string? = whose .. ": " .. name .. " " .. String.trim(plain)
  local lines: mut {string} = {}
  for line in String.lines(Own.text("settings.txt")) do
    local its, set = parts(line)
    if its ~= whose or set ~= name then
      lines[#lines + 1] = line
    elseif wanted ~= nil then
      lines[#lines + 1] = wanted .. ((line .. " "):match("(%s+#%s.-)%s*$") or "")
      wanted = nil
    end
  end
  if lines[#lines] == "" then lines[#lines] = nil end
  if wanted ~= nil then lines[#lines + 1] = wanted end
  return Fs.write(Own.HOME .. "/settings.txt", table.concat(lines, "\n") .. "\n")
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
