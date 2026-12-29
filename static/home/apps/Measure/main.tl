--- Shows how long the page, the machine and its programs take: run `Measure` in any tag. `Measure report` prints the same text, for an agent or a
--- pipe. `Measure SQL` runs a query, and prints one row on each line. The records are in the SQLite file that `COSMIC_MEASURE` names. `cosmic docs cosmic.measure` explains its tables:
---
--- - `event` has a `start` for each run of a program that recorded something, each slow piece of work and each thing that happened, with its time `at` in ms since 1970.
--- - `time` counts all work, for each hour.
--- - `summary` adds `time` up.
---
--- [`KINDS`] below explains the kinds of record.

local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("lib.link")
local Proc = require("cosmic.proc")
local State = require("lib.state")
local Sqlite = require("cosmic.sqlite")

local own = Link.own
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

--- Returns `text` for a cell of a table.
local function cell(text: string): string
  local flat = text:gsub("%s+", " "):gsub("|", "\\|"):gsub("`", "'")
  local cut = if #flat > 80 then flat:sub(1, 79):gsub("[\128-\255]*$", "") .. "…" else flat end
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

--- Returns the report. `since` is the first time that counts, in ms since 1970.
local function report(db: Sqlite.Handle, since: integer): string
  local out: mut {string} = {}
  local function say(text: string)
    out[#out + 1] = text
  end
  say("# Speed\n\n[Refresh](!refresh) [Last hour](!hour) [All](!all)\n")
  say("## The last start\n")
  for _, kind in ipairs({ "page", "machine" }) do
    local row = assert(db:rows("SELECT ms, more FROM event WHERE kind = ?1 AND ms IS NOT NULL ORDER BY id DESC LIMIT 1", { kind }))[1]
    if row ~= nil then
      say("- " .. kind .. ": " .. ms(row:number(1)) .. " ms (" .. steps(row:text(2)) .. ")")
    end
  end
  say("\n## Each kind of work\n\nTimes are in ms. Half of the *n* calls take less than *half*, and 95% take less than *95%*.\n")
  -- The hours of `time` are whole, so the first one can start before `since`.
  local each <close> = assert(db:prepare([[
    WITH bucket AS (SELECT name, under, sum(count) AS count, sum(failed) AS failed, sum(total) AS total, max(most) AS most FROM time WHERE kind = ?1 AND hour > ?2 - 3600000 GROUP BY name, under),
      upto AS (SELECT *, sum(count) OVER (PARTITION BY name ORDER BY under) AS upto, sum(count) OVER (PARTITION BY name) AS whole FROM bucket)
    SELECT name, whole, sum(failed), min(min(CASE WHEN upto >= 0.5 * whole THEN under END), max(most)), min(min(CASE WHEN upto >= 0.95 * whole THEN under END), max(most)), max(most), sum(total)
    FROM upto GROUP BY name ORDER BY sum(total) DESC LIMIT 8]]))
  for _, kind in ipairs(KINDS) do
    local rows = assert(each:rows({ kind.kind, since }))
    if #rows > 0 then
      say("**" .. kind.kind .. "**: " .. kind.means .. ".\n\n| name | n | half | 95% | max | sum |\n| :--- | ---: | ---: | ---: | ---: | ---: |")
      for _, row in ipairs(rows) do
        local failed = row:integer(3)
        say("| " .. cell(row:text(1)) .. (if failed > 0 then " " .. tostring(failed) .. " failed" else "" end) .. " | " .. tostring(row:integer(2)) .. " | " .. ms(row:number(4)) .. " | " .. ms(row:number(5)) .. " | " .. ms(row:number(6)) .. " | " .. ms(row:number(7)) .. " |")
      end
      say("")
    end
  end
  say("## The slowest\n\n| when | kind | name | ms | more |\n| :--- | :--- | :--- | ---: | :--- |")
  -- A program that waits for the person can run for hours, which says nothing about speed.
  for _, row in ipairs(assert(db:rows([[SELECT strftime('%Y-%m-%dT%H:%M:%SZ', at / 1000, 'unixepoch'), kind, name, ms, more FROM event
    WHERE ms IS NOT NULL AND at >= ?1 AND kind NOT IN ('command', 'program', 'child') ORDER BY ms DESC LIMIT 20]], { since }))) do
    say("| " .. row:text(1) .. " | " .. row:text(2) .. " | " .. cell(row:text(3)) .. " | " .. ms(row:number(4)) .. " | " .. steps(row:text(5)) .. " |")
  end
  local errors = assert(db:rows([[SELECT strftime('%Y-%m-%dT%H:%M:%SZ', at / 1000, 'unixepoch'), kind, name, more FROM event WHERE kind IN ('error', 'lost') AND at >= ?1 ORDER BY id DESC LIMIT 10]], { since }))
  if #errors > 0 then
    say("\n## Errors of the page\n")
    for _, row in ipairs(errors) do
      say("- " .. row:text(1) .. " " .. row:text(2) .. " " .. cell(row:text(3)) .. " " .. cell(steps(row:text(4))))
    end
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

local events = assert(Link.follow(own))
assert(Link.write(own .. "/ctl", "view"))
local what = "start"
local function show()
  State.during("Reading the records", function() assert(Link.write(own .. "/body", shown(what))) end)
end
show()
for event in events do
  if event["kind"] == "press" then
    local pressed = Json.string_of(event["text"]) or ""
    if pressed ~= "refresh" then what = pressed end
    show()
  end
end
