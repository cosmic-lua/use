--- The history of the clipboard: what was copied, cut or pasted in this machine, for the files of lib/snarf.tl. It is the database ~/.cache/snarf.db, as
--- no snapshot (lib/dumps.tl) has the files there: one would keep a pasted password that is deleted here. What was copied in other programs is not here, unless the person pasted it into a window.
---
--- The same content is here once. If it is copied again, it becomes the newest one, and keeps its id.
---
--- A paste can be a password, so it stays for one day. What was also copied here stays.

local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Hash = require("cosmic.hash")
local Ids = require("lib.ids")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Sqlite = require("cosmic.sqlite")
local String = require("cosmic.string")
local Time = require("cosmic.time")

local record Snarfs
  --- How something came into the history: the person copied or pasted it in a window (a cut is a copy), or a program wrote it to the clipboard.
  enum How
    "copy"
    "paste"
    "program"
  end
end

--- The time that a paste stays, in seconds.
local DAY <const> = 24 * 60 * 60

local DB <const> = Own.HOME .. "/.cache/snarf.db"

local TABLES <const> = [[
  CREATE TABLE IF NOT EXISTS copy (n INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, at INTEGER NOT NULL, how TEXT NOT NULL, digest TEXT NOT NULL UNIQUE) STRICT;
  CREATE TABLE IF NOT EXISTS form (copy TEXT NOT NULL, type TEXT NOT NULL, data BLOB NOT NULL, PRIMARY KEY (copy, type)) STRICT;
]]

--- The codes of SQLite for a failed read or write of a file, and for a file that it cannot open.
local SQLITE_IOERR <const> = 10
local SQLITE_CANTOPEN <const> = 14

--- Held by the task that uses the database.
local turn <const> = Poll.lock("another task reads the history of the clipboard")

--- Runs `work`, and again for five seconds while the disk does not answer. In a page, a database fails at once while another task of this program
--- waits for the disk. The calls take turns, so what is copied first also comes first here. This goes away when cosmic lets the database wait too.
local function again<T is Some>(work: function(): (T) | (nil, Failure)): (T) | (nil, Failure)
  local ends <const> = Clock.monotonic_ns() + 5000000000
  local held, unheld = turn:acquire()
  if held == nil then return nil, unheld end
  local _ <close> = Defer.new(function() turn:release() end)
  while true do
    local got, why = work()
    if got ~= nil then return got end
    local code = (why.code or 0) & 0xff
    if (code ~= SQLITE_IOERR and code ~= SQLITE_CANTOPEN) or Clock.monotonic_ns() > ends then
      return nil, why
    end
    local slept, ended = Clock.sleep(Clock.ms(20))
    if slept == nil then return nil, ended end
  end
end

local opened: Sqlite.Handle? = nil
--- The ids of all copies. The files ask for them at each look, and the history can be long.
local ids: mut {string: true} = {}
--- Returns the database. It is opened at the first use, because the page starts faster without it.
local function database(): (Sqlite.Handle) | (nil, Failure)
  local before = opened
  if before ~= nil then return before end
  local made, unmade = Fs.mkdirs(Fs.dirname(DB))
  if made == nil then return nil, unmade end
  local db, why = Sqlite.open(DB, { writable = true, mode = 0x180 })
  if db == nil then return nil, why end
  -- What is deleted, such as a pasted password, must also leave the file.
  local ok, untabled = db:exec("PRAGMA secure_delete = ON;" .. TABLES)
  if ok == nil then
    local _, _ = db:close()
    return nil, untabled
  end
  local all, unread = db:map("SELECT id FROM copy", nil, function(row: Sqlite.Row): string
    return row:text(1)
  end)
  if all == nil then
    local _, _ = db:close()
    return nil, unread
  end
  ids = {}
  for _, id in ipairs(all) do
    ids[id] = true
  end
  opened = db
  return db
end

