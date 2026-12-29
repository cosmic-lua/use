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

--- The apps that this compiles, beside boot.tl.
local APPS <const>: {string} = { "windows", "plumb", "Guide" }

local function copied(from: string, to: string)
  assert(Fs.mkdirs(Fs.dirname(to)))
  assert(Fs.write(to, assert(Fs.read(from))))
end

--- Writes the compiled programs in `ui` to the file `to`. Only the cosmic that compiled them can use them: that of the database `database`, or this one.
--- `more` are other programs, each one file.
function Builds.make(ui: string, to: string, database?: string, more?: {string})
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
  local words: mut {string} = { assert(Proc.executable()) }
  if database ~= nil then
    words[#words + 1] = "--database"
    words[#words + 1] = database
  end
  for _, word in ipairs({ "compile", "--pack", to, work .. "/boot/main.tl", work .. "/home/main.tl" }) do
    words[#words + 1] = word
  end
  for _, app in ipairs(APPS) do
    local home = work .. "/home/apps/" .. app
    copied(ui .. "/home/apps/" .. app .. "/main.tl", home .. "/main.tl")
    -- As in the machine (`Own.link`).
    assert(Fs.symlink("../../lib", home .. "/lib"))
    words[#words + 1] = home .. "/main.tl"
  end
  for _, path in ipairs(more or {}) do
    words[#words + 1] = path
  end
  local ran = assert(Child.run(words, { timeout_ns = Clock.seconds(120) }))
  assert(Child.shell_status(ran) == 0, "the programs of a start did not compile")
end

return Builds
