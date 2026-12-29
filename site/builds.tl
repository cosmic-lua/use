--- Compiles the programs that each start of the page runs, and the guide, which a new person starts first, so that a browser does not have to: a first start would otherwise load most of cosmic to
--- compile them. cosmic keeps what it compiled for a program in a build directory, whose name depends only on the path of the program's folder.
--- Which programs it stands for depends only on the sources and on the version of cosmic, and it is valid on each system. So this runs the programs
--- here, and names the build directories for the paths that the programs have in the machine. If a person changed a program, its build directory does
--- not match, and cosmic compiles the program in the browser. The bytes differ from run to run, because they include times of files. Each of them is
--- as good as the others.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Fs = require("cosmic.fs")
local Hash = require("cosmic.hash")
local Json = require("cosmic.json")
local Proc = require("cosmic.proc")
local Sqlite = require("cosmic.sqlite")

local record Builds
end

--- The apps that this compiles, beside boot.tl.
local APPS <const>: {string} = { "windows", "plumb", "Guide" }

--- A file in `/disk/builds`, with its size in bytes.
local record Kept
  path: string
  size: integer
end

local function copied(from: string, to: string)
  assert(Fs.mkdirs(Fs.dirname(to)))
  assert(Fs.write(to, assert(Fs.read(from))))
end

--- Returns the build directories of the programs in `ui`, as one file: a line of JSON with the list of the files, then their bytes.
function Builds.made(ui: string): string
  local work = assert(Fs.absolute(assert(Fs.mkdtemp("use-builds-"))))
  local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(work) end)
  local list: mut {Kept} = {}
  local data: mut {string} = {}
  local function keep(path: string, bytes: string)
    list[#list + 1] = { path = path, size = #bytes }
    data[#data + 1] = bytes
  end
  --- Runs the program in the folder `here`, which is `there` in the machine, and keeps its build directory.
  local function build(here: string, there: string)
    -- There is no page and no disk here, so the program ends at once, with or without an error. Only its build directory matters.
    local ran = assert(Child.run({ assert(Proc.executable()), "main.tl" }, { cwd = here, stdin = "null", stdout = "capture", stderr = "capture",
      env = { HOME = work .. "/home", XDG_CACHE_HOME = work .. "/cache", COSMIC_BUILD_HOME = work .. "/builds", DISK = work .. "/none", CAME = work .. "/none" },
      timeout_ns = Clock.seconds(60) }))
    local from, to = work .. "/builds/" .. Hash.hex_sha256(here), Hash.hex_sha256(there)
    local runs, _ = Fs.list(from .. "/runs")
    if runs == nil or #runs == 0 then
      error("the program for " .. there .. " did not compile: " .. (ran.stderr or ""), 0)
    end
    for _, name in ipairs({ "build.db", "cosmic.db" }) do
      -- A copy without a write-ahead log, which the browser's cosmic cannot open.
      local db <close> = assert(Sqlite.open(from .. "/" .. name))
      assert(db:run("VACUUM INTO ?1", { from .. "/copy-" .. name }))
      keep(to .. "/" .. name, assert(Fs.read(from .. "/copy-" .. name)))
    end
    for _, name in ipairs(runs) do
      keep(to .. "/runs/" .. name, assert(Fs.read(from .. "/runs/" .. name)))
    end
  end
  assert(Fs.mkdirs(work .. "/builds"))
  copied(ui .. "/boot.tl", work .. "/boot/main.tl")
  copied(ui .. "/home/lib/own.tl", work .. "/boot/lib/own.tl")
  build(work .. "/boot", "/boot")
  for _, name in ipairs((assert(Fs.list(ui .. "/home/lib")))) do
    copied(ui .. "/home/lib/" .. name, work .. "/home/lib/" .. name)
  end
  for _, app in ipairs(APPS) do
    local folder = work .. "/home/apps/" .. app
    copied(ui .. "/home/apps/" .. app .. "/main.tl", folder .. "/main.tl")
    -- As in the machine (`Own.link`).
    assert(Fs.symlink("../../lib", folder .. "/lib"))
    build(folder, "/machine/apps/" .. app)
  end
  return assert(Json.encode_any(list)) .. "\n" .. table.concat(data)
end

return Builds
