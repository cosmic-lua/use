--- The files in the home folder, which the person can change. The original of each file is in /use, or in the folder that CAME names in a test.

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local String = require("cosmic.string")
local Watch = require("cosmic.watch")

local record Own
  HOME: string
  CAME: string
  --- The files of the service that keeps the person's keys (`cosmic docs cosmic.factotum.srv`), or "" if this host has none.
  --- TODO: remove [`Own.KEYS`] once the apps for the Mac and the iPhone have them too.
  FACTOTUM: string
  --- The file with the keys of the agents, by company, if there is no [`Own.FACTOTUM`]. It holds only names, `key:HOST`. A program sends the name to HOST, and
  --- the host of the machine replaces it with the key.
  KEYS: string
  --- The host of each company, and a pattern for the start of its keys.
  HOSTS: {string: string}
  BEGINS: {string: string}
end

Own.HOME = Env.get("HOME") or "/home"
Own.CAME = Env.get("CAME") or "/use"
Own.FACTOTUM = if (" " .. (Env.get("ABLE") or "") .. " "):find(" Keys ", 1, true) ~= nil then "/mnt/factotum" else "" end
Own.KEYS = Own.HOME .. "/keys.json"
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
function Own.keys(): (mut {string: string}) | (nil, Failure)
  local out: mut {string: string} = {}
  if Own.FACTOTUM ~= "" then
    local hosts, unlisted = Own.hosts()
    if hosts == nil then return nil, unlisted end
    for company, host in pairs(Own.HOSTS) do
      for _, one in ipairs(hosts) do
        if one == host then out[company] = "key:" .. host end
      end
    end
    return out
  end
  local status, why = Fs.status(Own.KEYS)
  if status == nil then return nil, why end
  if not status.exists then return out end
  local text, unread = Fs.read(Own.KEYS)
  if text == nil then return nil, unread end
  local held, bad = Json.decode_object(text)
  if held == nil then return nil, Failure.within(bad, Own.KEYS) end
  for company, key in pairs(held) do
    if key is string and key ~= "" then out[company] = key end
  end
  return out
end

--- Writes `key` for `company` to [`Own.KEYS`], or removes what is there if `key` is nil. This is only for a host without [`Own.FACTOTUM`]. Returns nil
--- and why if the file cannot be changed.
function Own.keep(company: string, key?: string): (true) | (nil, Failure)
  local keys, why = Own.keys()
  if keys == nil then return nil, why end
  if key ~= nil then keys[company] = key else keys[company] = nil end
  local rows: mut {string: Json.Value} = {}
  for its, held in pairs(keys) do
    rows[its] = held
  end
  local text, bad = Json.encode(rows)
  if text == nil then return nil, bad end
  return Fs.save(Own.KEYS, text .. "\n", 0x180)
end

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

--- Returns the source of the app `name`, with that of each module in lib/ and in an app that it requires.
function Own.source(name: string): string
  local all: mut {string} = { Own.text("apps/" .. name .. "/main.tl") }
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
  return table.concat(all, "\0")
end

--- Returns the path of the program of the app `name`.
function Own.app(name: string): string
  return Own.path("apps/" .. name .. "/main.tl")
end

--- Returns the folder where the program `app` ([`Own.app`]) starts: the home folder, or CAME for an original. cosmic finds the modules of a program, such
--- as [`lib.win`], from the folder where the program starts. It reads only those that the program requires, so an error in one app does not affect
--- another.
function Own.base(app: string): string
  return Fs.dirname(Fs.dirname(Fs.dirname(app)))
end

--- Returns true if there is an app with that name.
function Own.has(name: string): boolean
  return name:find("^[%a_][%w_-]*$") ~= nil and Fs.stat(Own.path("apps/" .. name .. "/main.tl")) ~= nil
end

--- Returns true if the person has their own version of the app `name`.
function Own.mine(name: string): boolean
  local path = Own.path("apps/" .. name .. "/main.tl")
  if not Own.has(name) or String.starts_with(path, Own.CAME .. "/") then return false end
  local folder = "/apps/" .. name
  local names, _ = Fs.list(Own.HOME .. folder)
  for _, file in ipairs(names or {}) do
    local came, _ = Fs.read(Own.CAME .. folder .. "/" .. file)
    local its, _ = Fs.read(Own.HOME .. folder .. "/" .. file)
    if its ~= nil and its ~= came then return true end
  end
  return false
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
  local source = Own.text("apps/" .. name .. "/main.tl")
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

--- Returns the shell functions that precede each line: one for each app. An app starts in the home folder ([`Own.app`]) and gets the original folder in
--- FROM (lib/win.tl). Scripts get the same functions.
function Own.commands(): string
  local out: mut {string} = {}
  for _, name in ipairs(Own.apps()) do
    local program = Own.app(name)
    out[#out + 1] = name .. '() { (cd ' .. Own.base(program) .. ' && FROM="$OLDPWD" cosmic ' .. program .. ' "$@"); }\n'
  end
  out[#out + 1] = 'sh() { case "$1" in -*|"") cosmic sh "$@" ;; */*) cosmic sh -c "$COMMANDS . \\"\\$0\\"" "$@" ;; *) cosmic sh -c "$COMMANDS . \\"./\\$0\\"" "$@" ;; esac; }\n'
  return table.concat(out)
end

return Own
