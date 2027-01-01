--- The first program of the machine. It copies the files that came with the page (in /use) to the home folder, where the person can change them. It
--- then runs the program that holds the windows: the person's version, or the original with `PLAIN=1`.
---
--- A new version replaces each file that the person did not change. An app or `lib` is replaced as a whole: if the person changed one of its files,
--- none of them is replaced.
---
--- The host can set these variables. `DISK` is the folder with the disk of the machine, `/disk` in the page. `USE_FILES` is a folder with the files
--- that came with the host. Each start puts them in /use as they are there. In the page they are in /use from the start. `PLAIN`
--- is above. `PATH`, `XDG_CACHE_HOME` and `COSMIC_COMPILED` (site/builds.tl) are for this program too, so the host sets them. This program sets the others that
--- are the same in each host.
---
--- The words after the path of this program name what the host can do, such as `Lock Talk`. They are in the variable `ABLE` of all programs (lib/able.tl).

local Child = require("cosmic.child")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Keys = require("cosmic.agent.keys")
local Machine = require("cosmic.machine")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Volume = require("cosmic.volume")

local HOME <const>, CAME <const> = Own.HOME, Own.CAME
--- The copies as this program wrote them. A file that differs from its copy was changed by the person.
local MADE <const> = HOME .. "/.made"

--- The folder of the disk.
local DISK <const> = Env.get("DISK") or "/disk"
--- The home folder in the old storage, which worker.js mounts until its files are copied, and the file that marks the copy as complete.
local BEFORE <const>, CARRIED <const> = "/before", DISK .. "/carried"

--- Puts the files in the folder `from` at /use, as they are now.
local function lay(from: string)
  local volume = assert(Volume.open(DISK .. "/use.db"))
  assert(volume:mount(CAME))
  local names = assert(Fs.walk(from))
  local wanted: mut {string: boolean} = {}
  for _, name in ipairs(names) do
    wanted[name] = true
    local text = assert(Fs.read(from .. "/" .. name))
    local path = CAME .. "/" .. name
    if Fs.read(path) ~= text then
      assert(Fs.mkdirs(Fs.dirname(path)))
      assert(Fs.write(path, text))
    end
  end
  for _, name in ipairs(assert(Fs.walk(CAME))) do
    if wanted[name] ~= true then assert(Fs.remove(CAME .. "/" .. name)) end
  end
end

--- Copies the files of the old storage to the home folder, and keeps the originals. Nothing else runs on this disk before the copy is complete. If
--- the copy is interrupted, the next start repeats it.
local function carry()
  if Fs.stat(CARRIED) ~= nil then return end
  if Fs.stat(BEFORE) ~= nil then
    for _, name in ipairs(assert(Fs.list(HOME))) do
      assert(Fs.remove_tree(HOME .. "/" .. name))
    end
    for _, name in ipairs(assert(Fs.list(BEFORE))) do
      -- The cache is not copied, because programs build it again outside this disk.
      if name == ".cache" then continue end
      assert(Fs.copy_tree(BEFORE .. "/" .. name, HOME .. "/" .. name))
    end
  end
  assert(Fs.save(CARRIED, ""))
end

local function text_of(path: string): string?
  local text, _ = Fs.read(path)
  return text
end

local function put(path: string, text: string)
  assert(Fs.mkdirs(Fs.dirname(path)))
  assert(Fs.write(path, text))
end

--- Returns the group that is replaced together with the file `name`: its app, `lib`, or the file alone.
local function whole(name: string): string
  return name:match("^apps/[^/]+") or name:match("^lib/") or name
end

