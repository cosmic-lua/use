--- The history of the clipboard: what was copied, cut or pasted in this machine, for the files of lib/snarf.tl. It is a database in the data folder of
--- the person. What was copied in other programs is not here, unless the person pasted it into a window.
---
--- The same content is here once. If it is copied again, it becomes the newest one, and keeps its id.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Hash = require("cosmic.hash")
local Ids = require("lib.ids")
local Json = require("cosmic.json")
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

local TABLES <const> = [[
  CREATE TABLE IF NOT EXISTS copy (n INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, at INTEGER NOT NULL, how TEXT NOT NULL, digest TEXT NOT NULL UNIQUE) STRICT;
  CREATE TABLE IF NOT EXISTS form (copy TEXT NOT NULL, type TEXT NOT NULL, data BLOB NOT NULL, PRIMARY KEY (copy, type)) STRICT;
]]

local opened: Sqlite.Handle? = nil
--- The ids of all copies. The files ask for them at each look, and the history can be long.
local ids: mut {string: true} = {}
--- Returns the database. It is opened at the first use, because the page starts faster without it.
local function database(): (Sqlite.Handle) | (nil, Failure)
  local before = opened
  if before ~= nil then return before end
  local folder, unmade = Fs.data_dir("cosmic")
  if folder == nil then return nil, unmade end
  local db, why = Sqlite.open(folder .. "/snarf.db", { writable = true, mode = 0x180 })
  if db == nil then return nil, why end
  local ok, untabled = db:exec(TABLES)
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
  local db, unopened = database()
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
  local newest, unread = db:rows("SELECT copy.id, digest, data FROM copy LEFT JOIN form ON copy = id AND type = 'text/plain' ORDER BY n DESC LIMIT 1")
  if newest == nil then return nil, unread end
  local last = newest[1]
  -- A paste of the newest copy is not a new one, also if the window took only its text.
  if last ~= nil and (last:text(2) == digest or (how == "paste" and not last:null(3) and last:bytes(3) == forms["text/plain"])) then
    return false
  end
  local id = Ids.new()
  local ok, why = db:transact(function(): (true) | (nil, Failure)
    local now = Clock.now_ns() // 1000000000
    local there, unfound = db:rows("SELECT id FROM copy WHERE digest = ?1", { digest })
    if there == nil then return nil, unfound end
    if there[1] ~= nil then
      id = there[1]!:text(1)
      local moved, unmoved = db:run("UPDATE copy SET n = (SELECT max(n) + 1 FROM copy), at = ?2, how = ?3 WHERE id = ?1", { id, now, how })
      if moved == nil then return nil, unmoved end
      return true
    end
    local made, unmade = db:run("INSERT INTO copy (id, at, how, digest) VALUES (?1, ?2, ?3, ?4)", { id, now, how, digest })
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
end

--- Returns the log: a line of JSON for each copy, the newest last.
function Snarfs.log(): (string) | (nil, Failure)
  local db, unopened = database()
  if db == nil then return nil, unopened end
  local all, why = lines(db, "", {})
  if all == nil then return nil, why end
  return table.concat(all)
end

--- Returns the ids of all copies, the newest last.
function Snarfs.ids(): ({string}) | (nil, Failure)
  local db, unopened = database()
  if db == nil then return nil, unopened end
  return db:map("SELECT id FROM copy ORDER BY n", nil, function(row: Sqlite.Row): string
    return row:text(1)
  end)
end

--- Returns whether `name` is the id of a copy.
function Snarfs.has(name: string): boolean
  -- The name of a type, such as `text`, has no digit, and does not open the database.
  return name:find("^%l[%l%d]*%d[%l%d]*$") ~= nil and database() ~= nil and ids[name] == true
end

--- Returns the types of the copy `id`. There are none if there is no such copy.
function Snarfs.types(id: string): ({string}) | (nil, Failure)
  local db, unopened = database()
  if db == nil then return nil, unopened end
  return db:map("SELECT type FROM form WHERE copy = ?1 ORDER BY type", { id }, function(row: Sqlite.Row): string
    return row:text(1)
  end)
end

--- Returns the bytes of the copy `id` by type: of all forms, or only of `name`.
function Snarfs.forms(id: string, name?: string): ({string: string}) | (nil, Failure)
  local db, unopened = database()
  if db == nil then return nil, unopened end
  local out: mut {string: string} = {}
  local rows, why = db:rows("SELECT type, data FROM form WHERE copy = ?1 AND type = ifnull(?2, type)", { id, name or Sqlite.NULL })
  if rows == nil then return nil, why end
  for _, row in ipairs(rows) do
    out[row:text(1)] = row:bytes(2)
  end
  return out
end

--- Deletes the copy `id`.
function Snarfs.remove(id: string): (true) | (nil, Failure)
  local db, unopened = database()
  if db == nil then return nil, unopened end
  local ok, why = db:transact(function(): (true) | (nil, Failure)
    for _, sql in ipairs({ "DELETE FROM form WHERE copy = ?1", "DELETE FROM copy WHERE id = ?1" }) do
      local done, undone = db:run(sql, { id })
      if done == nil then return nil, undone end
    end
    return true
  end)
  if ok == nil then return nil, why end
  ids[id] = nil
  return true
end

--- Closes the database.
function Snarfs.close()
  if opened ~= nil then
    local _, _ = opened!:close()
    opened = nil
  end
end

return Snarfs
