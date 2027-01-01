--- The first program of the machine. It makes the namespace of all programs: it puts the person's folders, such as ~/apps, before those that came with the
--- page, in /use. The file `namespace` lists them. It then runs the program that holds the windows.
---
--- All programs run from /use, and nothing is copied to the home folder, except the first text and the texts of the guide for practice, for a person who
--- has none. With `PLAIN=1` the namespace has only the originals.
---
--- The host gives the files that came with it in /use. It can set these variables. `DISK` is the folder with the disk of the machine, which another host than
--- the page sets. `PLAIN` is above. `PATH`, `XDG_CACHE_HOME` and `COSMIC_COMPILED` (site/builds.tl) are for this program too, so the host sets them. This
--- program sets the others that are the same in each host.
---
--- The words after the path of this program name what the host can do, such as `Lock Draw`. They are in the variable `ABLE` of all programs (lib/able.tl).

local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Volume = require("cosmic.volume")

local HOME <const>, CAME <const> = Own.HOME, Own.CAME
--- The folder of the disk.
local DISK <const> = Env.get("DISK") or "/disk"
--- Whether the host is the page.
local PAGE <const> = Env.get("DISK") == nil
--- The home folder in the old storage, which worker.js mounts until its files are copied, and the file that marks the copy as complete.
local BEFORE <const>, CARRIED <const> = "/before", DISK .. "/carried"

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

