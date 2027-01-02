--- The files that came with cosmic, in /use, and the person's own versions in the home folder.
---
--- Programs run from /use. The start of the machine puts the person's folders, such as ~/apps and ~/lib, before those of /use (the file `namespace`), so /use/apps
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

--- Returns where the files at `at` are from, such as `tcp://agent:564`, if another machine serves them: what this program had there when it started, or else
--- what a line of the file `namespace` mounts there (static/boot.tl). After `bind /n/NAME AT`, that is NAME. Returns nil if the service is one of this page.
function Own.mounted(at: string): string?
  -- The last one is the newest.
  local there: string? = nil
  local mounts, _ = Fs.read("/prog/self/ns")
  for line in (mounts or ""):gmatch("[^\n]+") do
    local one, _ = Json.decode_object(line)
    if one == nil or Json.string_of(one["path"]) ~= at then continue end
    there = Json.string_of(one["from"])
    -- What is at /n/NAME is the part NAME of the folder with all sockets.
    local part = Json.string_of(one["part"])
    if there ~= nil and String.ends_with(there, "/") and part ~= nil then there = there .. part end
  end
  if there ~= nil then
    if there:find("^%l+://") ~= nil then return there end
    local own, _ = Service.socket(Fs.basename(at))
    if there == own then return nil end
    if Fs.dirname(there) == Service.sockets() then
      return (Fs.basename(there):gsub("%.sock$", ""))
    end
  end
  if Env.get("PLAIN") == "1" then return nil end
  for line in Own.text("namespace"):gmatch("[^\n]+") do
    local from, path = line:match("^%s*mount%s+(%S+)%s+([^%s#]+)")
    if path == at then return from end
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

--- Returns true if there is an app with that name.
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

--- Returns true if the app `name` is a word: a command for the page or for the window where it runs ([`Win.word`], [`Win.acts`]). It shows no window of its own.
function Own.word(name: string): boolean
  if not Own.has(name) then return false end
  local text, _ = Fs.read(Own.app(name))
  local source = text or ""
  return (source:find("Win.word(", 1, true) ~= nil or source:find("Win.acts(", 1, true) ~= nil) and source:find("Win.own", 1, true) == nil
end

--- Returns the words of a line that only runs an app, without anything that a shell must read. Returns nil for another line. In the line of a `word`
--- of the tags, fewer signs are for the shell, because the name of a file can have the others, and `New *.md` lists files.
function Own.plain(line: string, word: boolean): {string}?
  if word then
    local _, quotes = line:gsub("'", "")
    if quotes > 1 or line:find('[;|<>$`"\\\n]') ~= nil or (line .. " "):find("&[&%s]") ~= nil then
      return nil
    end
  elseif line:find("[^%w%s_./:@%%+,=\128-\255-]") ~= nil or line:find("\n", 1, true) ~= nil then
    return nil
  end
  local all: mut {string} = {}
  for one in line:gmatch("%S+") do
    all[#all + 1] = one
  end
  local first = all[1]
  if first == nil or not Own.has(first) then return nil end
  return all
end

--- Returns the line `binds` of `bind`, `mount` and `unmount` without what an `unmount` in it has taken away, because the service of an old mount can be gone.
function Own.bound(binds: string): string
  local out: mut {string} = {}
  for line in (binds .. " && "):gmatch("(.-) && ") do
    local path = line:match("^unmount (.+)$")
    if path == nil then
      out[#out + 1] = line
      continue
    end
    local stays: mut {string} = {}
    local used = false
    for _, one in ipairs(out) do
      local words = String.split(one, " ")
      local at = if words[1] == "mount" or words[1] == "{" then words[3] else words[#words] end
      if at ~= path then
        stays[#stays + 1] = one
        used = used or one:find(path, 1, true) ~= nil
      elseif words[1] == "bind" and words[#words - 1] == path then
        used = true
      end
    end
    if used or #stays == #out then
      out[#out + 1] = line
    else
      -- What was there before these lines goes too.
      stays[#stays + 1] = "{ unmount " .. path .. " 2> /dev/null || :; }"
      out = stays
    end
  end
  return table.concat(out, " && ")
end

--- Returns the names of all apps.
function Own.apps(): {string}
  local out: mut {string} = {}
  local names, _ = Fs.list(Own.CAME .. "/apps")
  for _, name in ipairs(names or {}) do
    if Own.has(name) then out[#out + 1] = name end
  end
  return out
end

--- Adds the line of its words to BINDS. The third word of `mount` is a path at the server.
local BOUND <const> = 'bound() { local line="$1" count=0 one; shift; for one in "$@"; do ' ..
  'case "$one" in -*|/*|*://*|unix:/*) ;; unix:*) one="unix:$PWD/${one#unix:}" ;; *) if [ $count -lt 2 ]; then one="$PWD/$one"; fi ;; esac; ' ..
  'case "$one" in -*) ;; *) count=$((count + 1)) ;; esac; line="$line $(printf %q "$one")"; done; export BINDS="${BINDS:+$BINDS && }$line"; }\n'

--- Returns the shell functions that precede each line: one for each app. An app starts in /use ([`Own.app`]) and gets the original folder in
--- FROM (lib/win.tl). Scripts get the same functions. `bind`, `mount` and `unmount` also keep their line in BINDS, with whole paths, so that a window that
--- a program opens has the same files at the same places ([`Win.start`]).
function Own.commands(): string
  local out: mut {string} = {}
  for _, name in ipairs(Own.apps()) do
    out[#out + 1] = name .. '() { (cd ' .. Own.CAME .. ' && FROM="$OLDPWD" cosmic ' .. Own.app(name) .. ' "$@"); }\n'
  end
  out[#out + 1] = 'sh() { case "$1" in -*|"") cosmic sh "$@" ;; */*) cosmic sh -c "$COMMANDS . \\"\\$0\\"" "$@" ;; *) cosmic sh -c "$COMMANDS . \\"./\\$0\\"" "$@" ;; esac; }\n'
  out[#out + 1] = BOUND
  for _, name in ipairs({ "bind", "mount", "unmount" }) do
    out[#out + 1] = name .. "() { command " .. name .. ' "$@" && bound ' .. name .. ' "$@"; }\n'
  end
  return table.concat(out)
end

return Own
