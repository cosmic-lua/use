--- The marks on texts as files, at /mnt/marks: comments, and what a person or a program draws. guide/marks.md lists the files. A service keeps the marks
--- in a database of its own, and nothing is written beside a text.
---
--- A mark is a pointer to a path at a time, with the words that it is about (lib/quote.tl). Nothing follows a file: `mv` and `cp` do nothing for its marks,
--- and a change of the text does nothing for them either. The reader looks for the words in the text of now, by [`Quote.find`].

local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local type Drawing = require("lib.drawing")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Quote = require("lib.quote")
local Rand = require("cosmic.rand")
local Service = require("cosmic.service")
local Shape = require("cosmic.shape")
local Sqlite = require("cosmic.sqlite")
local String = require("cosmic.string")
local Time = require("cosmic.time")

local record Marks
  enum Kind
    "comment"
    "box"
    "arrow"
    "text"
    "pen"
  end
  enum State
    "open"
    "closed"
  end
  --- A mark, as each line of JSON has it.
  record Mark
    id: string
    path: string
    kind: Kind
    state: State
    --- When it was made or drawn again. Its points are in the text of that time.
    at: string
    --- Who made it. The person has no name.
    by?: string
    on: Quote.Point
    --- The end of an arrow.
    to?: Quote.Point
    --- The corners of a box, the ends of an arrow, or the place of a text, on the screen where it was drawn. They belong to the `box` of the points.
    points?: {number}
    --- The lines of a pen, as in the attribute `d` of an SVG path.
    pen?: string
    --- The words of a text that is drawn.
    text?: string
    --- The texts of a comment. One without `by` is of the person.
    said?: {Drawing.Said}
  end
  --- What a program writes for a mark. `text` is what a comment says, or the words that are drawn. `state` and `said` of a mark that was read are
  --- allowed here, so that a program can write it back, and they change nothing.
  record Draft
    id?: string
    path?: string
    kind?: Kind
    state?: State
    at?: string
    by?: string
    on: Quote.Spot
    to?: Quote.Spot
    points?: {number}
    pen?: string
    text?: string
    said?: {Drawing.Said}
  end
  --- The service. `close` closes its database.
  record Open
    at: Service.At
    close: function(): (true) | (nil, Failure)
  end
end

local DRAFT <const> = Shape.record_of("Marks.Draft"):strict()
local STEPS <const>: {Sqlite.Migration} = { [[
CREATE TABLE marks (number INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, path TEXT NOT NULL, state TEXT NOT NULL,
  made INTEGER NOT NULL, author TEXT, shape TEXT NOT NULL);
CREATE INDEX marks_paths ON marks (path);
CREATE INDEX marks_states ON marks (state);
CREATE TABLE said (number INTEGER PRIMARY KEY, mark TEXT NOT NULL REFERENCES marks (id), made INTEGER NOT NULL, author TEXT, text TEXT NOT NULL);
CREATE INDEX said_marks ON said (mark);
]] }
--- The columns of a mark, in the order in which `read_mark` takes them.
local COLUMNS <const> = "id, path, state, made, author, shape"

--- The part of a mark that its row has as JSON.
local record Drawn
  kind: Marks.Kind
  on: Quote.Point
  to?: Quote.Point
  points?: {number}
  pen?: string
  text?: string
end
local DRAWN <const> = Shape.record_of("Drawn")

--- One line of `event`, and the one after it. A reader holds the last line that it had, so the lines that all readers have had are let go.
local record Event
  line: string
  mut next?: Event
end
--- What a line of `event` says: that the mark is new (`new`) or drawn again (`mark`), that `by` said `text` (`said`), or that it is `open`, `closed` or
--- deleted (`del`).
local record Change
  id: string
  op: string
  path: string
  by?: string
  text?: string
end