--- Removes the copies that older versions made in the home folder, with the record of them in ~/.made. What the person changed stays. An app stays whole
--- if something in it is changed or new. If this is interrupted, the next start continues it.
local function copies()
  local made_at <const> = HOME .. "/.made"
  local made, _ = Fs.walk(made_at)
  if made == nil then return end
  -- Older versions linked `lib` into the folder of each app.
  local apps, _ = Fs.list(HOME .. "/apps")
  for _, app in ipairs(apps or {}) do
    local link = HOME .. "/apps/" .. app .. "/lib"
    if Fs.readlink(link) == "../../lib" then assert(Fs.remove(link)) end
  end
  --- Returns true if a folder on the way to the file `name` is a link, so that the file is in another place.
  local function elsewhere(name: string): boolean
    local folder = Fs.dirname(name)
    while folder ~= "." do
      if Fs.readlink(HOME .. "/" .. folder) ~= nil then return true end
      folder = Fs.dirname(folder)
    end
    return false
  end
  local function same(name: string): boolean
    local mine = text_of(HOME .. "/" .. name)
    return mine ~= nil and (mine == text_of(made_at .. "/" .. name) or mine == text_of(CAME .. "/" .. name))
  end
  local stays: mut {string: boolean} = {}
  for _, app in ipairs(apps or {}) do
    local files, _ = Fs.walk(HOME .. "/apps/" .. app, { skip = function(_: string, _: string, kind: Fs.Kind): boolean
      if kind ~= "file" and kind ~= "dir" then stays[app] = true end
      return false
    end })
    for _, file in ipairs(files or {}) do
      if not same("apps/" .. app .. "/" .. file) then stays[app] = true end
    end
  end
  local folders: mut {string: boolean} = {}
  for _, name in ipairs(made) do
    if stays[name:match("^apps/([^/]+)/") or ""] == true or String.starts_with(name, "practice/") or elsewhere(name) then
      continue
    end
    if same(name) then assert(Fs.remove(HOME .. "/" .. name)) end
    local folder = Fs.dirname(name)
    while folder ~= "." do
      folders[folder] = true
      folder = Fs.dirname(folder)
    end
  end
  local deepest: mut {string} = {}
  for folder in pairs(folders) do
    deepest[#deepest + 1] = folder
  end
  table.sort(deepest, function(a: string, b: string): boolean return a > b end)
  for _, folder in ipairs(deepest) do
    local left, _ = Fs.list(HOME .. "/" .. folder)
    if left ~= nil and #left == 0 then assert(Fs.remove_tree(HOME .. "/" .. folder)) end
  end
  assert(Fs.remove_tree(made_at))
end

local record Names
  --- Runs the lines of the file at `path`. `depth` is the number of files that run it. An error in a line must not stop the start, because the person
  --- corrects the file in the page.
  lines: function(path: string, depth: integer): (true) | (nil, Failure)
end

--- Runs one line of a file such as `namespace`.
local function runs(line: string, depth: integer): (true) | (nil, Failure)
  local words: mut {string} = {}
  for word in line:gmatch("%S+") do
    words[#words + 1] = (word:gsub("^%$HOME%f[/\0]", function(): string return HOME end))
  end
  if words[1] == "mount" and #words == 3 then
    local mounted, unmounted = Directory.mount(words[3]!, words[2]!)
    if mounted == nil then return nil, unmounted end
    return true
  end
  local how = if #words == 4 then words[2]!:match("^%-([abc]+)$") elseif #words == 3 then "" else nil end
  if words[1] == "." and #words == 2 then return Names.lines(words[2]!, depth + 1) end
  if words[1] ~= "bind" or how == nil then
    return nil, Failure.new("write a line such as: bind -bc $HOME/apps /use/apps, mount tcp://mack:5642 /mnt/bugs, or: . /use/original/namespace")
  end
  local old, new = words[#words - 1]!, words[#words]!
  -- A new home folder has no folder for programs yet.
  if String.starts_with(old, HOME .. "/") then
    local ok, why = Fs.mkdirs(old)
    if ok == nil then return nil, why end
  end
  local order: ("before" | "after")? = if how:find("b", 1, true) ~= nil then "before" elseif how:find("a", 1, true) ~= nil then "after" else nil end
  return Directory.bind(old, new, { order = order, creates = how:find("c", 1, true) ~= nil })
end

function Names.lines(path: string, depth: integer): (true) | (nil, Failure)
  if depth > 8 then return nil, Failure.new(path .. " runs itself") end
  local all, why = Fs.read(path)
  if all == nil then return nil, why end
  local number = 0
  for text in (all .. "\n"):gmatch("([^\n]*)\n") do
    number = number + 1
    local line = String.trim((text:gsub("#.*", "")))
    if line == "" then continue end
    local wrong = ""
    -- A wrong address raises an error.
    local fine, raised = pcall(function()
      local ok, bad = runs(line, depth)
      if ok == nil then wrong = tostring(bad) end
    end)
    if not fine then wrong = tostring(raised) end
    if wrong ~= "" then
      assert(Fs.stderr:write(path .. ":" .. tostring(number) .. ": " .. wrong .. "\n"))
    end
  end
  return true
end

--- Makes the namespace.
local function namespace()
  if Env.get("PLAIN") == "1" then return end
  local ok, why = Names.lines(Own.path("namespace"), 0)
  if ok == nil then assert(Fs.stderr:write(tostring(why) .. "\n")) end
end

-- Older versions of the apps kept /use and /docs in volumes on the disk.
local volumes: {string} = if PAGE then {} else assert(Fs.list(DISK)) end
for _, name in ipairs(volumes) do
  if String.starts_with(name, "use.db") or String.starts_with(name, "docs.db") then
    assert(Fs.remove(DISK .. "/" .. name))
  end
end
carry()
-- Older home folders of the page have this path, and the person's files can contain it. This keeps it valid for all programs. Another host has no such
-- folders, and its disk can be encrypted, with a key that this program does not have.
if PAGE then
  local disk = assert(Volume.open(DISK .. "/machine.db"))
  assert(disk:mount("/home"))
end
--- Returns whether the host can do `word`.
local function able(word: string): boolean
  return (" " .. table.concat(arg, " ") .. " "):find(" " .. word .. " ", 1, true) ~= nil
end
-- The node of the tailnet and the service of the keys give these files outside of this machine (tailnet.js, keys.mjs). Each starts when a program uses its
-- files. In another host `cosmic machine` serves them.
if PAGE and able("Tailnet") then
  assert(Fs.mkdirs("/net"))
  assert(Directory.mount("/net/tailnet", Net.unix("/srv/tailnet")))
end
if PAGE and able("Keys") then
  assert(Fs.mkdirs("/mnt"))
  assert(Directory.mount("/mnt/factotum", Net.unix("/srv/factotum")))
end
-- A machine mounts no service by itself. Its own are at /dev/machine.
if Fs.stat("/n") == nil then
  assert(Directory.mount_services("/n", assert(Service.sockets())))
end
for name, at in pairs({ keys = "/mnt/factotum", dump = "/n/dump" }) do
  if Fs.stat("/dev/machine/" .. name) ~= nil then
    assert(Directory.mount(at, Net.unix("/dev/machine/" .. name)))
  end
end
copies()
for _, name in ipairs({ "home.md", "practice" }) do
  if Fs.lstat(HOME .. "/" .. name) == nil then
    -- If this is interrupted, the next start makes the copy.
    assert(Fs.remove_tree(HOME .. "/.use-first"))
    assert(Fs.copy_tree(CAME .. "/" .. name, HOME .. "/.use-first"))
    assert(Fs.rename(HOME .. "/.use-first", HOME .. "/" .. name))
  end
end
-- The files of /use without the person's folders. Programs are copied from there, because the first file of a copy already hides the whole app in /use.
assert(Directory.bind(CAME, CAME .. "/original"))
namespace()
assert(sys.chdir(CAME))
local env = Env.all()
env["ABLE"], env["TERM"] = table.concat(arg, " "), "dumb"
-- What programs keep on the disk, but not in the home folder. The file with the measurements is not in a volume, where each write costs more.
env["COSMIC_BUILD_HOME"], env["COSMIC_MEASURE"] = DISK .. "/builds", DISK .. "/measures.db"
error(tostring(Proc.exec({ assert(Proc.executable()), Own.app("windows") }, { env = env })))
