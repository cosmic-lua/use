--- The first program of the machine. It makes the namespace of all programs: it puts the person's folders, such as ~/apps, before those that came with the
--- page, in /use. The script `namespace` binds them. It then runs the program that holds the windows.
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
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Proc = require("cosmic.proc")
local sys = require("cosmic.sys")

local HOME <const>, CAME <const> = Own.HOME, Own.CAME
--- The folder for what programs can make again. No snapshot has it.
local CACHE <const> = HOME .. "/.cache"

--- The shell runs the script `namespace` ($1), and then the windows ($2, $3) in its own place, so they have what it mounted, bound and exported. This also runs if
--- the script has an error or ends the shell, because the person corrects it in the page. The standard output is that of the windows alone, for the host.
local START <const> = [[
exec 3>&1 >&2
trap "trap - EXIT; cd $4; exec '$2' $3 >&3 3>&-" EXIT
. "$1" < /dev/null]]

assert(Fs.mkdirs(CACHE))
--- Returns whether the host can do `word`.
local function able(word: string): boolean
  return (" " .. table.concat(arg, " ") .. " "):find(" " .. word .. " ", 1, true) ~= nil
end
-- A machine mounts no service by itself. Those of its host are at /dev/machine: of `cosmic machine`, and of the page (worker.js) or the app. That of the keys in a
-- page (keys.mjs) and the node of the tailnet (tailnet.js, mac/Sources/Host/Tailnet.swift) start when a program uses them. The network of the node is not at
-- /net/tcp, because each [`Net.dial`] would then use it, and no files can be mounted over such a connection (`mount tcp://HOST:PORT`). A person can bind it there.
local PLACES <const>: {string: string} = {
  keys = "/mnt/factotum", dump = "/n/dump", cmd = "/cmd", prog = "/prog", draw = "/dev/draw", unix = "/net/unix", tailnet = "/net/tailnet", net = "/net.alt/tcp",
}
for name, at in pairs(PLACES) do
  if Fs.stat("/dev/machine/" .. name) ~= nil then
    assert(Directory.mount(at, Net.unix("/dev/machine/" .. name), { part = if name == "net" then "tcp" else nil end }))
  end
end
-- The services of the person's computer. In `cosmic machine` on a computer, this folder has all files of the computer.
if able("Tailnet") then
  assert(Fs.mkdirs("/net/tcp"))
  assert(Fs.mkdirs("/net.alt"))
  assert(Directory.mount_services("/n", "/dev/machine/host"))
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
assert(sys.chdir(CAME))
local env = Env.all()
env["ABLE"], env["TERM"] = table.concat(arg, " "), "dumb"
env["COSMIC_BUILD_HOME"], env["COSMIC_MEASURE"] = CACHE .. "/builds", CACHE .. "/measures.db"
local cosmic <const>, windows <const> = assert(Proc.executable()), Own.app("windows")
local plain <const> = Env.get("PLAIN") == "1"
error(tostring(Proc.exec(if plain then { cosmic, windows } else { cosmic, "sh", "-c", START, "sh", Own.path("namespace"), cosmic, windows, CAME } end, { env = env })))