local function files()
  -- Older home folders hold the plumber as plumb.tl.
  local plumber = text_of(HOME .. "/plumb.tl")
  if plumber ~= nil and plumber ~= text_of(MADE .. "/plumb.tl") and Fs.stat(HOME .. "/apps/plumber/main.tl") == nil then
    put(HOME .. "/apps/plumber/main.tl", plumber)
    assert(Fs.remove(HOME .. "/plumb.tl"))
  end
  -- Older versions linked `lib` into the folder of each app.
  for _, root in ipairs({ HOME, CAME }) do
    local apps, _ = Fs.list(root .. "/apps")
    for _, name in ipairs(apps or {}) do
      local link = root .. "/apps/" .. name .. "/lib"
      if Fs.readlink(link) == "../../lib" then local _, _ = Fs.remove(link) end
    end
  end
  local names = assert(Fs.walk(CAME, { skip = function(entry: string): boolean
    return entry == "boot.tl"
  end }))
  local came: mut {string: boolean} = {}
  local changed: mut {string: boolean} = {}
  for _, name in ipairs(names) do
    came[name] = true
    local mine = text_of(HOME .. "/" .. name)
    -- A start that was interrupted can leave a file that came with the page and has no copy in MADE yet.
    if mine ~= nil and mine ~= text_of(MADE .. "/" .. name) and mine ~= text_of(CAME .. "/" .. name) then
      changed[whole(name)] = true
    end
  end
  -- Each file by itself takes twice as long at the first start of a page. A file in a group has its copy last: one that differs from its copy counts
  -- as changed by the person, but for one that came with the page. The groups are small, so that an interrupted start leaves few of those.
  for from = 1, #names, 32 do
    local home: mut {string: string} = {}
    local copies: mut {string: string} = {}
    for at = from, math.min(from + 31, #names) do
      local name = names[at]!
      if changed[whole(name)] ~= true then
        local first = assert(text_of(CAME .. "/" .. name))
        if text_of(HOME .. "/" .. name) ~= first then home[name] = first end
        if text_of(MADE .. "/" .. name) ~= first then copies[name] = first end
      end
    end
    assert(Volume.write_files(HOME, home))
    assert(Volume.write_files(MADE, copies))
  end
  -- Removes unchanged files that this version of the page does not have.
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

--- Moves each key in keys.json to the browser, and leaves the name of the key in its place.
local function keys()
  -- Older home folders hold the keys here.
  local before = HOME .. "/.config/cosmic"
  if Fs.stat(Own.KEYS) == nil and Fs.stat(before .. "/agent-keys.json") ~= nil then
    assert(Fs.rename(before .. "/agent-keys.json", Own.KEYS))
  end
  if Fs.stat(Own.KEYS) ~= nil then assert(Fs.chmod(Own.KEYS, 0x180)) end
  for company, key in pairs(assert(Keys.read(Own.KEYS))) do
    local host = Own.HOSTS[company]
    if host ~= nil and not String.starts_with(key, "key:") then
      -- The browser refuses such a key, and this file is its only copy.
      if key:find("^%s*[!-~]+%s*$") == nil then
        error("the stored key of " .. company .. " contains a character that is not allowed in a key")
      end
      assert(Fs.stdout:write(assert(Json.encode({ kind = "keep", host = host, key = key })) .. "\n"))
      assert(Keys.keep(Own.KEYS, company, "key:" .. host))
    end
  end
end

local given = Env.get("USE_FILES")
if given ~= nil then
  lay(given)
  -- The root folder of the page takes new folders, and that of another host does not. So the documentation gets a volume (lib/docs.tl).
  assert(assert(Volume.open(DISK .. "/docs.db")):mount("/docs"))
end
carry()
-- Older home folders of the page have this path, and the person's files can contain it. This keeps it valid for all programs. Another host has no such
-- folders, and its disk can be encrypted, with a key that this program does not have.
if given == nil then
  local disk = assert(Volume.open(DISK .. "/machine.db"))
  assert(disk:mount("/home"))
end
-- The node of the tailnet serves these files outside of this machine (tailnet.js). It starts when a program uses them. `cosmic machine` serves them in another host.
if given == nil and (" " .. table.concat(arg, " ") .. " "):find(" Tailnet ", 1, true) ~= nil then
  assert(Fs.mkdirs("/net"))
  assert(Directory.mount("/net/tailnet", Net.unix("/srv/tailnet")))
end
files()
-- The app agents serves these files to all programs.
do
  -- cmd/try serves a few files of the computer there, over a WebSocket. Nothing connects before a program uses one.
  assert(Directory.mount("/n/laptop", "ws://localhost:8193/files"))
  assert(Directory.mount("/mnt/agent", Net.unix(assert(Service.socket("agent")))))
  -- The same for the marks on texts (services/marks.tl).
  assert(Directory.mount("/mnt/marks", Net.unix(assert(Service.socket("marks")))))
  -- cmd/try serves the commands of the computer at its socket `cmd`.
  -- An app signs in to the computer only after this, so it has the name before there is a socket.
  local commands = Machine.sockets()["cmd"] or (if given ~= nil then "/run/cmd.sock" else nil end)
  if commands ~= nil then assert(Directory.mount("/n/cmd", Net.unix(commands))) end
  -- Both start after the mounts, so that they and the tools of an agent have them all. They go on after this program became the one of the windows. The page
  -- reads the output of this one, so a service has none.
  assert(Child.start({ assert(Proc.executable()), Own.app("agents") }, { stdout = "null", timeout_ns = Child.FOREVER }))
  assert(Child.start({ assert(Proc.executable()), HOME .. "/services/marks.tl" }, { stdout = "null", timeout_ns = Child.FOREVER }))
end
-- The person can edit keys.json, so an error in it must not stop the start.
local fine, why = pcall(keys)
if not fine then assert(Fs.stderr:write("keys.json: " .. tostring(why) .. "\n")) end
local program = Own.app("windows")
local folder = Own.base(program)
assert(sys.chdir(folder))
local env = Env.all()
env["ABLE"], env["TERM"] = table.concat(arg, " "), "dumb"
-- What programs keep on the disk, but not in the home folder. The file with the measurements is not in a volume, where each write costs more.
env["COSMIC_BUILD_HOME"], env["COSMIC_MEASURE"] = DISK .. "/builds", DISK .. "/measures.db"
env["ACME_SOCKET"], env["SNARF_SOCKET"], env["SNARF_TEXT_SOCKET"] = assert(Service.socket("acme")), assert(Service.socket("snarf")), assert(Service.socket("snarf-text"))
error(tostring(Proc.exec({ assert(Proc.executable()), program }, { env = env })))
