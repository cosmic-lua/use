--- The marks on texts as files, at /mnt/marks. The file `README` there lists the files. A service keeps the marks in a database of its own, and nothing is written
--- beside a text.
---
--- A mark is a pointer to a path at a time, with the words that it is about (lib/quote.tl). It has a drawing, a conversation, or both. Nothing follows a file: `mv` and `cp` do nothing for its marks,
--- and a change of the text does nothing for them either. The reader looks for the words in the text of now, by [`Quote.find`].

local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Pins = require("lib.pins")
local Poll = require("cosmic.poll")
local Quote = require("lib.quote")
local Rand = require("cosmic.rand")
local Service = require("cosmic.service")
local Shape = require("cosmic.shape")
local Sqlite = require("cosmic.sqlite")
local String = require("cosmic.string")
local Time = require("cosmic.time")

--- The file `README`, which lists the files.
local README <const> = [[
The comments and drawings on texts as files, so that a program or an agent can read them, answer them and make its own.

Each of them is a mark: a point in a text with a drawing, a conversation, or both. A service keeps them in one database, and nothing is written beside your texts.

A mark is a pointer to a text at a time: the path, the place, and the words there. Nothing updates it later. `mv` and `cp` do nothing for marks. If you change the text, a reader looks for the same words and for those around them. If they are gone, the mark is stale: it stays in the list with its words and its answers, and it is on the text again if the words come back.

```sh
cd /mnt/marks
cat index                                    # a line for each open mark
echo '{"path": "/home/plan.md", "on": {"quote": "two cups"}, "text": "which ones?"}' > new
echo 'the blue ones' >> k3x9a7bq/said        # answers as the person
echo 'the blue ones' >> k3x9a7bq/as/+Claude  # answers as +Claude
echo state closed > k3x9a7bq/ctl             # it goes to archive/
cat archive/index                            # a line for each closed mark
```

The windows show these marks. What you draw there between `Draw` and `Done` is one mark, and so is each comment with its answers ([Comments](/use/guide/06-comments.md)). A mark that you make before the text of a window has a file belongs to the window. It is closed when the window closes.

## all marks

- `index` has a line of JSON for each open mark, the oldest first. So `grep '"path":"/home/plan.md"' index` prints those on one text.
- `archive/` has the closed marks: a folder for each, and `archive/index` with their lines. If you open a mark again or answer it, it goes back to the others.
- `new` takes one mark as JSON. If you keep the file open, a read then gives its id: `exec 3<> new; echo '{...}' >&3; read id <&3`.
- `event` prints a line of JSON for each change, such as `{"id":"k3x9a7bq","op":"said","path":"/home/plan.md","by":"+Claude","text":"the blue ones"}`. `op` is `new`, `said`, `closed`, `open`, `mark` (drawn again) or `del`. A read waits for the next change. To miss nothing, open `event` before you read `index`.

## one mark

A mark has an id, such as `k3x9a7bq`, and a folder of that name. The folder `ID/` keeps working after you close the mark, but the listing leaves it out.

- `mark` is the mark as a line of JSON. A write gives it another point and another drawing, with the same fields as in `new`. The path, `by` and the conversation stay.
- `said` has the conversation, a line of JSON for each text. What you write is one more text, and it opens a closed mark again.
- `as/NAME` is `said` for the one called NAME. The name is a label, and nothing checks it.
- `svg` is the drawing as a picture, for example to copy it. It has only the shapes that have numbers, and a mark without such shapes does not have this file.
- `ctl` takes `state closed`, `state open` and `delete`. A deleted mark is gone with its conversation.

## the fields

- `path` is the whole path of the text. The text of an agent window is `/mnt/acme/ID/body`.
- `on` is the point: `offset` (the number of bytes before it), `line`, `quote` (the words there), and `before` and `after` (a few words around the quote). Write only what you know, such as `{"quote": "two cups"}`, `{"line": 12}` or both, and the service finds the rest in the text on the disk. With `offset`, `quote`, `before` and `after`, it does not read the text, so a mark can be on text that is not saved.
- `text` is the first text of the conversation, only in what you write to `new`.
- `edit` is a suggested edit: the words that should stand in the place of `quote`, or "" to delete these. The window of the comment shows both, and `Apply` there changes the text. A write to `mark` can change it.
- `shapes` is the drawing, a list of shapes. A circle and an arrow that belong together are one mark.
- `dump` is the path of the text as it was at that time, such as `/n/dump/2026/1231/home/plan.md`. It is the saved text, so what was not saved then is not there. A mark does not have it if the text is in no file, or if its disk keeps no earlier texts (`/n/dump/README`). It stays while the mark is at the same point. In what you write it does nothing.
- `by` is the name of the agent that made the mark. The person has none.
- `at` is when it was made or drawn again, and `state` is `open` or `closed`.

A shape has these fields:

- `kind` is `box`, `arrow`, `text` or `pen`.
- `on` is a point of its own, so each shape stays with its words. Without it, the shape is at the point of the mark. If the mark has no `on`, it is at the point of its first shape.
- `to` is the point at the end of an arrow.
- `text` has the words that a `text` draws.
- `points` has the two corners of a box, the two ends of an arrow, or the place of a text.
- `pen` has the lines of a pen, such as `M10 200L14 204`.
- `encloses` has the words inside a box or a circle that the person drew, and `crosses` those that a line goes through or underlines. Words that follow each other are one string, such as `["two cups of", "beans"]`. Read these to know what a drawing is about: `on` is only one place for all of it.
- `points`, `pen` and the `box` of a point are the numbers of a drawing on the screen. Without them, a box or an arrow goes to its words.

```sh
echo '{"path": "/home/plan.md", "shapes": [{"kind": "box", "on": {"quote": "two cups"}},
  {"kind": "arrow", "on": {"quote": "beans"}, "to": {"quote": "two cups"}}], "text": "buy these first"}' > new
```

A point always has a quote. If you give only a line, it is that line. If you give only an offset, it is the word there, or the nearest one in the line. For an empty line it is the nearest line with text.
]]

