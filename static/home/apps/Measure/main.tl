--- Shows how long the page, the machine and its programs take: run `Measure` in any tag. `Measure report` prints the same text, for an agent or a
--- pipe. `Measure SQL` runs a query, and prints one row on each line. The records are in the SQLite file that `COSMIC_MEASURE` names. `cosmic docs cosmic.measure` explains its tables:
---
--- - `event` has a `start` for each run of a program that recorded something, each slow piece of work and each thing that happened, with its time `at` in ms since 1970.
--- - `time` counts all work, for each hour.
--- - `summary` adds `time` up.
---
--- The list `KINDS` in this program explains the kinds of record.

local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Proc = require("cosmic.proc")
local State = require("lib.state")
local Sqlite = require("cosmic.sqlite")
local Table = require("lib.table")
local Win = require("lib.win")

local own = Win.own
local PATH <const> = Env.get("COSMIC_MEASURE") or ""

--- One kind of record, and what its time covers.
local record Kind
  kind: string
  means: string
end

--- From the person's view of the page down to the storage.
local KINDS <const>: {Kind} = {
  { kind = "page", means = "from the request for the page, or the start of the app, until it shows the windows" },
  { kind = "machine", means = "from the start of the machine until its windows are ready" },
  { kind = "input", means = "from a key or a press to the next picture, if it took 16 ms or more" },
  { kind = "frame", means = "a picture that took more than 50 ms, by the part of the work that took the most of it" },
  { kind = "round", means = "from a change on the page until the window program has processed it" },
  { kind = "act", means = "the part of that time in the window program" },
  { kind = "draw", means = "the page shows a change, if it took 1 ms or more" },
  { kind = "output", means = "from the start of a command to its first output" },
  { kind = "command", means = "from the start of a command to its end" },
  { kind = "load", means = "from the start of a program to its first call to the machine" },
  { kind = "program", means = "from the start of a program to its end" },
  { kind = "commit", means = "a write to the storage of the browser. All programs wait for it" },
  { kind = "span", means = "a part of a program that measures itself" },
  { kind = "request", means = "an HTTP request, until its headers arrive" },
  { kind = "serve", means = "a request that a program answers" },
  { kind = "sql", means = "an SQL statement of a program" },
  { kind = "child", means = "a program that another one runs and waits for" },
  { kind = "size", means = "the size of the page or the app at its start and every 5 minutes: memory and storage in bytes, elements, windows. It has no time" },
  { kind = "error", means = "an error of the page. It has no time" },
  { kind = "lost", means = "records that did not fit. It has no time" },
}

--- Prints `text` as an error, and ends the program.
local function fails(text: string): never
  local _, _ = Fs.stderr:write(text .. "\n")
  Proc.exit(1)
end

--- Opens the records for reading. They do not exist until the first ones are written.
local function records(): Sqlite.Handle
  local db, why = Sqlite.open(PATH, { reads_only = true })
  if db == nil then fails("There are no records yet: " .. tostring(why)) end
  return db
end

--- Returns `text` in one line of at most `most` bytes, without the signs of code.
local function flat(text: string, most: integer): string
  local line = text:gsub("%s+", " "):gsub("`", "'")
  return if #line > most then line:sub(1, most - 1):gsub("[\128-\255]*$", "") .. "…" else line end
end

--- Returns `text` for a cell of a table. A longer one would leave the other columns no room, and the records have all of it.
local function cell(text: string): string
  local cut = flat(text, 40):gsub("|", "\\|")
  return if cut == "" then "" else "`" .. cut .. "`" end
end

--- Returns a number with a precision that a person can use.
local function ms(value: number): string
  return if value == math.floor(value) then ("%.0f"):format(value) elseif value >= 100 then ("%.0f"):format(value) elseif value >= 1 then ("%.1f"):format(value) else ("%.2f"):format(value) end
end