--- Deletes the copies `gone`.
local function delete(db: Sqlite.Handle, gone: {string}): (true) | (nil, Failure)
  if #gone == 0 then return true end
  local ok, why = db:transact(function(): (true) | (nil, Failure)
    for _, id in ipairs(gone) do
      for _, sql in ipairs({ "DELETE FROM form WHERE copy = ?1", "DELETE FROM copy WHERE id = ?1" }) do
        local done, undone = db:run(sql, { id })
        if done == nil then return nil, undone end
      end
    end
    return true
  end)
  if ok == nil then return nil, why end
  for _, id in ipairs(gone) do
    ids[id] = nil
  end
  return true
end

--- Returns the time now, in seconds since 1970.
local function now(): integer
  return Clock.now_ns() // 1000000000
end

--- Returns the database without the pastes that are too old.
local function pruned(): (Sqlite.Handle) | (nil, Failure)
  local db, unopened = database()
  if db == nil then return nil, unopened end
  local late, unfound = db:map("SELECT id FROM copy WHERE how = 'paste' AND at <= ?1", { now() - DAY }, function(row: Sqlite.Row): string
    return row:text(1)
  end)
  if late == nil then return nil, unfound end
  local ok, why = delete(db, late)
  if ok == nil then return nil, why end
  return db
end

--- Deletes the pastes that are too old, if there is a history.
function Snarfs.prune(): (true) | (nil, Failure)
  return again(function(): (true) | (nil, Failure)
    if opened == nil and Fs.stat(DB) == nil then return true end
    local db, why = pruned()
    if db == nil then return nil, why end
    return true
  end)
end

--- Returns the first line with words, short enough for a list.
local function first_words(text: string): string
  local line = String.trim(text:match("[^\r\n]*%S[^\r\n]*") or "")
  local cut = utf8.offset(line, 81)
  return if cut ~= nil and cut <= #line then line:sub(1, cut - 1) .. "…" else line end
end

