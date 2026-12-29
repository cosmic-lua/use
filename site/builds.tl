--- Compiles the programs that each start of the page runs, so that a browser does not have to: a first start would otherwise load most of cosmic to
--- compile them. cosmic keeps what it compiled as one file of Lua for each module, whose name depends only on the version of cosmic, the text of the
--- module and that of the modules that it requires. So this runs the programs here, and the machine finds the files under the same names. It also
--- compiles all modules in `lib/`, so that the first run of a person's own program compiles only that program. If a person changes a module, its file
--- does not match, and cosmic compiles the module in the browser.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Proc = require("cosmic.proc")

local record Builds
end

--- The apps that this compiles, beside boot.tl.
local APPS <const>: {string} = { "windows", "plumb", "Guide" }

--- A file in the folder where cosmic keeps what it compiled, with its size in bytes.
local record Kept
  path: string
  size: integer
end

local function copied(from: string, to: string)
  assert(Fs.mkdirs(Fs.dirname(to)))
  assert(Fs.write(to, assert(Fs.read(from))))
end

--- Returns the compiled programs in `ui`, as one file: a line of JSON with the list of the files, then their bytes.
function Builds.made(ui: string): string
  local work = assert(Fs.absolute(assert(Fs.mkdtemp("use-builds-"))))
  local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(work) end)
  local folder = work .. "/cache/cosmic/standalone"
  --- Runs the program `main.tl` in the folder `here`. cosmic keeps what it compiled.
  local function build(here: string)
    -- There is no page and no disk here, so the program ends at once, with or without an error. Exit status 4 means that it did not compile.
    local ran = assert(Child.run({ assert(Proc.executable()), "main.tl" }, { cwd = here, stdin = "null", stdout = "capture", stderr = "capture",
      env = { HOME = work .. "/home", XDG_CACHE_HOME = work .. "/cache", COSMIC_BUILD_HOME = work .. "/builds", DISK = work .. "/none", CAME = work .. "/none" },
      timeout_ns = Clock.seconds(60) }))
    if ran.code == 4 then
      error("the program in " .. here .. " did not compile: " .. (ran.stderr or ""), 0)
    end
  end
  copied(ui .. "/boot.tl", work .. "/boot/main.tl")
  copied(ui .. "/home/lib/own.tl", work .. "/boot/lib/own.tl")
  build(work .. "/boot")
  local all: mut {string} = {}
  for _, name in ipairs((assert(Fs.list(ui .. "/home/lib")))) do
    copied(ui .. "/home/lib/" .. name, work .. "/home/lib/" .. name)
    all[#all + 1] = "local type _ = require(\"lib." .. name:gsub("%.tl$", "") .. "\")\n"
  end
  assert(Fs.write(work .. "/home/main.tl", table.concat(all)))
  build(work .. "/home")
  for _, app in ipairs(APPS) do
    local home = work .. "/home/apps/" .. app
    copied(ui .. "/home/apps/" .. app .. "/main.tl", home .. "/main.tl")
    -- As in the machine (`Own.link`).
    assert(Fs.symlink("../../lib", home .. "/lib"))
    build(home)
  end
  local list: mut {Kept} = {}
  local data: mut {string} = {}
  local names = assert(Fs.list(folder))
  for _, name in ipairs(names) do
    if name:match("%.lua$") ~= nil then
      local bytes = assert(Fs.read(folder .. "/" .. name))
      list[#list + 1] = { path = name, size = #bytes }
      data[#data + 1] = bytes
    end
  end
  -- A module for each file of `lib/`, the program that requires them, boot and the apps.
  assert(#list >= #all + #APPS + 2, "cosmic kept fewer files than it compiled")
  return assert(Json.encode_any(list)) .. "\n" .. table.concat(data)
end

return Builds
