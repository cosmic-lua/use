--- Makes what the page runs, with the cosmic that runs this: that cosmic, for the terminals, and the node behind the page
--- (cmd/node), both as the databases that one core for wasm runs.
--- @tree

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Compress = require("cosmic.compress")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Pages = require("web.pages")
local Proc = require("cosmic.proc")

local record Programs
  --- The name of this cosmic, or "" where it is no release.
  cosmic_name: function(book: string): (string) | (nil, Failure)
end

--- Where the program `use` has the files that it carries.
local CARRIED <const> = "cmd/use/static"
local PIECE <const> = 8 << 20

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

--- Builds cmd/`name` and puts its database in `folder`, as `name`.db.
local function built(folder: string, name: string): (true) | (nil, Failure)
  local work, unmade = Fs.mkdtemp("use-build-")
  if work == nil then return nil, unmade end
  local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(work) end)
  local made, why = ran({ "build", "-o", work, "cmd/" .. name })
  if made == nil then return nil, why end
  local packed, unpacked = ran({ "pack", work .. "/" .. name, "--page", work .. "/page" })
  if packed == nil then return nil, unpacked end
  return Fs.rename(work .. "/page/program.db", folder .. "/" .. name .. ".db")
end

--- Builds the node behind the page.
function Programs.node(folder: string): (true) | (nil, Failure)
  return built(folder, "node")
end

function Programs.cosmic_name(book: string): (string) | (nil, Failure)
  local read, why = Pages.read(book)
  if read == nil then return nil, why end
  return read.version:match("^cosmic (%S+)$") or ""
end

--- Builds the program `use`, which carries the page and what is in `folder` already: [`Programs.cosmic`] and [`Programs.node`] come first.
function Programs.use(folder: string): (true) | (nil, Failure)
  local cleared, why = Fs.remove_tree(CARRIED)
  if cleared == nil then return nil, why end
  -- They are there for this build alone: any other command of cosmic would look at them too.
  local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(CARRIED) end)
  local names, unread = Fs.walk("page", { follow = true, skip = function(_: string, name: string): boolean
    return name:sub(1, 1) == "."
  end })
  if names == nil then return nil, unread end
  local function put(name: string, data: string): (true) | (nil, Failure)
    local made, unmade = Fs.mkdirs(Fs.dirname(CARRIED .. "/" .. name))
    if made == nil then return nil, unmade end
    return Fs.write(CARRIED .. "/" .. name, data)
  end
  for _, name in ipairs(names) do
    local data, none = Fs.read("page/" .. name)
    if data == nil then return nil, none end
    local wrote, unwritten = put(name, data)
    if wrote == nil then return nil, unwritten end
  end
  for _, name in ipairs({ "core.wasm", "launcher.bin", "host.mjs", "worker_http.mjs", "book.json" }) do
    local data, none = Fs.read(folder .. "/" .. name)
    if data == nil then return nil, none end
    local wrote, unwritten = put(name, data)
    if wrote == nil then return nil, unwritten end
  end
  for _, name in ipairs({ "cosmic", "node" }) do
    local data, none = Fs.read(folder .. "/" .. name .. ".db")
    if data == nil then return nil, none end
    local packed, unpacked = Compress.encode("zstd", data)
    if packed == nil then return nil, unpacked end
    -- A program carries no file of more than 16 MiB, so each database is there in pieces.
    for at = 1, #packed, PIECE do
      local wrote, unwritten = put(name .. ".db.zst/" .. tostring(at // PIECE), packed:sub(at, at + PIECE - 1))
      if wrote == nil then return nil, unwritten end
    end
  end
  local book, bookless = Fs.read(folder .. "/book.json")
  if book == nil then return nil, bookless end
  local name, unnamed = Programs.cosmic_name(book)
  if name == nil then return nil, unnamed end
  local wrote, unwritten = put("cosmic.txt", name)
  if wrote == nil then return nil, unwritten end
  return built(folder, "use")
end

return Programs
