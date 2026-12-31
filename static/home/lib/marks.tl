--- The marks on texts as files, at /mnt/marks. guide/marks.md lists the files. A service keeps the marks in a database of its own, and nothing is written
--- beside a text.
---
--- A mark is a pointer to a path at a time, with the words that it is about (lib/quote.tl). It has a drawing, a conversation, or both. Nothing follows a file: `mv` and `cp` do nothing for its marks,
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
    "box"
    "arrow"
    "text"
    "pen"
  end
  enum State
    "open"
    "closed"
  end
  --- One shape of a drawing. It has a point of its own, so it stays with its words if others move.
  record Shape
    kind: Kind
    on: Quote.Point
    --- The end of an arrow.
    to?: Quote.Point
    --- The corners of a box, the ends of an arrow, or the place of a text, on the screen where it was drawn. They belong to the `box` of the points.
    points?: {number}
    --- The lines of a pen, as in the attribute `d` of an SVG path.
    pen?: string
    --- The words of a text that is drawn.
    text?: string
  end
  --- A mark, as each line of JSON has it.
  record Mark
    id: string
    path: string
    state: State
    --- When it was made or drawn again. Its points are in the text of that time.
    at: string
    --- Who made it. The person has no name.
    by?: string
    on: Quote.Point
    --- The drawing. It is empty if nothing is drawn.
    shapes: {Shape}
    --- The conversation. A text without `by` is of the person.
    said: {Drawing.Said}
  end
  --- What a program writes for a shape. Without `on`, it is at the point of its mark, or at that of the first shape if the mark has none.
  record Sketch
    kind: Kind
    on?: Quote.Spot
    to?: Quote.Spot
    points?: {number}
    pen?: string
    text?: string
  end
  --- What a program writes for a mark. Without `on`, it is at the point of its first shape. `text` is the first text of the conversation. `state`, `at`
  --- and `said` of a mark that was read are allowed here, so that a program can write it back, and they change nothing. `by` is only for a new mark.
  record Draft
    id?: string
    path?: string
    state?: State
    at?: string
    by?: string
    on?: Quote.Spot
    shapes?: {Sketch}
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
  made INTEGER NOT NULL, author TEXT, drawn TEXT NOT NULL);
CREATE INDEX marks_states ON marks (state);
CREATE TABLE said (number INTEGER PRIMARY KEY, mark TEXT NOT NULL REFERENCES marks (id), made INTEGER NOT NULL, author TEXT, text TEXT NOT NULL);
CREATE INDEX said_marks ON said (mark);
]] }
--- The columns of a mark, in the order in which `read_mark` takes them.
local COLUMNS <const> = "id, path, state, made, author, drawn"

--- The part of a mark that its row has as JSON.
local record Drawn
  on: Quote.Point
  shapes: {Marks.Shape}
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

--- Returns whether `pen` has only moves and lines, each with whole pairs of numbers.
local function is_path(pen: string): boolean
  if pen:find("^M[^ML]") == nil then return false end
  for its in pen:gmatch("[ML]([^ML]*)") do
    local count = 0
    -- `10-5` is two numbers.
    for number in its:gsub("%-", " -"):gmatch("[^%s,]+") do
      if number:find("^-?%d*%.?%d*$") == nil or number:find("%d") == nil then return false end
      count = count + 1
    end
    if count == 0 or count % 2 == 1 then return false end
  end
  return true
end

--- Returns the shape that `sketch` means. Without a point of its own, it is at `beside`.
local function shape(sketch: Marks.Sketch, path: string, beside: Quote.Spot?): (Marks.Shape) | (nil, Failure)
  local kind, points, pen, its_on = sketch.kind, sketch.points, sketch.pen, sketch.on or beside
  if points ~= nil and #points ~= (if kind == "text" then 2 else 4 end) then
    return nil, Failure.new("points: a text has 2 numbers, and a box or an arrow has 4")
  end
  if points ~= nil and kind == "box" then
    -- A box can be drawn from any of its corners.
    points = { math.min(points[1]!, points[3]!), math.min(points[2]!, points[4]!), math.max(points[1]!, points[3]!), math.max(points[2]!, points[4]!) }
  end
  if kind == "pen" and not is_path(pen or "") then
    return nil, Failure.new("pen: write lines such as M10 200L14 204, with only M, L and numbers")
  end
  if kind == "text" and String.trim(sketch.text or "") == "" then
    return nil, Failure.new("text: write some words for the shape")
  end
  local on, unplaced = point(path, its_on or {})
  if on == nil then return nil, unplaced end
  local to: Quote.Point? = nil
  if kind == "arrow" then
    if sketch.to == nil then return nil, Failure.new("to: say where the arrow ends") end
    local found, why = point(path, sketch.to!)
    if found == nil then return nil, why end
    to = found
  end
  return {
    kind = kind, on = on, to = to, points = if kind ~= "pen" then points else nil end, pen = if kind == "pen" then pen else nil end,
    text = if kind == "text" then sketch.text else nil end,
  }
