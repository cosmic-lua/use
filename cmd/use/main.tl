--- `use serve`: serves the desktop from this program alone, which carries all of it: the page, the node behind the page and the cosmic of the terminals
--- (cmd/use/static, which [`web.programs`] fills). One that `cosmic desktop download` saved has a desktop in it too, sealed, which the page opens
--- ([`node.carry`]).

local Assets = require("cosmic.web.assets")
local Compress = require("cosmic.compress")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Flags = require("cosmic.flags")
local Fs = require("cosmic.fs")
local Hash = require("cosmic.hash")
local Ip = require("cosmic.net.ip")
local Mime = require("cosmic.mime")
local Net = require("cosmic.net")
local Parts = require("web.parts")
local Server = require("cosmic.http.server")
local Site = require("web.server")
local Sqlite = require("cosmic.sqlite")
local Store = require("cosmic.store")
local TerminalText = require("cosmic.terminal_text")

--- The file with the sealed desktop, which [`node.carry`] puts in.
local SEALED <const> = "state.sealed"
--- The programs that the page runs or gives away.
local PROGRAMS <const>: {string: boolean} = { cosmic = true, node = true, use = true }

local function say(line: string)
  local _, _ = Fs.stderr:write("use: " .. TerminalText.lines(line) .. "\n")
end

--- This program's own database, which `cosmic desktop download` asks for: without the desktop that it may carry.
local function own(): (string) | (nil, Failure)
  local whole, why = Store.own_database()
  if whole == nil then return nil, why end
  if Assets.embedded():get(SEALED) == nil then return whole end
  local folder, unmade = Fs.mkdtemp("use-")
  if folder == nil then return nil, unmade end
  local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(folder) end)
  local path = folder .. "/use.db"
  local wrote, why2 = Fs.write(path, whole)
  if wrote == nil then return nil, why2 end
  local opened, why3 = Sqlite.open(path, { writable = true, create = false })
  if opened == nil then return nil, why3 end
  local cleared, why4 = opened:exec("DELETE FROM payload WHERE path = '" .. SEALED .. "'; VACUUM")
  local closed, why5 = opened:close()
  if cleared == nil then return nil, why4 end
  if closed == nil then return nil, why5 end
  return Fs.read(path)
end

--- The program `name`: this one, or one that `files` holds.
local function program_of(files: Assets.Source, name: string): (Parts.Laid) | (nil, Failure)
  if name == "use" then
    local database, why = own()
    if database == nil then return nil, why end
    return Parts.plain(database)
  end
  local index, none = files:get(name .. "/index.json")
  if index == nil then return nil, none end
  local pieces: mut {string} = {}
  while true do
    local piece = files:get(name .. "/zst/" .. tostring(#pieces))
    if piece == nil then break end
    pieces[#pieces + 1] = piece.data
  end
  local data, bad = Compress.decode("zstd", table.concat(pieces))
  if data == nil then return nil, bad end
  return { index = index.data, data = data }
end

--- What the site is made of: the files that this program carries. Each program is unpacked once.
local function source_of(): Site.Source
  local files = Assets.embedded()
  local programs: mut {string: Parts.Laid} = {}
  local sealed = files:get(SEALED)
  return {
    book = function(): (string) | (nil, Failure)
      local book, why = files:get("book.json")
      if book == nil then return nil, why end
      return book.data
    end,
    file = function(path: string): (Site.File) | (nil, Failure)
      local program, name = path:match("^(%l+)/([^/]+)$")
      if program ~= nil and name ~= nil and PROGRAMS[program] == true then
        local parts, unread = programs[program], nil
        if parts == nil then
          parts, unread = program_of(files, program)
          if parts == nil then return nil, unread end
          programs[program] = parts
        end
        local data, none = Parts.file(parts, name)
        if data == nil then return nil, none end
        return { type = Mime.of(name), data = data }
      end
      local found, why = files:get(path)
      if found == nil then return nil, why end
      if path == "index.html" and sealed ~= nil then
        -- The page asks for the key of the desktop that is in here.
        local page = found.data:gsub("<html ", '<html data-carries="' .. Hash.hex_sha256(sealed.data):sub(1, 16) .. '" ', 1)
        return { type = found.type, data = page }
      end
      return { type = found.type, data = found.data, gzip = found.gzip }
    end,
  }
end

--- Serves the desktop until a signal stops it.
local function serve(line: Flags.Parsed): integer
  local typed = line.values["--listen"]!
  local bytes, port = Ip.endpoint(typed)
  if bytes == nil then
    say("--listen takes an address and a port, such as 127.0.0.1:8088, not " .. typed)
    return Flags.REFUSED
  end
  local ok, why = Server.serve{
    listeners = { Net.tcp(Ip.text(bytes), port) },
    limits = { body_bytes = 1 },
    handle = Site.answering(source_of(), say),
    on_ready = function(_: {Net.Address}, _: Net.Server)
      say("the desktop is at http://" .. Site.named(typed) .. "/ (Ctrl-C stops it)")
    end,
    on_error = say,
  }
  if ok ~= nil then return 0 end
  say(tostring(why))
  return Flags.UNDONE
end

local COMMANDS <const>: {string: Flags.Command} = {
  serve = {
    about = "serve the desktop, for a browser on this machine",
    usage = "[--listen address:port]",
    spec = { ["--listen"] = { value = "address:port", default = "127.0.0.1:8088", about = "where to listen, on this machine" } },
    run = serve,
  },
}

return function(argv: {string}): integer
  return Flags.main(argv, COMMANDS, "use")
end
