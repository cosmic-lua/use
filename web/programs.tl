--- Makes what the page runs, with the cosmic that runs this: that cosmic, for the terminals, and the node behind the page
--- (cmd/node), both as databases in parts that one core for wasm runs.
--- @tree

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Compress = require("cosmic.compress")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Pages = require("web.pages")
local Parts = require("web.parts")
local Proc = require("cosmic.proc")

local record Programs
  --- Puts in the folder what the terminals run, `cosmic/`, with `core.wasm` and `launcher.bin`, which every program has, the scripts of cosmic that the
  --- page starts them by, and `book.json`, what it says of itself.
  cosmic: function(folder: string): (true) | (nil, Failure)
  --- Builds the node behind the page, `node/`: [`Programs.cosmic`] comes first.
  node: function(folder: string): (true) | (nil, Failure)
  --- Builds the program `use`, which carries the page and what is in the folder already: both others come first.
  use: function(folder: string): (true) | (nil, Failure)
end

--- What a start needs beside the main module and what that requires as it loads: a shell and its commonest commands (`ls`, `cat`,
--- `cosmic --version`), and what the page asks the node first. The page waits for all of it, so that a network that stops ends no shell.
local FIRST <const>: {string: {string}} = {
  cosmic = {
    "cmd.cosmic.dispatch", "cmd.cosmic.stale", "cmd.cosmic.verb_list", "cmd.cosmic.verb_help", "cmd.cosmic.version", "cosmic.removed",
    "cmd.cosmic.sh", "cmd.cosmic.help.sh", "internal.build.bare", "internal.build.line_editor", "internal.shell.session",
    "internal.shell.commands_files", "internal.shell.commands_text",
  },
  node = { "node.commands", "node.talk", "node.measure", "node.pieces", "node.verbs", "node.meant" },
}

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

--- Packs `program`, or the cosmic that runs this, and puts its database in `folder` as `name`/. All that every program has
--- alike goes there too where `whole`.
local function packed(folder: string, name: string, program: string?, whole: boolean): (true) | (nil, Failure)
  -- Beside the others, as a folder can be renamed on its own disk alone.
  local work = folder .. "/" .. name .. ".making"
  local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(work) end)
  local words: mut {string} = { "pack" }
  if program ~= nil then words[#words + 1] = program end
  words[#words + 1] = "--page"
  words[#words + 1] = work
  local first = FIRST[name]
  if first ~= nil then
    words[#words + 1] = "--first"
    words[#words + 1] = table.concat(first, ",")
  end
  local done, why = ran(words)
  if done == nil then return nil, why end
  local cleared, uncleared = Fs.remove_tree(folder .. "/" .. name)
  if cleared == nil then return nil, uncleared end
  local names, unread = Fs.list(work)
  if names == nil then return nil, unread end
  for _, made in ipairs(names) do
    if made == "program" or whole then
      local moved, unmoved = Fs.rename(work .. "/" .. made, folder .. "/" .. (if made == "program" then name else made end))
      if moved == nil then return nil, unmoved end
    end
  end
  return true
end

--- The name of this cosmic by its book, or "" where it is no release.
local function cosmic_name(book: string): (string) | (nil, Failure)
  local read, why = Pages.read(book)
  if read == nil then return nil, why end
  return read.version:match("^cosmic (%S+)$") or ""
end

function Programs.cosmic(folder: string): (true) | (nil, Failure)
  local made, why = packed(folder, "cosmic", nil, true)
  if made == nil then return nil, why end
  local book, unread = ran({ "docs", "--book" })
  if book == nil then return nil, unread end
  return Fs.write(folder .. "/book.json", book)
end

--- Builds cmd/`name` and puts its database in `folder`.
local function built(folder: string, name: string): (true) | (nil, Failure)
  local work, unmade = Fs.mkdtemp("use-build-")
  if work == nil then return nil, unmade end
  local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(work) end)
  local made, why = ran({ "build", "-o", work, "cmd/" .. name })
  if made == nil then return nil, why end
  return packed(folder, name, work .. "/" .. name, false)
end

function Programs.node(folder: string): (true) | (nil, Failure)
  local made, why = built(folder, "node")
  if made == nil then return nil, why end
  -- worker.js tells the node what the cosmic of the terminals is called.
  local path = folder .. "/node/index.json"
  local text, unread = Fs.read(path)
  if text == nil then return nil, unread end
  local packed_index, bad = Json.decode_object(text)
  if packed_index == nil then return nil, bad end
  local book, bookless = Fs.read(folder .. "/book.json")
  if book == nil then return nil, bookless end
  local name, unnamed = cosmic_name(book)
  if name == nil then return nil, unnamed end
  local index: mut {string: Json.Value} = { cosmic = name }
  for key, value in pairs(packed_index) do
    index[key] = value
  end
  local named, unsaid = Json.encode(index)
  if named == nil then return nil, unsaid end
  return Fs.write(path, named)
end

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
    local parts, none = Parts.read(folder .. "/" .. name)
    if parts == nil then return nil, none end
    local indexed, unindexed = put(name .. "/index.json", parts.index)
    if indexed == nil then return nil, unindexed end
    local small, unpacked = Compress.encode("zstd", parts.data)
    if small == nil then return nil, unpacked end
    -- A program carries no file of more than 16 MiB, so the parts are there as one text in pieces.
    for at = 1, #small, PIECE do
      local wrote, unwritten = put(name .. "/zst/" .. tostring(at // PIECE), small:sub(at, at + PIECE - 1))
      if wrote == nil then return nil, unwritten end
    end
  end
  return built(folder, "use")
end

return Programs
