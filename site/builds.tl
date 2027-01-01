--- Compiles the programs that each start of the machine runs, so that a browser or an app does not have to: a first start would otherwise load most of
--- cosmic to compile them. It also compiles all modules in `lib/`, so that the first run of a person's own program compiles only that program. cosmic
--- writes them to one file, and takes them from there where COSMIC_COMPILED names it. If a person changes a program or a module, cosmic compiles it in
--- the machine.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")

local record Builds
end

--- The apps that this compiles, beside boot.tl. The windows run `Docs` once after a first start.
local APPS <const>: {string} = { "windows", "plumber", "Guide", "Docs" }

local function copied(from: string, to: string)
  assert(Fs.mkdirs(Fs.dirname(to)))
  assert(Fs.write(to, assert(Fs.read(from))))
end

--- Writes the compiled programs in `ui` to the file `to`. Only this cosmic can use them. `more` are other programs, each one file.
function Builds.make(ui: string, to: string, more?: {string})
  local work = assert(Fs.absolute(assert(Fs.mkdtemp("use-builds-"))))
  local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(work) end)
  copied(ui .. "/boot.tl", work .. "/boot/main.tl")
  copied(ui .. "/home/lib/own.tl", work .. "/boot/lib/own.tl")
  local all: mut {string} = {}
  for _, name in ipairs((assert(Fs.list(ui .. "/home/lib")))) do
    copied(ui .. "/home/lib/" .. name, work .. "/home/lib/" .. name)
    all[#all + 1] = "local type _ = require(\"lib." .. name:gsub("%.tl$", "") .. "\")\n"
  end
  assert(Fs.write(work .. "/home/main.tl", table.concat(all)))
  local words: mut {string} = { assert(Proc.executable()), "compile", "--pack", assert(Fs.absolute(Fs.dirname(to))) .. "/" .. Fs.basename(to), work .. "/boot/main.tl", work .. "/home/main.tl" }
  for _, app in ipairs(APPS) do
    local home = work .. "/home/apps/" .. app
    for _, name in ipairs((assert(Fs.list(ui .. "/home/apps/" .. app)))) do
      copied(ui .. "/home/apps/" .. app .. "/" .. name, home .. "/" .. name)
    end
    words[#words + 1] = home .. "/main.tl"
  end
  -- Each start runs the services too (lib/served.tl).
  for _, name in ipairs((assert(Fs.list(ui .. "/home/services")))) do
    copied(ui .. "/home/services/" .. name, work .. "/home/services/" .. name)
    words[#words + 1] = work .. "/home/services/" .. name
  end
  for _, path in ipairs(more or {}) do
    words[#words + 1] = assert(Fs.absolute(path))
  end
  local ran = assert(Child.run(words, { cwd = work .. "/home", timeout_ns = Clock.seconds(120) }))
  assert(Child.shell_status(ran) == 0, "the programs of a start did not compile")
end

return Builds
