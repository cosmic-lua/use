--- Makes in out/ what the page runs and the pages to read: `bin/cosmic programs.tl`. The database of each program is in
--- parts, with what a start and the commands of runs.mjs and node_runs.mjs read first.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Pages = require("web.pages")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Programs = require("web.programs")

local OUT <const> = "out"

assert(Fs.remove_tree(OUT))
assert(Fs.mkdirs(OUT))
assert(Programs.cosmic(OUT))
assert(Programs.node(OUT))
assert(Programs.use(OUT))
--- Named in the page, by the node.
local cosmic = assert(Programs.cosmic_name(assert(Fs.read(OUT .. "/book.json"))))

--- Lays the database of `name` out in parts, by what the runs in `runs` read.
local function parted(name: string, runs: {string})
  local done = assert(Child.run({ assert(Proc.find("node")), "parts.mjs", OUT .. "/core.wasm", OUT .. "/" .. name .. ".db", OUT .. "/" .. name, cosmic, table.unpack(runs) },
    { stdout = "inherit", stderr = "inherit", timeout_ns = Clock.seconds(120) }))
  assert(done.ok, name .. " was not laid out")
  assert(Fs.remove(OUT .. "/" .. name .. ".db"))
end

Poll.within(function()
  local all = {
    Poll.spawn(function() parted("cosmic", { "runs.mjs" }) end),
    Poll.spawn(function() parted("node", { "node_runs.mjs" }) end),
    Poll.spawn(function() parted("use", {}) end),
  }
  for _, one in ipairs(all) do
    assert(one:join())
  end
end)
local book = assert(Pages.read(assert(Fs.read(OUT .. "/book.json"))))
print(assert(Pages.write(book, OUT .. "/pages")), "pages to read")
assert(Fs.remove(OUT .. "/book.json"))