local record Marks
  --- What a program writes for a shape. Without `on`, it is at the point of its mark, or at that of the first shape if the mark has none.
  record Sketch
    kind: Pins.Kind
    on?: Quote.Spot
    to?: Quote.Spot
    points?: {number}
    pen?: string
    text?: string
    encloses?: {string}
    crosses?: {string}
  end
  --- What a program writes for a mark. Without `on`, it is at the point of its first shape. `text` is the first text of the conversation. `state`, `at`, `dump`
  --- and `said` of a mark that was read are allowed here, so that a program can write it back, and they change nothing. `by` is only for a new mark.
  record Draft
    id?: string
    path?: string
    state?: Pins.State
    at?: string
    by?: string
    on?: Quote.Spot
    shapes?: {Sketch}
    text?: string
    said?: {Pins.Said}
    dump?: string
    edit?: string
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
  shapes: {Pins.Shape}
  dump?: string
  edit?: string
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

--- Returns the point that `spot` means in the text at `path`.
local function point(path: string, spot: Quote.Spot): (Quote.Point) | (nil, Failure)
  local offset, quote = spot.offset, spot.quote
  if offset ~= nil and offset < 0 then return nil, Failure.new("the offset is below 0") end
  if spot.box ~= nil and #spot.box! ~= 4 then
    return nil, Failure.new("a box has 4 numbers: x y width height")
  end
  if offset ~= nil and quote ~= nil and spot.before ~= nil and spot.after ~= nil then
    -- A window knows its unsaved text, and this program does not. It can also have no words, as an empty text.
    return { offset = offset, line = spot.line, quote = quote, before = spot.before!, after = spot.after!, box = spot.box }
  end
  if quote ~= nil and String.trim(quote) == "" then quote = nil end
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
local function shape(sketch: Marks.Sketch, path: string, beside: Quote.Spot?): (Pins.Shape) | (nil, Failure)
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
    text = if kind == "text" then sketch.text else nil end, encloses = sketch.encloses, crosses = sketch.crosses,
  }
end

