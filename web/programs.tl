--- Makes what the page runs, with the cosmic that runs this: that cosmic, for the terminals, and the node behind the page
--- (cmd/node), both as the databases that one core for wasm runs.
--- @tree

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")

local record Programs
  --- What `cosmic` and `node` put in a folder.
  NAMES: {string}
end

Programs.NAMES = { "cosmic", "node" }

--- What `cosmic` with `words` prints, or nil and what it said.
local function ran(words: {string}): (string) | (nil, Failure)
  local program, why = Proc.executable()
  if program == nil then return nil, why end
  local done, failed = Child.run({ program, table.unpack(words) }, { stdout = "capture", stderr = "capture", timeout_ns = Clock.seconds(120) })
  if done == nil then return nil, failed end
  if not done.ok then
    return nil, Failure.new("cosmic " .. table.concat(words, " ") .. ":\n" .. (done.stderr or "") .. (done.stdout or ""))
  end
  return done.stdout or ""
end

--- Puts in `folder` what the terminals run, `cosmic.db`, with `core.wasm` and `launcher.bin`, which every program has, the scripts of cosmic that the page
--- starts them by, and `book.json`, what it says of itself.
function Programs.cosmic(folder: string): (true) | (nil, Failure)
  local packed, why = ran({ "pack", "--page", folder })
  if packed == nil then return nil, why end
  local moved, unmoved = Fs.rename(folder .. "/program.db", folder .. "/cosmic.db")
  if moved == nil then return nil, unmoved end
  local book, unread = ran({ "docs", "--book" })
  if book == nil then return nil, unread end
  return Fs.write(folder .. "/book.json", book)
end

--- Builds cmd/node and puts it in `folder` as `node.db`.
function Programs.node(folder: string): (true) | (nil, Failure)
  local work, unmade = Fs.mkdtemp("use-node-")
  if work == nil then return nil, unmade end
  local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(work) end)
  local built, why = ran({ "build", "-o", work, "cmd/node" })
  if built == nil then return nil, why end
  local packed, unpacked = ran({ "pack", work .. "/node", "--page", work .. "/page" })
  if packed == nil then return nil, unpacked end
  return Fs.rename(work .. "/page/program.db", folder .. "/node.db")
end

return Programs