--- Returns the lines of the log for the copies that `where` selects, the newest last.
local function lines(db: Sqlite.Handle, where: string, values: {Sqlite.Param}): ({string}) | (nil, Failure)
  return db:map([[SELECT id, at, how, (SELECT group_concat(type, ' ' ORDER BY type) FROM form WHERE copy = id),
      (SELECT substr(data, 1, 4000) FROM form WHERE copy = id AND type = 'text/plain')
    FROM copy ]] .. where .. " ORDER BY n", values, function(row: Sqlite.Row): string
      local types: mut {string} = {}
      for name in row:text(4):gmatch("%S+") do
        types[#types + 1] = name
      end
      local one: mut {string: Json.Value} = { id = row:text(1), at = Time.format_rfc3339(row:integer(2) * 1000000000), how = row:text(3), types = types }
      if not row:null(5) then one["text"] = first_words(String.as_utf8(row:bytes(5))) end
      return assert(Json.encode(one)) .. "\n"
    end)
end

--- Adds `forms`, the bytes by type, as the newest copy. Returns its line of the log, or false if it is the newest one already.
function Snarfs.add(how: Snarfs.How, forms: {string: string}): (string | false) | (nil, Failure)
  return again(function(): (string | false) | (nil, Failure)
    local db, unopened = pruned()
    if db == nil then return nil, unopened end
    local types: mut {string} = {}
    for name in pairs(forms) do
      types[#types + 1] = name
    end
    table.sort(types)
    local whole: mut {string} = {}
    for _, name in ipairs(types) do
      whole[#whole + 1] = ("%s %d\n"):format(name, #forms[name]!)
      whole[#whole + 1] = forms[name]!
    end
    local digest = Hash.hex_sha256(table.concat(whole))
    local newest, unread = db:rows("SELECT how, digest, data FROM copy LEFT JOIN form ON copy = id AND type = 'text/plain' ORDER BY n DESC LIMIT 1")
    if newest == nil then return nil, unread end
    local last = newest[1]
    -- A paste of the newest copy is not a new one, also if the window took only its text. A copy of the newest paste makes it stay.
    if last ~= nil and (how == "paste" or last:text(1) ~= "paste") and (last:text(2) == digest or (how == "paste" and not last:null(3) and last:bytes(3) == forms["text/plain"])) then
      return false
    end
    local id = Ids.new()
    local ok, why = db:transact(function(): (true) | (nil, Failure)
      local there, unfound = db:rows("SELECT id FROM copy WHERE digest = ?1", { digest })
      if there == nil then return nil, unfound end
      if there[1] ~= nil then
        id = there[1]!:text(1)
        local moved, unmoved = db:run("UPDATE copy SET n = (SELECT max(n) + 1 FROM copy), at = ?2, how = iif(?3 = 'paste', how, ?3) WHERE id = ?1", { id, now(), how })
        if moved == nil then return nil, unmoved end
        return true
      end
      local made, unmade = db:run("INSERT INTO copy (id, at, how, digest) VALUES (?1, ?2, ?3, ?4)", { id, now(), how, digest })
      if made == nil then return nil, unmade end
      for _, name in ipairs(types) do
        local stored, unstored = db:run("INSERT INTO form (copy, type, data) VALUES (?1, ?2, ?3)", { id, name, Sqlite.blob(forms[name]!) })
        if stored == nil then return nil, unstored end
      end
      return true
    end)
    if ok == nil then return nil, why end
    ids[id] = true
    local line, unlisted = lines(db, "WHERE id = ?1", { id })
    if line == nil then return nil, unlisted end
    return line[1]!
  end)
end

--- Returns the log: a line of JSON for each copy, the newest last.
function Snarfs.log(): (string) | (nil, Failure)
  return again(function(): (string) | (nil, Failure)
    local db, unopened = pruned()
    if db == nil then return nil, unopened end
    local all, why = lines(db, "", {})
    if all == nil then return nil, why end
    return table.concat(all)
  end)
end

--- Returns the ids of all copies, the newest last.
function Snarfs.ids(): ({string}) | (nil, Failure)
  return again(function(): ({string}) | (nil, Failure)
    local db, unopened = pruned()
    if db == nil then return nil, unopened end
    return db:map("SELECT id FROM copy ORDER BY n", nil, function(row: Sqlite.Row): string
      return row:text(1)
    end)
  end)
end

--- Returns whether `name` is the id of a copy.
function Snarfs.has(name: string): boolean
  -- The name of a type, such as `text`, has no digit, and does not open the database.
  return name:find("^%l[%l%d]*%d[%l%d]*$") ~= nil and again(database) ~= nil and ids[name] == true
end

--- Returns the types of the copy `id`. There are none if there is no such copy.
function Snarfs.types(id: string): ({string}) | (nil, Failure)
  return again(function(): ({string}) | (nil, Failure)
    local db, unopened = pruned()
    if db == nil then return nil, unopened end
    return db:map("SELECT type FROM form WHERE copy = ?1 ORDER BY type", { id }, function(row: Sqlite.Row): string
      return row:text(1)
    end)
  end)
end

--- Returns the bytes of the copy `id` by type: of all forms, or only of `name`.
function Snarfs.forms(id: string, name?: string): ({string: string}) | (nil, Failure)
  return again(function(): ({string: string}) | (nil, Failure)
    local db, unopened = pruned()
    if db == nil then return nil, unopened end
    local out: mut {string: string} = {}
    local rows, why = db:rows("SELECT type, data FROM form WHERE copy = ?1 AND type = ifnull(?2, type)", { id, name or Sqlite.NULL })
    if rows == nil then return nil, why end
    for _, row in ipairs(rows) do
      out[row:text(1)] = row:bytes(2)
    end
    return out
  end)
end

--- Deletes the copy `id`.
function Snarfs.remove(id: string): (true) | (nil, Failure)
  return again(function(): (true) | (nil, Failure)
    local db, unopened = database()
    if db == nil then return nil, unopened end
    return delete(db, { id })
  end)
end

--- Closes the database.
function Snarfs.close()
  if opened ~= nil then
    local _, _ = opened!:close()
    opened = nil
  end
end

return Snarfs
