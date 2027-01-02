--- The first program of the machine. It makes the namespace of all programs: it puts the person's folders, such as ~/apps, before those that came with the
--- page, in /use. The file `namespace` lists them. It then runs the program that holds the windows.
---
--- All programs run from /use, and nothing is copied to the home folder, except the first text and the texts of the guide for practice, for a person who
--- has none. With `PLAIN=1` the namespace has only the originals.
---
--- The host gives the files that came with it in /use. It can set these variables. `DISK` is the folder with the disk of the machine, which another host than
--- the page sets. `PLAIN` is above. `PATH` and `COSMIC_COMPILED` (site/builds.tl) are for this program too, so the host sets them. Without
--- `XDG_CACHE_HOME`, the cache is ~/.cache. This program sets the others that are the same in each host.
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

local HOME <const>, CAME <const> = Own.HOME, Own.CAME
--- The folder for what programs can make again. No snapshot has it.
local CACHE <const> = HOME .. "/.cache"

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

assert(Fs.mkdirs(CACHE))
local disk = Env.get("DISK")
--- Returns whether the host can do `word`.
local function able(word: string): boolean
  return (" " .. table.concat(arg, " ") .. " "):find(" " .. word .. " ", 1, true) ~= nil
end
-- The machine of an app has the node of the tailnet itself (PLACES). That of a page gives its files outside of this machine (tailnet.js). It starts when a program uses them. So does
-- the service of the keys of a page (keys.mjs). In another host `cosmic machine` serves the keys.
if able("Tailnet") then
  local node = if Fs.stat("/dev/machine/net") ~= nil then "/dev/machine" else "/srv" end
  assert(Fs.mkdirs("/net/tcp"))
  assert(Fs.mkdirs("/net.alt"))
  if node == "/srv" then assert(Directory.mount("/net/tailnet", Net.unix("/srv/tailnet"))) end
  -- The network of the node. It is not at /net/tcp, because each [`Net.dial`] would then use it, and no files can be mounted over such a connection
  -- (`mount tcp://HOST:PORT`). A person can bind it there.
  assert(Directory.mount("/net.alt/tcp", Net.unix(node .. "/net"), { part = "tcp" }))
end
if disk == nil and able("Keys") then
  assert(Fs.mkdirs("/mnt"))
  assert(Directory.mount("/mnt/factotum", Net.unix("/srv/factotum")))
end
-- A machine mounts no service by itself. Those that it has are at /dev/machine.
if Fs.stat("/n") == nil then
  assert(Directory.mount_services("/n", assert(Service.sockets())))
end
local PLACES <const>: {string: string} = {
  keys = "/mnt/factotum", dump = "/n/dump", cmd = "/cmd", prog = "/prog", draw = "/dev/draw", unix = "/net/unix", tailnet = "/net/tailnet",
}
for name, at in pairs(PLACES) do
  if Fs.stat("/dev/machine/" .. name) ~= nil then
    assert(Directory.mount(at, Net.unix("/dev/machine/" .. name)))
  end
end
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
env["COSMIC_BUILD_HOME"], env["COSMIC_MEASURE"] = CACHE .. "/builds", CACHE .. "/measures.db"
error(tostring(Proc.exec({ assert(Proc.executable()), Own.app("windows") }, { env = env })))
