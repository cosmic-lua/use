--- The record of faults and ideas as files, at /mnt/bugs. The file `README` there lists the files. A service keeps them in a database of its own.
---
--- Other machines can mount it too. The name of the user says who calls: a program of this machine has the number of its process, and another machine the
--- name that the tailnet has for it. The service does not look for the texts of another machine on the disk of this one.
---
--- A bug has a conversation, pointers to the texts that it is about, as a mark has one (lib/marks.tl), and files such as an image of the screen.

local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local Dumps = require("lib.dumps")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Marks = require("lib.marks")
local Pins = require("lib.pins")
local Quote = require("lib.quote")
local Rand = require("cosmic.rand")
local Service = require("cosmic.service")
local Shape = require("cosmic.shape")
local Sqlite = require("cosmic.sqlite")
local String = require("cosmic.string")
local Time = require("cosmic.time")

--- The file `README`, which lists the files.
local README <const> = [[
Your feedback as files: faults, ideas and wishes, with the texts and the images that they are about.

You or an agent can record something here when you notice it, and a program or an agent can read it later. It stays in the machine that runs the service, and goes nowhere else. The socket of the service is /srv/bugs, and [other machines can mount it](#from-another-machine).

```sh
cd /mnt/bugs
cat index                                         # a line of JSON for each open bug
echo '{"text": "The table is cut off"}' > new
echo '{"text": "Wrong sum", "about": [{"path": "/machine/plan.md", "on": {"quote": "two cups"}}]}' > new
cp ~/shot.png k3x9a7bq/files/                     # attaches a file
cp /mnt/snarf/image/png k3x9a7bq/files/shot.png   # attaches the image that you copied
echo 'only in a narrow window' >> k3x9a7bq/said   # adds to it as the person
echo 'fixed' >> k3x9a7bq/as/+Claude               # adds to it as +Claude
echo state closed > k3x9a7bq/ctl                  # it goes to archive/
rm -r k3x9a7bq                                    # deletes it
```

In a tag, `Bugs` shows them, and `Bugs add "The table is cut off"` records one about that window and the words that you selected there. `Bugs --help` has the rest.

## all bugs

- `index` has a line of JSON for each open bug, the oldest first.
- `archive/` has the closed bugs: a folder for each, and `archive/index` with their lines. If you open a bug again or add a text to it, it goes back to the others.
- `new` takes one bug as JSON. If you keep the file open, a read then gives its id: `exec 3<> new; echo '{...}' >&3; read id <&3`.
- `event` prints a line of JSON for each change, such as `{"id":"k3x9a7bq","op":"said","by":"+Claude","text":"fixed"}`. `op` is `new`, `said`, `file` (a file was attached or deleted, with its `name`), `closed`, `open` or `del`. A read waits for the next change. To miss nothing, open `event` before you read `index`.

## one bug

A bug has an id, such as `k3x9a7bq`, and a folder of that name. The folder `ID/` keeps working after you close the bug, but the listing leaves it out.

- `bug` is the bug as a line of JSON, the same as in `index`.
- `said` has the conversation, a line of JSON for each text. What you write is one more text, and it opens a closed bug again.
- `as/NAME` is `said` for the one called NAME. The name is a label, and nothing checks it.
- `files/` takes any file, such as an image or a log. A file with the same name replaces the one before. `rm` deletes one.
- `ctl` takes `state closed` and `state open`.

## from another machine

One machine can keep the bugs of all, as with [each service](/use/guide/12-connections.md). `Bugs add` then records there.

What comes from another machine has the login name of its caller as `by`, if it gives no other name. Its files are not on this machine, so the service keeps a point `on` as it came: write the `quote`, and attach the file if it matters.

## the fields

In what you write to `new`, only `text` is necessary:

- `text` is the first text of the conversation.
- `about` is a list of the texts that the bug is about. Each has a `path`, which is the whole path, and can have a point `on` in the text, as [a mark](/mnt/marks/README) has it: `{"quote": "two cups"}`, `{"line": 12}` or both. Without `on`, it is about the whole file or folder. The text of a window that has no file is `/mnt/acme/ID/body`.
- `by` is the name of the agent that records it. The person at this machine has none.

The bug that you read also has these:

- `state` is `open` or `closed`, and `at` is when it was recorded.
- `on` is complete for a file of this machine: `offset`, `line`, `quote`, `before` and `after`. So the words are still there if the text changes later.
- `dump`, beside a `path`, is the path of that file as it was at that time, such as `/n/dump/2026/1231/machine/plan.md`, if its disk keeps earlier files.
- `from`, beside a `path`, is the login name of another machine, if the path is one there.
- `said` is the conversation.
- `files` has the `name` and the `size` of each attached file.
]]

local record Bugs
  --- A text that a bug is about. Without a point, it is the whole file or folder.
  record About
    path: string
    on?: Quote.Spot
    --- The path of the file as it was at that time (lib/dumps.tl), if its disk keeps the earlier ones.
    dump?: string
    --- The user of another machine, if the path is one there.
    from?: string
  end
  record Attached
    name: string
    size: integer
  end
  --- A bug, as each line of JSON has it.
  record Bug
    id: string
    state: Pins.State
    at: string
    by?: string
    about: {About}
    files: {Attached}
    said: {Pins.Said}
  end
  --- What a program writes for a text that a bug is about.
  record Ref
    path: string
    on?: Quote.Spot
  end
  --- What a program writes for a bug.
  record Draft
    text: string
    by?: string
    about?: {Ref}
  end
  --- The service. `close` closes its database.
  record Open
    at: Service.At
    close: function(): (true) | (nil, Failure)
  end
  --- The folder of the files.
  AT: string
end

Bugs.AT = "/mnt/bugs"

local DRAFT <const> = Shape.record_of("Bugs.Draft"):strict()
--- The part of a bug that its row has as JSON.
local record Refs
  about: {Bugs.About}
end
local REFS <const> = Shape.record_of("Refs")
local STEPS <const>: {Sqlite.Migration} = { [[
CREATE TABLE bugs (number INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, state TEXT NOT NULL, made INTEGER NOT NULL, author TEXT, refs TEXT NOT NULL);
CREATE INDEX bugs_states ON bugs (state);
CREATE TABLE said (number INTEGER PRIMARY KEY, bug TEXT NOT NULL REFERENCES bugs (id), made INTEGER NOT NULL, author TEXT, text TEXT NOT NULL);
CREATE INDEX said_bugs ON said (bug);
CREATE TABLE files (bug TEXT NOT NULL REFERENCES bugs (id), name TEXT NOT NULL, data BLOB NOT NULL, PRIMARY KEY (bug, name));
]] }

local function time_of(ns: integer): string
  return Time.format_rfc3339((ns // 1000000000) * 1000000000)
end
--- Returns `value` for a column that can be empty.
local function given(value?: string): Sqlite.Param
  return if value ~= nil then value else Sqlite.NULL end
end
local function gone(id: string): Failure
  return Failure.new("the bug " .. id .. " was deleted")
end
--- Returns the folder `at`, in which `rm` takes away what has a name by `remove`.
local function shrinks(at: Service.At, remove: function(name: string): (true) | (nil, Failure)): Service.At
  return function(path: string, user: string): Directory.File?
    local file = at(path, user)
    if path ~= "" or file == nil then return file end
    return { names = file.names, remove = remove }
  end
end

--- Opens the bugs in the database file `path`, in a task of [`Poll.run`]. Makes the file if it is missing. `keep` takes the path of a text that a bug is about,
--- and returns the path where that text stays as it is now, or nil and a Failure if it does not stay: the bug is made all the same.
function Bugs.open(path: string, keep?: function(path: string): (string) | (nil, Failure)): (Bugs.Open) | (nil, Failure)
  local made, unmade = Fs.mkdirs(Fs.dirname(path), 0x1c0)
  if made == nil then return nil, unmade end
  -- Only this service opens the database, and a page allows a write-ahead log only so.
  local db, unopened = Sqlite.open(path, { writable = true, exclusive = true, mode = 0x180, wal = true, synchronous = "normal" })
  if db == nil then return nil, unopened end
  local version, old = db:migrate(STEPS)
  if version == nil then
    local _, _ = db:close()
    return nil, old
  end
  local changes = Service.changes()

  --- Says in `event` that `by` said `text`.
  local function told(id: string, op: string, by: string?, text: string)
    local more: mut {string: Json.Value} = { text = text }
    if by ~= nil then more["by"] = by end
    changes:tell(id, op, more)
  end

  --- Returns the bug in `row`, which has the columns id, state, made, author and refs.
  local function read_bug(row: Sqlite.Row): Bugs.Bug
    local id = row:text(1)
    local said = assert(db:map("SELECT made, author, text FROM said WHERE bug = ?1 ORDER BY number", { id }, function(one: Sqlite.Row): Pins.Said
      return { at = time_of(one:integer(1)), by = one:as_text(2), text = one:text(3) }
    end))
    local files = assert(db:map("SELECT name, length(data) FROM files WHERE bug = ?1 ORDER BY name", { id }, function(one: Sqlite.Row): Bugs.Attached
      return { name = one:text(1), size = one:integer(2) }
    end))
    return {
      id = id, state = if row:text(2) == "closed" then "closed" else "open" end, at = time_of(row:integer(3)), by = row:as_text(4),
      about = Json.array(assert(REFS:decode_into(row:text(5))).about), files = Json.array(files), said = Json.array(said),
    }
  end

  --- Returns a line of JSON for each bug that `where` selects.
  local function lines(where: string, value: string): ({string}) | (nil, Failure)
    return db:map("SELECT id, state, made, author, refs FROM bugs WHERE " .. where .. " ORDER BY number", { value }, function(row: Sqlite.Row): string
      return assert(Json.encode_any(read_bug(row))) .. "\n"
    end)
  end

  --- Returns the state of the bug `id`.
  local function state_of(id: string): (string) | (nil, Failure)
    local row, unread = db:one("SELECT state FROM bugs WHERE id = ?1", { id })
    if row == nil then return nil, unread or gone(id) end
    return row:text(1)
  end

  --- Opens or closes the bug `id`.
  local function set(id: string, state: string): (true) | (nil, Failure)
    local was, unread = state_of(id)
    if was == nil then return nil, unread end
    if was == state then return true end
    local ok, why = db:run("UPDATE bugs SET state = ?2 WHERE id = ?1", { id, state })
    if ok == nil then return nil, why end
    changes:tell(id, state, {})
    return true
  end

  --- Adds what `by` says to the bug `id`, and opens it again if it is closed.
  local function say(id: string, by: string?, text: string): (true) | (nil, Failure)
    local words = String.trim(String.as_utf8(text))
    if words == "" then return true end
    local was = ""
    local ok, why = db:transact(function(): (true) | (nil, Failure)
      local state, unread = state_of(id)
      if state == nil then return nil, unread end
      was = state
      local opened, unset = db:run("UPDATE bugs SET state = 'open' WHERE id = ?1", { id })
      if opened == nil then return nil, unset end
      return db:run("INSERT INTO said (bug, made, author, text) VALUES (?1, ?2, ?3, ?4)", { id, Clock.now_ns(), given(by), words })
    end)
    if ok == nil then return nil, why end
    if was == "closed" then changes:tell(id, "open", {}) end
    told(id, "said", by, words)
    return true
  end

  --- Deletes the bug `id` with its conversation and its files.
  local function delete(id: string): (true) | (nil, Failure)
    local there, unread = state_of(id)
    if there == nil then return nil, unread end
    local ok, why = db:transact(function(): (true) | (nil, Failure)
      for _, line in ipairs({ "DELETE FROM said WHERE bug = ?1", "DELETE FROM files WHERE bug = ?1", "DELETE FROM bugs WHERE id = ?1" }) do
        local cut, uncut = db:run(line, { id })
        if cut == nil then return nil, uncut end
      end
      return true
    end)
    if ok == nil then return nil, why end
    changes:tell(id, "del", {})
    return true
  end

  --- Returns what `ref` is about. `who` is the user of another machine, where the path is. Without it, the text is here, and the bug has it as it is now.
  local function about(ref: Bugs.Ref, who?: string): (Bugs.About) | (nil, Failure)
    if ref.path:sub(1, 1) ~= "/" then
      return nil, Failure.new("path: write the whole path, such as /machine/plan.md")
    end
    local its_path = Pins.path(ref.path)
    if who ~= nil then return { path = its_path, on = ref.on, from = who } end
    local on: Quote.Spot? = nil
    if ref.on ~= nil then
      local found, why = Marks.point(its_path, ref.on!)
      if found == nil then return nil, why end
      on = { offset = found.offset, line = found.line, quote = found.quote, before = found.before, after = found.after, box = found.box }
    end
    local dump: string? = nil
    if keep ~= nil then
      local kept, _ = keep(its_path)
      dump = kept
    end
    return { path = its_path, on = on, dump = dump }
  end

  --- Makes the bug that `text` has as JSON, and returns its id. `who` is the user of another machine, or nil for this one.
  local function make(text: string, who?: string): (string) | (nil, Failure)
    local draft, wrong = DRAFT:decode_into(text)
    if draft == nil then return nil, wrong end
    local words = String.trim(draft.text)
    if words == "" then return nil, Failure.new("text: write what is wrong, or what you wish") end
    local refs: mut {Bugs.About} = {}
    for i, ref in ipairs(draft.about or {}) do
      local one, why = about(ref, who)
      if one == nil then return nil, why end
      refs[i] = one
    end
    local id, now, by = assert(Rand.id()), Clock.now_ns(), draft.by or who
    local its: Refs = { about = Json.array(refs) }
    local ok, why = db:transact(function(): (true) | (nil, Failure)
      local put, unput = db:run("INSERT INTO bugs (id, state, made, author, refs) VALUES (?1, 'open', ?2, ?3, ?4)", { id, now, given(by), assert(Json.encode_any(its)) })
      if put == nil then return nil, unput end
      return db:run("INSERT INTO said (bug, made, author, text) VALUES (?1, ?2, ?3, ?4)", { id, now, given(by), words })
    end)
    if ok == nil then return nil, why end
    told(id, "new", by, words)
    return id
  end

  --- Returns the attached files of the bug `id`.
  local function files(id: string): Service.At
    local function names(): ({string}) | (nil, Failure)
      return db:map("SELECT name FROM files WHERE bug = ?1 ORDER BY name", { id }, function(row: Sqlite.Row): string
        return row:text(1)
      end)
    end
    return shrinks(Service.files({
      names = names,
      read = function(name: string): (string | false) | (nil, Failure)
        local row, unread = db:one("SELECT data FROM files WHERE bug = ?1 AND name = ?2", { id, name })
        if row == nil then
          if unread ~= nil then return nil, unread end
          return false
        end
        return row:bytes(1)
      end,
      write = function(name: string, bytes: string): (true) | (nil, Failure)
        local there, unread = state_of(id)
        if there == nil then return nil, unread end
        local ok, why = db:run("INSERT OR REPLACE INTO files (bug, name, data) VALUES (?1, ?2, ?3)", { id, name, Sqlite.blob(bytes) })
        if ok == nil then return nil, why end
        changes:tell(id, "file", { name = name })
        return true
      end,
    }), function(name: string): (true) | (nil, Failure)
      local ok, why = db:run("DELETE FROM files WHERE bug = ?1 AND name = ?2", { id, name })
      if ok == nil then return nil, why end
      if db:changes() == 0 then return nil, Failure.new("there is no file " .. name) end
      changes:tell(id, "file", { name = name })
      return true
    end)
  end

  --- Returns the files of the bug `id` for the user `who`.
  local function files_of(id: string, who?: string): Service.At
    local function said(): (string) | (nil, Failure)
      local all, why = db:map("SELECT id, state, made, author, refs FROM bugs WHERE id = ?1", { id }, read_bug)
      if all == nil then return nil, why end
      if all[1] == nil then return nil, gone(id) end
      local out: mut {string} = {}
      for i, one in ipairs(all[1]!.said) do
        out[i] = assert(Json.encode_any(one)) .. "\n"
      end
      return table.concat(out)
    end
    return Service.folder({
      bug = Service.file({ read = function(): (string) | (nil, Failure)
        local all, why = lines("id = ?1", id)
        if all == nil then return nil, why end
        if all[1] == nil then return nil, gone(id) end
        return all[1]!
      end }),
      ctl = Service.control(function(): (string) | (nil, Failure)
        local state, why = state_of(id)
        if state == nil then return nil, why end
        return "state " .. state .. "\n"
      end, { state = function(value: string): (true) | (nil, Failure)
        if value ~= "open" and value ~= "closed" then
          return nil, Failure.new("write `state open` or `state closed`")
        end
        return set(id, value)
      end }),
      said = Service.posts(said, function(text: string): (true) | (nil, Failure)
        return say(id, who, text)
      end),
      as = Service.folder({}, {
        names = function(): ({string}) | (nil, Failure)
          return db:map("SELECT DISTINCT author FROM said WHERE bug = ?1 AND author IS NOT NULL ORDER BY author", { id }, function(row: Sqlite.Row): string
            return row:text(1)
          end)
        end,
        find = function(name: string): Service.At
          return Service.posts(said, function(text: string): (true) | (nil, Failure)
            return say(id, String.as_utf8(name), text)
          end)
        end,
      }),
      files = files(id),
    })
  end

  --- Returns a folder with the bugs in `state`: `index` has a line for each, and each has its folder. `parts` are the other files. With `finds_all`,
  --- the folders of the other bugs are there too, and only the listing leaves them out.
  local function folder(state: Pins.State, finds_all: boolean, who: string?, parts: mut {string: Service.At}): Service.At
    parts["index"] = Service.file({ read = function(): (string) | (nil, Failure)
      local all, why = lines("state = ?1", state)
      if all == nil then return nil, why end
      return table.concat(all)
    end })
    return shrinks(Service.folder(parts, {
      names = function(): ({string}) | (nil, Failure)
        return db:map("SELECT id FROM bugs WHERE state = ?1 ORDER BY number", { state }, function(row: Sqlite.Row): string
          return row:text(1)
        end)
      end,
      find = function(id: string): Service.At?
        local row, unread = db:one("SELECT state FROM bugs WHERE id = ?1", { id })
        if row == nil and unread ~= nil then error(tostring(unread), 0) end
        if row == nil or not (finds_all or row:text(1) == state) then return nil end
        return files_of(id, who)
      end,
    }), delete)
  end

  --- Returns the folder for the user `who` of another machine, or for this machine if it is nil.
  local function all(who?: string): Service.At
    return folder("open", true, who, {
      README = Service.readme(README),
      new = Service.exchange(function(text: string): (Service.Log) | (nil, Failure)
        local id, why = make(text, who)
        if id == nil then return nil, why end
        local log = Service.log()
        log:append(id .. "\n")
        log:finish()
        return log
      end, function(): Service.Log? return nil end),
      event = Service.file(changes:event()),
      archive = folder("closed", false, who, {}),
    })
  end
  local here = all()
  return {
    at = function(name: string, user: string): Directory.File?
      -- A program of this machine gives the number of its process.
      return if user:find("^%d*$") ~= nil then here(name, user) else all(user)(name, user) end
    end,
    close = function(): (true) | (nil, Failure) return db:close() end,
  }
end

--- Serves them as the service `bugs` until a signal comes ([`Service.run`]), from the database in the folder of the machine's state.
function Bugs.run(): (true) | (nil, Failure)
  local open: Bugs.Open? = nil
  return Service.run("bugs", function(): (Service.At) | (nil, Failure)
    local opened, why = Bugs.open(assert(Fs.state_dir("cosmic")) .. "/bugs.db", Dumps.keep)
    if opened == nil then return nil, why end
    open = opened
    return opened.at
  end, function()
    if open ~= nil then local _, _ = open!.close() end
  end)
end

return Bugs