--- Returns the point and the drawing that `draft` means for a mark on `path`.
local function drawn(draft: Marks.Draft, path: string): (Drawn) | (nil, Failure)
  local first = (draft.shapes or {})[1]
  local beside = draft.on or (if first ~= nil then first.on else nil end)
  local on, unplaced = point(path, beside or {})
  if on == nil then return nil, unplaced end
  local shapes: mut {Pins.Shape} = {}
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
local function pictured(shapes: {Pins.Shape}): {Pins.Shape}
  local out: mut {Pins.Shape} = {}
  for _, one in ipairs(shapes) do
    if one.points ~= nil or one.pen ~= nil then out[#out + 1] = one end
  end
  return out
end

--- Returns the drawing of `mark` as an SVG.
local function svg(mark: Pins.Mark): (string) | (nil, Failure)
  local Drawing = require("lib.drawing")
  -- The text can be gone. The mark is then drawn without its words, as after a deletion.
  local text, _ = Fs.read(mark.path)
  return Drawing.picture(Drawing.of({ id = mark.id, path = mark.path, state = "open", at = mark.at, on = mark.on, shapes = pictured(mark.shapes), said = {} }, text or ""), Fs.basename(mark.path))
end

--- Opens the marks in the database file `path`, in a task of [`Poll.run`]. Makes the file if it is missing. `keep` takes the path of a text that gets a mark,
--- and returns the path where that text stays as it is now, or nil and a Failure if it does not stay: the mark is made all the same.
function Marks.open(path: string, keep?: function(path: string): (string) | (nil, Failure)): (Marks.Open) | (nil, Failure)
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
  local function read_mark(row: Sqlite.Row): Pins.Mark
    local id, its = row:text(1), assert(DRAWN:decode_into(row:text(6)))
    local said = assert(db:map("SELECT made, author, text FROM said WHERE mark = ?1 ORDER BY number", { id }, function(one: Sqlite.Row): Pins.Said
      return { at = time_of(one:integer(1)), by = one:as_text(2), text = one:text(3) }
    end))
    return {
      id = id, path = row:text(2), state = if row:text(3) == "closed" then "closed" else "open" end, at = time_of(row:integer(4)), by = row:as_text(5), on = its.on,
      shapes = Json.array(its.shapes), said = Json.array(said), dump = its.dump, edit = its.edit,
    }
  end

  --- Returns the mark `id`.
  local function mark_of(id: string): (Pins.Mark) | (nil, Failure)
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

  --- Returns the point and the drawing that `draft` means for a mark on `its_path`, with the text as it is now.
  --- `was` is the mark so far: at the same point, it is still about the text that it was about.
  local function placed(draft: Marks.Draft, its_path: string, was?: Pins.Mark): (Drawn) | (nil, Failure)
    local its, why = drawn(draft, its_path)
    if its == nil then return nil, why end
    local dump = if was ~= nil and was.on.offset == its.on.offset and was.on.quote == its.on.quote then was.dump else nil end
    if dump == nil and keep ~= nil then
      local kept, _ = keep(its_path)
      dump = kept
    end
    return { on = its.on, shapes = its.shapes, dump = dump, edit = draft.edit or (if was ~= nil then was.edit else nil end) }
  end

  --- Makes the mark that `text` has as JSON, and returns its id.
  local function make(text: string): (string) | (nil, Failure)
    local draft, wrong = DRAFT:decode_into(text)
    if draft == nil then return nil, wrong end
    local its_path = draft.path or ""
    if its_path:sub(1, 1) ~= "/" then
      return nil, Failure.new("path: write the whole path of the text, such as /home/plan.md")
    end
    its_path = Pins.path(its_path)
    local words = String.trim(draft.text or "")
    if words == "" and #(draft.shapes or {}) == 0 then
      return nil, Failure.new("text: write what you say, or draw something in shapes")
    end
    local its, why = placed(draft, its_path)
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
    if (draft.id or id) ~= id or Pins.path(draft.path or mark.path) ~= mark.path then
      return nil, Failure.new("the id and the path of a mark stay as they are. Make another one in new")
    end
    if draft.text ~= nil then return nil, Failure.new("text: add it to the file said") end
    if #mark.said == 0 and #(draft.shapes or {}) == 0 then
      return nil, Failure.new("shapes: the mark has no conversation, so draw something, or write `delete` to its ctl")
    end
    local its, why = placed(draft, mark.path, mark)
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
  local function folder(state: Pins.State, finds_all: boolean, parts: mut {string: Service.At}): Service.At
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
      README = Service.readme(README),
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