local function time_of(ns: integer): string
  return Time.format_rfc3339((ns // 1000000000) * 1000000000)
end

--- Returns `path` without `.`, `..` and empty names.
local function plain(path: string): string
  local out: mut {string} = {}
  for part in path:gmatch("[^/]+") do
    if part == ".." then
      table.remove(out)
    elseif part ~= "." then
      out[#out + 1] = part
    end
  end
  return "/" .. table.concat(out, "/")
end

--- Returns the point that `spot` means in the text at `path`.
local function point(path: string, spot: Quote.Spot): (Quote.Point) | (nil, Failure)
  local offset, quote = spot.offset, spot.quote
  if quote ~= nil and String.trim(quote) == "" then quote = nil end
  if offset ~= nil and offset < 0 then return nil, Failure.new("the offset is below 0") end
  if spot.box ~= nil and #spot.box! ~= 4 then
    return nil, Failure.new("a box has 4 numbers: x y width height")
  end
  if offset ~= nil and quote ~= nil and spot.before ~= nil and spot.after ~= nil then
    -- A window knows its unsaved text, and this program does not.
    return { offset = offset, line = spot.line, quote = quote, before = spot.before!, after = spot.after!, box = spot.box }
  end
  if offset == nil and quote == nil and spot.line == nil then
    return nil, Failure.new('say where the mark is, such as "on": {"quote": "two cups"}, "on": {"line": 12} or "on": {"offset": 120}')
  end
  local body, unread = Fs.read(path)
  if body == nil then
    -- Without its errno, the failure reaches the writer in words. The errno alone would seem to be about the file `new`.
    return nil, Failure.new("cannot read the text: " .. tostring(unread) .. ". For a text that is not on the disk, write offset, quote, before and after")
  end
  local found = Quote.from(body, { offset = offset, line = spot.line, quote = quote, before = spot.before, after = spot.after })
  if found == nil then
    return nil, Failure.new(path .. (if quote ~= nil then " does not have the words “" .. quote .. "”" else " has no words" end))
  end
  -- A text that is no UTF-8 cannot be in JSON.
  return {
    offset = found.offset, line = found.line, quote = String.as_utf8(found.quote), before = String.as_utf8(found.before), after = String.as_utf8(found.after),
    box = spot.box,
  }
end

--- Returns the shape that `draft` means for a mark of `kind` on `path`.
local function shape(draft: Marks.Draft, kind: Marks.Kind, path: string): (Drawn) | (nil, Failure)
  local points, pen = draft.points, draft.pen
  if points ~= nil and #points ~= (if kind == "text" then 2 else 4 end) then
    return nil, Failure.new("points: a text has 2 numbers, and a box or an arrow has 4")
  end
  if kind == "pen" and (pen or ""):find("^M[ML%d%s.,-]*$") == nil then
    return nil, Failure.new("pen: write lines such as M10 200L14 204, with only M, L and numbers")
  end
  if kind == "text" and String.trim(draft.text or "") == "" then
    return nil, Failure.new("text: write some words")
  end
  local on, unplaced = point(path, draft.on)
  if on == nil then return nil, unplaced end
  local to: Quote.Point? = nil
  if kind == "arrow" then
    if draft.to == nil then return nil, Failure.new("to: say where the arrow ends") end
    local found, why = point(path, draft.to!)
    if found == nil then return nil, why end
    to = found
  end
  local drawn = kind == "box" or kind == "arrow" or kind == "text"
  return { kind = kind, on = on, to = to, points = if drawn then points else nil end, pen = if kind == "pen" then pen else nil end, text = if kind == "text" then draft.text else nil end }
end

--- Returns `value` for a column that can be empty.
local function given(value?: string): Sqlite.Param
  return if value ~= nil then value else Sqlite.NULL end
end

--- Returns the SVG with `marks`, which are on the text at `path`.
local function svg(marks: {Marks.Mark}, path: string): (string) | (nil, Failure)
  local Draw = require("lib.drawing")
  -- The text can be gone. Its marks are then drawn without their words, as after a deletion.
  local text, _ = Fs.read(path)
  local body = text or ""
  local function place(its: Quote.Point): Drawing.Place
    local found = Quote.find(body, its)
    local from = if found ~= nil then found.from else math.min(its.offset, #body) + 1 end
    local past = if found ~= nil then found.past else from end
    return { from = from, past = past, text = its.quote, box = its.box }
  end
  local out: mut {Drawing.Mark} = {}
  for i, one in ipairs(marks) do
    -- A search in a long text takes a while, and the other tasks can go on between two of them.
    local slept, why = Clock.sleep(0)
    if slept == nil then return nil, why end
    out[i] = {
      id = one.id, kind = one.kind, on = place(one.on), to = if one.to ~= nil then place(one.to!) else nil end, points = one.points, path = one.pen, text = one.text,
      says = one.said, closed = if one.state == "closed" then true else nil end,
    }
  end
  return Draw.write(out, body, Fs.basename(path))
end

--- Opens the marks in the database file `path`, in a task of [`Poll.run`]. Makes the file if it is missing.
function Marks.open(path: string): (Marks.Open) | (nil, Failure)
  local made, unmade = Fs.mkdirs(Fs.dirname(path), 0x1c0)
  if made == nil then return nil, unmade end
  local db, unopened = Sqlite.open(path, { writable = true, mode = 0x180, wal = true, exclusive = true, synchronous = "normal" })
  if db == nil then return nil, unopened end
  local version, old = db:migrate(STEPS)
  if version == nil then
    local _, _ = db:close()
    return nil, old
  end

  local last: Event = { line = "" }
  local happened = Poll.notifier()
  local function tell(its: Change)
    local event: Event = { line = assert(Json.encode_any(its)) .. "\n" }
    last.next = event
    last = event
    happened:notify_all()
  end

  --- Returns the mark in `row`, which has [`COLUMNS`].
  local function read_mark(row: Sqlite.Row): Marks.Mark
    local id, its = row:text(1), assert(DRAWN:decode_into(row:text(6)))
    local said: {Drawing.Said}? = nil
    if its.kind == "comment" then
      said = Json.array(assert(db:map("SELECT made, author, text FROM said WHERE mark = ?1 ORDER BY number", { id }, function(one: Sqlite.Row): Drawing.Said
        return { at = time_of(one:integer(1)), by = one:as_text(2), text = one:text(3) }
      end)))
    end
    return {
      id = id, path = row:text(2), kind = its.kind, state = if row:text(3) == "closed" then "closed" else "open" end, at = time_of(row:integer(4)), by = row:as_text(5), on = its.on, to = its.to, points = its.points,
      pen = its.pen, text = its.text, said = said,
    }
  end

  --- Returns the marks that `where` chooses, in the order in which they were made.
  local function chosen(where: string, values: {Sqlite.Param}): ({Marks.Mark}) | (nil, Failure)
    return db:map("SELECT " .. COLUMNS .. " FROM marks WHERE " .. where .. " ORDER BY number", values, read_mark)
  end

  local function lines(marks: {Marks.Mark}): (string) | (nil, Failure)
    local out: mut {string} = {}
    for i, one in ipairs(marks) do
      local line, why = Json.encode_any(one)
      if line == nil then return nil, why end
      out[i] = line .. "\n"
    end
    return table.concat(out)
  end

  --- Adds what `by` says to the comment `id`, and opens it again if it is closed.
  local function answer(id: string, by: string?, text: string): (true) | (nil, Failure)
    local words = String.trim(String.as_utf8(text))
    if words == "" then return true end
    local now, its_path, was = Clock.now_ns(), "", ""
    local done, why = db:transact(function(): (true) | (nil, Failure)
      local row, unread = db:one("SELECT path, state FROM marks WHERE id = ?1", { id })
      if row == nil then
        return nil, unread or Failure.new("the comment " .. id .. " was deleted")
      end
      its_path, was = row:text(1), row:text(2)
      local opened, unchanged = db:run("UPDATE marks SET state = 'open' WHERE id = ?1", { id })
      if opened == nil then return nil, unchanged end
      return db:run("INSERT INTO said (mark, made, author, text) VALUES (?1, ?2, ?3, ?4)", { id, now, given(by), words })
    end)
    if done == nil then return nil, why end
    if was == "closed" then tell({ id = id, op = "open", path = its_path }) end
    tell({ id = id, op = "said", path = its_path, by = by, text = words })
    return true
  end

  local function control(id: string, name: string, value: string): (true) | (nil, Failure)
    local row, unread = db:one("SELECT path, state FROM marks WHERE id = ?1", { id })
    if row == nil then return nil, unread or Failure.new("the mark " .. id .. " was deleted") end
    local its_path = row:text(1)
    if name == "state" and (value == "open" or value == "closed") then
      if row:text(2) == value then return true end
      local set, unset = db:run("UPDATE marks SET state = ?2 WHERE id = ?1", { id, value })
      if set == nil then return nil, unset end
      tell({ id = id, op = value, path = its_path })
      return true
    elseif name == "delete" and value == "" then
      local gone, why = db:transact(function(): (true) | (nil, Failure)
        local cut, uncut = db:run("DELETE FROM said WHERE mark = ?1", { id })
        if cut == nil then return nil, uncut end
        return db:run("DELETE FROM marks WHERE id = ?1", { id })
      end)
      if gone == nil then return nil, why end
      tell({ id = id, op = "del", path = its_path })
      return true
    end
    return nil, Failure.new("write `state open`, `state closed` or `delete`")
  end

  --- Returns `id` if a new mark can have it, or a new id if `id` is nil.
  local function named(id?: string): (string) | (nil, Failure)
    if id ~= nil and (#id ~= 8 or id:find("^%l[%l%d]+$") == nil or id:find("%d") == nil) then
      return nil, Failure.new("id: write 8 letters and digits, a letter first and at least one digit, or leave it out")
    end
    while true do
      local name = id or assert(Rand.id())
      local row, unread = db:one("SELECT 1 FROM marks WHERE id = ?1", { name })
      if row == nil then
        if unread ~= nil then return nil, unread end
        return name
      end
      if id ~= nil then return nil, Failure.new("there is a mark " .. id .. " already") end
    end
  end

  --- Makes the mark that `text` has as JSON, and returns its id.
  local function make(text: string): (string) | (nil, Failure)
    local draft, wrong = DRAFT:decode_into(text)
    if draft == nil then return nil, wrong end
    local its_path = draft.path or ""
    if its_path:sub(1, 1) ~= "/" then
      return nil, Failure.new("path: write the whole path of the text, such as /home/plan.md")
    end
    its_path = plain(its_path)
    local kind: Marks.Kind = draft.kind or "comment"
    local words = String.trim(draft.text or "")
    if kind == "comment" and words == "" then
      return nil, Failure.new("text: write what the comment says")
    end
    local its, why = shape(draft, kind, its_path)
    if its == nil then return nil, why end
    local name, unnamed = named(draft.id)
    if name == nil then return nil, unnamed end
    local now = Clock.now_ns()
    local added, unadded = db:transact(function(): (true) | (nil, Failure)
      local put, unput = db:run("INSERT INTO marks (id, path, state, made, author, shape) VALUES (?1, ?2, 'open', ?3, ?4, ?5)", { name, its_path, now, given(draft.by), assert(Json.encode_any(its)) })
      if put == nil then return nil, unput end
      if kind ~= "comment" then return true end
      return db:run("INSERT INTO said (mark, made, author, text) VALUES (?1, ?2, ?3, ?4)", { name, now, given(draft.by), words })
    end)
    if added == nil then return nil, unadded end
    tell({ id = name, op = "new", path = its_path, by = draft.by, text = if kind == "comment" then words else nil end })
    return name
  end

  --- Draws the mark `id` again, as `text` has it as JSON.
  local function redraw(id: string, text: string): (true) | (nil, Failure)
    local draft, wrong = DRAFT:decode_into(text)
    if draft == nil then return nil, wrong end
    local row, unread = db:one("SELECT path, shape FROM marks WHERE id = ?1", { id })
    if row == nil then return nil, unread or Failure.new("the mark " .. id .. " was deleted") end
    local its_path, kind = row:text(1), assert(DRAWN:decode_into(row:text(2))).kind
    if (draft.id or id) ~= id or plain(draft.path or its_path) ~= its_path or (draft.kind or kind) ~= kind then
      return nil, Failure.new("the id, the path and the kind of a mark stay as they are. Make another one in new")
    end
    if kind == "comment" and draft.text ~= nil then
      return nil, Failure.new("text: add an answer to the file said")
    end
    local its, why = shape(draft, kind, its_path)
    if its == nil then return nil, why end
    local set, unset = db:run("UPDATE marks SET shape = ?2, made = ?3 WHERE id = ?1", { id, assert(Json.encode_any(its)), Clock.now_ns() })
    if set == nil then return nil, unset end
    -- Another program can delete the mark while this one reads the text.
    if db:changes() == 0 then return nil, Failure.new("the mark " .. id .. " was deleted") end
    tell({ id = id, op = "mark", path = its_path })
    return true
  end

  --- Returns a file that reads as `reads` says. What one program writes until it closes the file goes to `takes` as one text, both with `>` and `>>`.
  local function taking(reads: function(): (string) | (nil, Failure), takes: function(text: string): (true) | (nil, Failure)): Service.At
    return Service.file({ mode = 0x180, open = function(_: Directory.How): Directory.Open
      local text: string? = nil
      local pieces: mut {string} = {}
      return {
        read = function(at: integer, count: integer): (string) | (nil, Failure)
          if text == nil then
            local now, why = reads()
            if now == nil then return nil, why end
            text = now
          end
          return text!:sub(at + 1, at + count)
        end,
        write = function(data: string): true
          pieces[#pieces + 1] = data
          return true
        end,
        close = function(whole: boolean): (true) | (nil, Failure)
          if not whole or #pieces == 0 then return true end
          return takes(table.concat(pieces))
        end,
      }
    end })
  end

  --- Returns the files of the mark `id`, which is of the kind `kind`.
  local function files_of(id: string, kind: string): Service.At
    local function read_said(): (string) | (nil, Failure)
      local marks, why = chosen("id = ?1", { id })
      if marks == nil then return nil, why end
      local out: mut {string} = {}
      for _, mark in ipairs(marks) do
        for _, one in ipairs(assert(mark.said)) do
          out[#out + 1] = assert(Json.encode_any(one)) .. "\n"
        end
      end
      return table.concat(out)
    end
    local parts: mut {string: Service.At} = {
      mark = taking(function(): (string) | (nil, Failure)
        local marks, why = chosen("id = ?1", { id })
        if marks == nil then return nil, why end
        return lines(marks)
      end, function(text: string): (true) | (nil, Failure) return redraw(id, text) end),
      ctl = Service.control(function(): string
        local row = db:one("SELECT state FROM marks WHERE id = ?1", { id })
        return if row ~= nil then "state " .. row:text(1) .. "\n" else "" end
      end, function(name: string, value: string): (true) | (nil, Failure)
        return control(id, name, value)
      end),
    }
    if kind == "comment" then
      parts["said"] = taking(read_said, function(text: string): (true) | (nil, Failure)
        return answer(id, nil, text)
      end)
      parts["as"] = Service.folder({}, {
        names = function(): ({string}) | (nil, Failure)
          return db:map("SELECT DISTINCT author FROM said WHERE mark = ?1 AND author IS NOT NULL ORDER BY author", { id }, function(row: Sqlite.Row): string
            return row:text(1)
          end)
        end,
        find = function(name: string): Service.At
          return taking(read_said, function(text: string): (true) | (nil, Failure)
            return answer(id, String.as_utf8(name), text)
          end)
        end,
      })
    end
    return Service.folder(parts)
  end

  --- Returns a folder that has the paths of all texts with marks. The file at such a path has what `shows` makes of its marks.
  local function by_path(shows: function(marks: {Marks.Mark}, path: string): (string) | (nil, Failure)): Service.At
    return function(inner: string): Directory.File?
      local its_path = "/" .. inner
      local base = if inner == "" then "/" else its_path .. "/" end
      -- `0` is the character after `/`, so these are all paths below `base`.
      local below: {Sqlite.Param} = { base, base:sub(1, -2) .. "0" }
      local deeper, unread = db:one("SELECT 1 FROM marks WHERE path > ?1 AND path < ?2 LIMIT 1", below)
      if deeper == nil and unread ~= nil then error(tostring(unread), 0) end
      if deeper ~= nil or inner == "" then
        return { names = function(): ({string}) | (nil, Failure)
          return db:map("SELECT DISTINCT substr(rest, 1, instr(rest || '/', '/') - 1) FROM (SELECT substr(path, length(?1) + 1) AS rest FROM marks WHERE path > ?1 AND path < ?2) ORDER BY 1",
            below, function(row: Sqlite.Row): string return row:text(1) end)
        end }
      end
      local own, failed = db:one("SELECT 1 FROM marks WHERE path = ?1 LIMIT 1", { its_path })
      if own == nil and failed ~= nil then error(tostring(failed), 0) end
      if own == nil then return nil end
      return { read = function(): (string) | (nil, Failure)
        local marks, why = chosen("path = ?1", { its_path })
        if marks == nil then return nil, why end
        return shows(marks, its_path)
      end }
    end
  end

  --- Opens `event` for one program. It gives each change from now on. A read at the offset of the last one gives the same again, because that one was
  --- cancelled as its reply came.
  local function events(_: Directory.How): Directory.Open
    local seen, left, gave, gave_at = last, "", "", -1
    return { read = function(at: integer, count: integer): (string) | (nil, Failure)
      if at == gave_at then left = gave .. left end
      gave, gave_at = "", -1
      while left == "" do
        local after = seen.next
        if after ~= nil then
          seen, left = after, after.line
        else
          local woken, why = happened:wait()
          if woken == nil then return nil, why end
        end
      end
      gave, gave_at = left:sub(1, count), at
      left = left:sub(count + 1)
      return gave
    end }
  end

  return {
    at = Service.folder({
      new = Service.exchange(function(text: string): (Service.Log) | (nil, Failure)
        local id, why = make(text)
        if id == nil then return nil, why end
        local log = Service.log()
        log:append(id .. "\n")
        log:finish()
        return log
      end, function(): Service.Log? return nil end),
      index = Service.file({ read = function(): (string) | (nil, Failure)
        local marks, why = chosen("state = 'open'", {})
        if marks == nil then return nil, why end
        return lines(marks)
      end }),
      event = Service.file({ mode = 0x124, open = events }),
      files = by_path(function(marks: {Marks.Mark}, _: string): (string) | (nil, Failure)
        return lines(marks)
      end),
      drawings = by_path(svg),
    }, {
      names = function(): ({string}) | (nil, Failure)
        return db:map("SELECT id FROM marks WHERE state = 'open' ORDER BY number", {}, function(row: Sqlite.Row): string
          return row:text(1)
        end)
      end,
      find = function(id: string): Service.At?
        local row, unread = db:one("SELECT json_extract(shape, '$.kind') FROM marks WHERE id = ?1", { id })
        if row == nil and unread ~= nil then error(tostring(unread), 0) end
        return if row ~= nil then files_of(id, row:text(1)) else nil end
      end,
    }),
    close = function(): (true) | (nil, Failure) return db:close() end,
  }
end

return Marks