end

--- Returns the point and the drawing that `draft` means for a mark on `path`.
local function drawn(draft: Marks.Draft, path: string): (Drawn) | (nil, Failure)
  local first = (draft.shapes or {})[1]
  local beside = draft.on or (if first ~= nil then first.on else nil end)
  local on, unplaced = point(path, beside or {})
  if on == nil then return nil, unplaced end
  local shapes: mut {Marks.Shape} = {}
  for i, sketch in ipairs(draft.shapes or {}) do
    local one, why = shape(sketch, path, beside)
    if one == nil then return nil, why end
    shapes[i] = one
  end
  return { on = on, shapes = Json.array(shapes) }
end

--- Returns `value` for a column that can be empty.
local function given(value?: string): Sqlite.Param
  return if value ~= nil then value else Sqlite.NULL end
end

--- Returns the shapes that have numbers. Only a window knows where the others are.
local function pictured(shapes: {Marks.Shape}): {Marks.Shape}
  local out: mut {Marks.Shape} = {}
  for _, one in ipairs(shapes) do
    if one.points ~= nil or one.pen ~= nil then out[#out + 1] = one end
  end
  return out
end

--- Returns the drawing of `mark` as an SVG.
local function svg(mark: Marks.Mark): (string) | (nil, Failure)
  local Draw = require("lib.drawing")
  -- The text can be gone. The mark is then drawn without its words, as after a deletion.
  local text, _ = Fs.read(mark.path)
  local body = text or ""
  local function place(its: Quote.Point): Drawing.Place
    local found = Quote.find(body, its)
    local from = if found ~= nil then found.from else math.min(its.offset, #body) + 1 end
    local past = if found ~= nil then found.past else from end
    return { from = from, past = past, text = its.quote, box = its.box }
  end
  local out: mut {Drawing.Mark} = {}
  for i, one in ipairs(pictured(mark.shapes)) do
    -- Two elements of an SVG cannot have the same id.
    out[i] = {
      id = mark.id .. (if i > 1 then "-" .. tostring(i) else "" end), kind = one.kind, on = place(one.on), to = if one.to ~= nil then place(one.to!) else nil end,
      points = one.points, path = one.pen, text = one.text,
    }
  end
  return Draw.write(out, body, Fs.basename(mark.path))
end

--- Opens the marks in the database file `path`, in a task of [`Poll.run`]. Makes the file if it is missing.
function Marks.open(path: string): (Marks.Open) | (nil, Failure)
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
    local said = assert(db:map("SELECT made, author, text FROM said WHERE mark = ?1 ORDER BY number", { id }, function(one: Sqlite.Row): Drawing.Said
      return { at = time_of(one:integer(1)), by = one:as_text(2), text = one:text(3) }
    end))
    return {
      id = id, path = row:text(2), state = if row:text(3) == "closed" then "closed" else "open" end, at = time_of(row:integer(4)), by = row:as_text(5), on = its.on,
      shapes = Json.array(its.shapes), said = Json.array(said),
    }
  end

  --- Returns the mark `id`.
  local function mark_of(id: string): (Marks.Mark) | (nil, Failure)
    local one, why = db:map("SELECT " .. COLUMNS .. " FROM marks WHERE id = ?1", { id }, read_mark)
    if one == nil then return nil, why end
    if one[1] == nil then return nil, Failure.new("the mark " .. id .. " was deleted") end
    return one[1]!
  end

  --- Returns a line of JSON for each of `all`.
  local function lines<T>(all: {T}): (string) | (nil, Failure)
    local out: mut {string} = {}
    for i, one in ipairs(all) do
      local line, why = Json.encode_any(one)
      if line == nil then return nil, why end
      out[i] = line .. "\n"
    end
    return table.concat(out)
  end

  --- Adds what `by` says to the mark `id`, and opens it again if it is closed.
  local function answer(id: string, by: string?, text: string): (true) | (nil, Failure)
    local words = String.trim(String.as_utf8(text))
    if words == "" then return true end
    local now, its_path, was = Clock.now_ns(), "", ""
    local done, why = db:transact(function(): (true) | (nil, Failure)
      local row, unread = db:one("SELECT path, state FROM marks WHERE id = ?1", { id })
      if row == nil then
        return nil, unread or Failure.new("the mark " .. id .. " was deleted")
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
    local words = String.trim(draft.text or "")
    if words == "" and #(draft.shapes or {}) == 0 then
      return nil, Failure.new("text: write what you say, or draw something in shapes")
    end
    local its, why = drawn(draft, its_path)
    if its == nil then return nil, why end
    local name, unnamed = named(draft.id)
    if name == nil then return nil, unnamed end
    local now = Clock.now_ns()
    local added, unadded = db:transact(function(): (true) | (nil, Failure)
      local put, unput = db:run("INSERT INTO marks (id, path, state, made, author, drawn) VALUES (?1, ?2, 'open', ?3, ?4, ?5)", { name, its_path, now, given(draft.by), assert(Json.encode_any(its)) })
      if put == nil then return nil, unput end
      if words == "" then return true end
      return db:run("INSERT INTO said (mark, made, author, text) VALUES (?1, ?2, ?3, ?4)", { name, now, given(draft.by), words })
    end)
    if added == nil then return nil, unadded end
    tell({ id = name, op = "new", path = its_path, by = draft.by, text = if words ~= "" then words else nil end })
    return name
  end

  --- Draws the mark `id` again, as `text` has it as JSON.
  local function redraw(id: string, text: string): (true) | (nil, Failure)
    local draft, wrong = DRAFT:decode_into(text)
    if draft == nil then return nil, wrong end
    local mark, unread = mark_of(id)
    if mark == nil then return nil, unread end
    if (draft.id or id) ~= id or plain(draft.path or mark.path) ~= mark.path then
      return nil, Failure.new("the id and the path of a mark stay as they are. Make another one in new")
    end
    if draft.text ~= nil then return nil, Failure.new("text: add it to the file said") end
    if #mark.said == 0 and #(draft.shapes or {}) == 0 then
      return nil, Failure.new("shapes: the mark has no conversation, so draw something, or write `delete` to its ctl")
    end
    local its, why = drawn(draft, mark.path)
    if its == nil then return nil, why end
    local set, unset = db:run("UPDATE marks SET drawn = ?2, made = ?3 WHERE id = ?1 AND path = ?4", { id, assert(Json.encode_any(its)), Clock.now_ns(), mark.path })
    if set == nil then return nil, unset end
    -- Another program can delete the mark while this one reads the text, and make it again on another text.
    if db:changes() == 0 then return nil, Failure.new("the mark " .. id .. " was deleted") end
    tell({ id = id, op = "mark", path = mark.path })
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

  --- Returns the files of the mark `id`. With `is_drawn`, its drawing can be shown as a picture.
  local function files_of(id: string, is_drawn: boolean): Service.At
    local function read_said(): (string) | (nil, Failure)
      local mark, why = mark_of(id)
      if mark == nil then return nil, why end
      return lines(mark.said)
    end
    local parts: mut {string: Service.At} = {
      mark = taking(function(): (string) | (nil, Failure)
        local mark, why = mark_of(id)
        if mark == nil then return nil, why end
        return lines({ mark })
      end, function(text: string): (true) | (nil, Failure) return redraw(id, text) end),
      ctl = Service.control(function(): string
        local row = db:one("SELECT state FROM marks WHERE id = ?1", { id })
        return if row ~= nil then "state " .. row:text(1) .. "\n" else "" end
      end, function(name: string, value: string): (true) | (nil, Failure)
        return control(id, name, value)
      end),
      said = taking(read_said, function(text: string): (true) | (nil, Failure)
        return answer(id, nil, text)
      end),
      as = Service.folder({}, {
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
      }),
    }
    if is_drawn then
      parts["svg"] = Service.file({ read = function(): (string) | (nil, Failure)
        local mark, why = mark_of(id)
        if mark == nil then return nil, why end
        return svg(mark)
      end })
    end
    return Service.folder(parts)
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

  --- Returns a folder with the marks in `state`: `index` has a line for each, and each has its folder. `parts` are the other files. With `finds_all`,
  --- the folders of the other marks are there too, and only the listing leaves them out.
  local function folder(state: Marks.State, finds_all: boolean, parts: mut {string: Service.At}): Service.At
    parts["index"] = Service.file({ read = function(): (string) | (nil, Failure)
      local marks, why = db:map("SELECT " .. COLUMNS .. " FROM marks WHERE state = ?1 ORDER BY number", { state }, read_mark)
      if marks == nil then return nil, why end
      return lines(marks)
    end })
    return Service.folder(parts, {
      names = function(): ({string}) | (nil, Failure)
        return db:map("SELECT id FROM marks WHERE state = ?1 ORDER BY number", { state }, function(row: Sqlite.Row): string
          return row:text(1)
        end)
      end,
      find = function(id: string): Service.At?
        local row, unread = db:one("SELECT drawn, state FROM marks WHERE id = ?1", { id })
        if row == nil and unread ~= nil then error(tostring(unread), 0) end
        if row == nil or not (finds_all or row:text(2) == state) then return nil end
        return files_of(id, #pictured(assert(DRAWN:decode_into(row:text(1))).shapes) > 0)
      end,
    })
  end

  return {
    at = folder("open", true, {
      new = Service.exchange(function(text: string): (Service.Log) | (nil, Failure)
        local id, why = make(text)
        if id == nil then return nil, why end
        local log = Service.log()
        log:append(id .. "\n")
        log:finish()
        return log
      end, function(): Service.Log? return nil end),
      event = Service.file({ mode = 0x124, open = events }),
      archive = folder("closed", false, {}),
    }),
    close = function(): (true) | (nil, Failure) return db:close() end,
  }
end

return Marks
