--- The commands of the page, which a person writes in a tag or in a shell: the apps in /use/apps, with those of the person, and the words of the tags (lib/words.tl).

local Fs = require("cosmic.fs")
local String = require("cosmic.string")
local Help = require("lib.help")
local Own = require("lib.own")
local Words = require("lib.words")

local record Apps
  has: function(name: string): boolean
  --- Returns the names of all of them, in order.
  all: function(): {string}
  --- Returns the program that runs the command `name`, and the words before those of the person.
  run: function(name: string): {string}
  --- Returns what `NAME --help` prints, or nil if an app says nothing.
  help: function(name: string): string?
  --- Returns true if the command only does something with the page or with the window where it runs ([`Win.acts`]). It shows no window of its own.
  quiet: function(name: string): boolean
  --- Returns the words of a line that only runs one of them, without anything that a shell must read. Returns nil for another line.
  plain: function(line: string): {string}?
  --- Returns the shell functions that precede each line: one for each of them. They start in /use ([`Own.app`]) and get the original folder in
  --- FROM (lib/win.tl). Scripts get the same functions. `bind`, `mount` and `unmount` also keep their line in BINDS, with whole paths, so that a window
  --- that a program opens has the same files at the same places ([`Win.start`]).
  functions: function(): string
  --- Returns the line `binds` of `bind`, `mount` and `unmount` without what an `unmount` in it has taken away, because the service of an old mount can be
  --- gone.
  bound: function(binds: string): string
end

--- Does a word of the tags. An app of the person can have the name `word` too, so this names the original.
local WORD <const> = Own.CAME .. "/original/apps/word/main.tl"

function Apps.has(name: string): boolean
  return Words.has(name) or Own.has(name)
end

function Apps.all(): {string}
  local out: mut {string} = {}
  for _, one in ipairs(Words.ALL) do
    if not Own.has(one.name) then out[#out + 1] = one.name end
  end
  local names, _ = Fs.list(Own.CAME .. "/apps")
  for _, name in ipairs(names or {}) do
    if Own.has(name) then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

function Apps.run(name: string): {string}
  return if Words.has(name) and not Own.has(name) then { WORD, name } else { Own.app(name) } end
end

function Apps.help(name: string): string?
  if not Own.has(name) then
    local word = Words.named(name)
    return if word ~= nil then (word.about or "") .. "\n" else nil end
  end
  local text, _ = Fs.read(Own.app(name))
  return Help.of(text or "")
end

function Apps.quiet(name: string): boolean
  if not Own.has(name) then return Words.has(name) end
  local text, _ = Fs.read(Own.app(name))
  local source = text or ""
  return source:find("Win.acts(", 1, true) ~= nil and source:find("Win.own", 1, true) == nil
end

function Apps.plain(line: string): {string}?
  -- In the line of a word, fewer signs are for the shell, because the name of a file can have the others, and `New *.md` lists files.
  if Words.has(line:match("^%S+") or "") then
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
  if first == nil or not Apps.has(first) then return nil end
  return all
end

function Apps.bound(binds: string): string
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
      local at = if words[1] == "mount" and words[2] == "-l" then words[4] elseif words[1] == "mount" or words[1] == "{" then words[3] else words[#words] end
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

--- Adds the line of its words to BINDS. The third word of `mount` is a path at the server.
local BOUND <const> = 'bound() { local line="$1" count=0 one; shift; for one in "$@"; do ' ..
  'case "$one" in -*|/*|*://*|unix:/*) ;; unix:*) one="unix:$PWD/${one#unix:}" ;; *) if [ $count -lt 2 ]; then one="$PWD/$one"; fi ;; esac; ' ..
  'case "$one" in -*) ;; *) count=$((count + 1)) ;; esac; line="$line $(printf %q "$one")"; done; export BINDS="${BINDS:+$BINDS && }$line"; }\n'

function Apps.functions(): string
  local out: mut {string} = {}
  for _, name in ipairs(Apps.all()) do
    out[#out + 1] = name .. '() { (cd ' .. Own.CAME .. ' && FROM="$OLDPWD" cosmic ' .. table.concat(Apps.run(name), " ") .. ' "$@"); }\n'
  end
  out[#out + 1] = 'sh() { case "$1" in -*|"") cosmic sh "$@" ;; */*) cosmic sh -c "$COMMANDS . \\"\\$0\\"" "$@" ;; *) cosmic sh -c "$COMMANDS . \\"./\\$0\\"" "$@" ;; esac; }\n'
  out[#out + 1] = BOUND
  for _, name in ipairs({ "bind", "mount", "unmount" }) do
    out[#out + 1] = name .. "() { command " .. name .. ' "$@" && bound ' .. name .. ' "$@"; }\n'
  end
  return table.concat(out)
end

return Apps