--- Returns the steps in the JSON object `more`, by time, such as `html 12, script 40`.
local function steps(more: string): string
  local all: mut {{string: Json.Value}} = {}
  local held, _ = Json.decode_object(more)
  for name, value in pairs(held or {}) do
    all[#all + 1] = { name = name, value = value }
  end
  table.sort(all, function(a: {string: Json.Value}, b: {string: Json.Value}): boolean
    local one, other = Json.number_of(a["value"]) or math.huge, Json.number_of(b["value"]) or math.huge
    if one ~= other then return one < other end
    return (Json.string_of(a["name"]) or "") < (Json.string_of(b["name"]) or "")
  end)
  local out: mut {string} = {}
  for _, one in ipairs(all) do
    local value = one["value"]
    out[#out + 1] = (Json.string_of(one["name"]) or "") .. " " .. (if value is number then ms(value) else tostring(value) end)
  end
  return table.concat(out, ", ")
end

--- All work with one name: how often it ran, and its times.
local record Work
  kind: string
  name: string
  count: integer
  failed: integer
  half: number
  most_under: number
  most: number
  total: number
end

--- Returns the work since `since`, with the longest sum first.
local function all_work(db: Sqlite.Handle, since: integer): {Work}
  local out: mut {Work} = {}
  -- The hours of `time` are whole, so the first one can start before `since`.
  for _, row in ipairs(assert(db:rows([[
    WITH bucket AS (SELECT kind, name, under, sum(count) AS count, sum(failed) AS failed, sum(total) AS total, max(most) AS most FROM time WHERE hour > ?1 - 3600000 GROUP BY kind, name, under),
      upto AS (SELECT *, sum(count) OVER (PARTITION BY kind, name ORDER BY under) AS upto, sum(count) OVER (PARTITION BY kind, name) AS whole FROM bucket)
    SELECT kind, name, whole, sum(failed), min(min(CASE WHEN upto >= 0.5 * whole THEN under END), max(most)), min(min(CASE WHEN upto >= 0.95 * whole THEN under END), max(most)), max(most), sum(total)
    FROM upto GROUP BY kind, name ORDER BY sum(total) DESC]], { since }))) do
    out[#out + 1] = { kind = row:text(1), name = row:text(2), count = row:integer(3), failed = row:integer(4), half = row:number(5), most_under = row:number(6), most = row:number(7), total = row:number(8) }
  end
  return out
end

--- Kinds that are not in the lists of the slowest. A program that waits for the person can run for hours, which says nothing about speed.
local WAITS <const>: {string: boolean} = { command = true, program = true, child = true }
--- Kinds with a chart of their own.
local APART <const>: {string: boolean} = { page = true, machine = true, input = true }

--- Returns a chart of the spread of `all`, at most 8 of them, with the slowest first.
local function spread(heading: string, all: mut {Work}, named: function(one: Work): string): string
  table.sort(all, function(a: Work, b: Work): boolean
    if a.most_under ~= b.most_under then return a.most_under > b.most_under end
    if a.most ~= b.most then return a.most > b.most end
    return a.kind .. a.name < b.kind .. b.name
  end)
  local out: mut {string} = { "```chart", heading }
  for i, one in ipairs(all) do
    if i > 8 then break end
    -- The chart leaves out the middle of a name that does not fit.
    out[#out + 1] = (if one.name == "" then flat(named(one) .. " other", 200) else flat(named(one), 200) end) .. " " .. ms(one.half) .. " " .. ms(one.most_under) .. " " .. ms(one.most)
  end
  return table.concat(out, "\n") .. "\n```\n"
end

--- Returns the report. `since` is the first time that counts, in ms since 1970.
local function report(db: Sqlite.Handle, since: integer): string
  local out: mut {string} = {}
  local function say(text: string)
    out[#out + 1] = text
  end
  say("# Speed\n\n[Refresh](!refresh) [Last hour](!hour) [All](!all)\n")
  local starts = assert(db:rows("SELECT strftime('%Y-%m-%dT%H:%M:%SZ', at / 1000, 'unixepoch'), ms FROM event WHERE kind = 'page' AND ms IS NOT NULL ORDER BY id DESC LIMIT 30"))
  if #starts > 0 then
    say("```chart\nthe last starts of the page, in ms")
    for i = #starts, 1, -1 do
      say(starts[i]!:text(1) .. " " .. ms(starts[i]!:number(2)))
    end
    say("```\n")
  end
  local all = all_work(db, since)
  local slow: mut {Work} = {}
  local input: mut {Work} = {}
  for _, one in ipairs(all) do
    if one.kind == "input" then input[#input + 1] = one end
    if not (WAITS[one.kind] == true) and not (APART[one.kind] == true) then
      slow[#slow + 1] = one
    end
  end
  if #input > 0 then
    say(spread("from a key or a press to the next picture, in ms", input, function(one: Work): string
      return one.name
    end))
  end
  if #slow > 0 then
    say(spread("the slowest work, in ms", slow, function(one: Work): string
      return one.kind .. " " .. one.name
    end))
  end
  say("## The last start\n")
  for _, kind in ipairs({ "page", "machine" }) do
    local row = assert(db:rows("SELECT ms, more FROM event WHERE kind = ?1 AND ms IS NOT NULL ORDER BY id DESC LIMIT 1", { kind }))[1]
    if row ~= nil then
      say("- " .. kind .. ": " .. ms(row:number(1)) .. " ms (" .. steps(row:text(2)) .. ")")
    end
  end
  say("\n## Each kind of work\n\nTimes are in ms. Half of the *n* calls take less than *half*, and 95% take less than *95%*.\n")
  for _, kind in ipairs(KINDS) do
    local count = 0
    for _, one in ipairs(all) do
      if one.kind ~= kind.kind then continue end
      count = count + 1
      if count == 1 then
        say("### " .. kind.kind .. "\n\n" .. kind.means:sub(1, 1):upper() .. kind.means:sub(2) .. ".\n\n| name | n | half | 95% | max | sum |\n| :--- | ---: | ---: | ---: | ---: | ---: |")
      end
      say("| " .. cell(one.name) .. (if one.failed > 0 then " " .. tostring(one.failed) .. " failed" else "" end) .. " | " .. tostring(one.count) .. " | " .. ms(one.half) .. " | " .. ms(one.most_under) .. " | " .. ms(one.most) .. " | " .. ms(one.total) .. " |")
      if count == 8 then break end
    end
    if count > 0 then say("") end
  end
  say("## The slowest\n\nTo see the parts of each: `Measure \"SELECT kind, name, ms, more FROM event ORDER BY ms DESC LIMIT 20\"`.\n\n| when | kind | name | ms |\n| :--- | :--- | :--- | ---: |")
  for _, row in ipairs(assert(db:rows([[SELECT strftime('%Y-%m-%dT%H:%M:%SZ', at / 1000, 'unixepoch'), kind, name, ms FROM event
    WHERE ms IS NOT NULL AND at >= ?1 AND kind NOT IN ('command', 'program', 'child') ORDER BY ms DESC LIMIT 20]], { since }))) do
    say("| " .. row:text(1) .. " | " .. row:text(2) .. " | " .. cell(row:text(3)) .. " | " .. ms(row:number(4)) .. " |")
  end
  local errors = assert(db:rows([[SELECT strftime('%Y-%m-%dT%H:%M:%SZ', at / 1000, 'unixepoch'), kind, name, more FROM event WHERE kind IN ('error', 'lost') AND at >= ?1 ORDER BY id DESC LIMIT 10]], { since }))
  if #errors > 0 then
    say("\n## Errors of the page\n")
    local rows: mut {{string}} = {}
    for i, row in ipairs(errors) do
      local name, more = flat(row:text(3), 40), flat(steps(row:text(4)), 300)
      rows[i] = { row:text(1), row:text(2), if name == "" then "" else "`" .. name .. "`" end, if more == "" then "" else "`" .. more .. "`" end }
    end
    say(Table.text({ "when", "kind", "name", "more" }, rows))
  end
  return table.concat(out, "\n") .. "\n"
end

--- Returns the first time that counts for the button `what`: the last start of the page, the last hour, or the first record.
local function since_when(db: Sqlite.Handle, what: string): integer
  if what == "all" then return 0 end
  local query = if what == "hour" then "SELECT unixepoch('now') * 1000 - 3600000" else "SELECT coalesce(max(at), 0) FROM event WHERE kind = 'page'" end
  return assert(db:rows(query))[1]!:integer(1)
end

local function shown(what: string): string
  local db <close> = records()
  return report(db, since_when(db, what))
end

if arg[1] == "report" then
  print(shown("start"))
  return
elseif #arg > 0 then
  local db <close> = records()
  local prepared, unread = db:prepare(table.concat(arg, " "))
  if prepared == nil then fails(tostring(unread)) end
  local statement <close> = prepared
  local query, why = statement:query()
  if query == nil then fails(tostring(why)) end
  local names = statement:names()
  print(table.concat(names, "\t"))
  for row in query:each() do
    local out: mut {string} = {}
    for i in ipairs(names) do
      out[i] = row:as_text(i) or ""
    end
    print(table.concat(out, "\t"))
  end
  local broke = query:failure()
  if broke ~= nil then fails(tostring(broke)) end
  return
end

local events = Win.events()
Win.resumes()
assert(Win.write(own .. "/ctl", "view"))
local what = "start"
local function show()
  State.during("Reading the records", function() assert(Win.write(own .. "/body", shown(what))) end)
end
show()
for event in events do
  if event["kind"] == "press" then
    local pressed = Json.string_of(event["text"]) or ""
    if pressed ~= "refresh" then what = pressed end
    show()
  end
end
