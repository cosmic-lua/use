--- What the programs of a window report about their work, by the Program Status Protocol (OSC 7501), revision 0.4:
--- https://www.superlogical.com/rex/docs/build/program-status. A program prints a report among its other output:
---
---     ESC ] 7501 ; state=blocked:kind=question:msg=QXBwbHk/ ESC \
---
--- `read` takes the reports out of the output, and `apply` changes the records of the window.
---
--- A program in Teal reports with the functions at the end of this file, and a script writes to the file `status` of its
--- window (/mnt/acme/README), such as `echo works 40% Pushing image > /mnt/acme/$winid/status`:
---
---     State.working("Pushing image", 40)
---     State.done("Image pushed")

local Clock = require("cosmic.clock")
local Codec = require("cosmic.codec")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local String = require("cosmic.string")

local record State
  --- What a program, or one of its tasks, does now. The record of the program itself has the id "".
  record Record
    id: string
    --- `idle`, `working`, `done`, `blocked` or `error`.
    mut state: string
    --- What a blocked program needs: `permission`, `question` or `auth`.
    kind?: string
    progress?: integer
    app?: string
    title?: string
    msg?: string
    --- When it began to work, in nanoseconds since 1970.
    since?: integer
  end
  type Records = mut {Record}
  --- What a report can say besides the state.
  record Told
    msg?: string
    progress?: integer
    kind?: string
    id?: string
    title?: string
  end
  --- A part of the output without its reports, the start of a report that is not complete yet, and the reports.
  record Output
    text: string
    rest: string
    reports: {string}
  end
end

local INTRO <const> = "\27]7501;"
--- The limits of the protocol, in bytes, and the number of records of a window.
local WHOLE_MOST <const>, KEY_MOST <const>, MSG_MOST <const>, TITLE_MOST <const>, ID_MOST <const>, DEEP_MOST <const>, RECORDS_MOST <const> = 4096, 16, 2732, 256, 128, 8, 256
--- The states in the order in which a window shows them, if it has several records.
local ORDER <const>: {string: integer} = { blocked = 1, error = 2, working = 3, done = 4, idle = 5 }
local KINDS <const>: {string: boolean} = { permission = true, question = true, auth = true }

--- Takes the reports out of `data`, the next part of the output. `rest` is the `rest` of the part before.
function State.read(rest: string, data: string): State.Output
  local all = rest .. data
  local out, reports: mut {string}, mut {string} = {}, {}
  local from = 1
  while true do
    local at, last = all:find(INTRO, from, true)
    -- A reset of the terminal removes the records too.
    local reset = all:find("\27c", from, true)
    if reset ~= nil and (at == nil or reset < at) then
      out[#out + 1] = all:sub(from, reset - 1)
      reports[#reports + 1] = "state=clear"
      from = reset + 2
      continue
    end
    if at == nil or last == nil then break end
    out[#out + 1] = all:sub(from, at - 1)
    local stop = all:find("%c", last + 1)
    local ended = if stop ~= nil then all:sub(stop, stop + 1) else "" end
    if stop == nil or ended == "\27" then
      -- The rest of a report that is too long is not kept. The report stays too long.
      return { text = table.concat(out), rest = all:sub(at, at + WHOLE_MOST) .. ended:sub(1, if #all - at > WHOLE_MOST then 1 else 0 end), reports = reports }
    end
    -- Another control character ends a report that is not complete, and belongs to the output.
    local size = if ended:sub(1, 1) == "\7" then 1 elseif ended == "\27\\" then 2 else 0 end
    if size > 0 and stop + size - at <= WHOLE_MOST then
      reports[#reports + 1] = all:sub(last + 1, stop - 1)
    end
    from = stop + size
  end
  -- The next part can complete the start of a report.
  local keep = 0
  for size = math.min(#INTRO - 1, #all - from + 1), 1, -1 do
    if all:sub(-size) == INTRO:sub(1, size) then
      keep = size
      break
    end
  end
  out[#out + 1] = all:sub(from, #all - keep)
  return { text = table.concat(out), rest = all:sub(#all - keep + 1), reports = reports }
end

--- Decodes the text of a report. Returns nil if it is not base64 of one line of UTF-8.
local function line_of(value: string): string?
  local bare = (value:gsub("=+$", ""))
  local text, _ = Codec.unbase64(bare .. ("="):rep(-#bare % 4))
  if text == nil or String.as_utf8(text) ~= text or text:find("%c") ~= nil or text:find("\xC2[\x80-\x9F]") ~= nil then
    return nil
  end
  -- Marks that change the direction of the text would also change the tag around it.
  return (text:gsub("\xE2\x80[\xAA-\xAE]", ""):gsub("\xE2\x81[\xA6-\xA9]", ""))
end

local function is_id(id: string): boolean
  if #id > ID_MOST then return false end
  local segments = String.split(id, "/")
  if #segments > DEEP_MOST then return false end
  for _, segment in ipairs(segments) do
    if #segment > 32 or segment:find("^[%w_.+-]+$") == nil then return false end
  end
  return true
end

--- Returns whether `body` is a report that changes something.
function State.right(body: string): boolean
  local none: State.Records = {}
  return State.apply(none, body)
end

--- Applies the report `body` to `records`, of which the last one changed last. Returns true if they changed.
function State.apply(records: State.Records, body: string): boolean
  local keys: mut {string: string} = {}
  for _, pair in ipairs(String.split(body, ":")) do
    local key, value = pair:match("^%s*(%l+)%s*=%s*([%w_.,+/=-]*)%s*$")
    if key == nil or value == nil then
      -- Without its id, the report of a task would replace that of the program.
      if pair:find("^%s*id%s*=") ~= nil then return false end
      continue
    end
    if #key > KEY_MOST then return false end
    keys[key] = value
  end
  local state, id = keys["state"] or "", keys["id"]
  if (state ~= "clear" and ORDER[state] == nil) or (id ~= nil and not is_id(id)) then
    return false
  end
  local msg, title = keys["msg"], keys["title"]
  if #(msg or "") > MSG_MOST or #(title or "") > TITLE_MOST or #(keys["app"] or "") > 32 then
    return false
  end
  local says, called = if msg ~= nil then line_of(msg) else "" end, if title ~= nil then line_of(title) else "" end
  if says == nil or called == nil then return false end
  local its = id or ""
  local since: integer? = nil
  for i = #records, 1, -1 do
    local one = assert(records[i]).id
    if one == its then since = records[i]!.since end
    if one == its or (state == "clear" and (its == "" or String.starts_with(one, its .. "/"))) then
      table.remove(records, i)
    end
  end
  if state == "clear" then return true end
  local progress = if keys["progress"] ~= nil and keys["progress"]!:find("^%d+$") ~= nil then math.tointeger(tonumber(keys["progress"]!)) else nil end
  local app, kind = keys["app"] or "", keys["kind"] or ""
  local now: State.Record = {
    id = its, state = state, kind = if state == "blocked" and KINDS[kind] == true then kind else nil end,
    progress = if (state == "working" or state == "blocked") and progress ~= nil and progress <= 100 then progress else nil end,
    app = if app:find("^[%w_.+-]+$") ~= nil then app else nil end, title = if called ~= "" then called else nil end, msg = if says ~= "" then says else nil end,
    since = if state == "working" then since or Clock.now_ns() else nil end,
  }
  records[#records + 1] = now
  if #records > RECORDS_MOST then table.remove(records, 1) end
  return true
end

--- Returns the record that a window shows: the first in the order blocked, error, working, done, idle. Of two with one state, the program itself is
--- first, and then the one that changed last.
function State.first(records: State.Records): State.Record?
  local best: State.Record? = nil
  for _, one in ipairs(records) do
    if best == nil or ORDER[one.state]! < ORDER[best.state]! or (one.state == best.state and best.id ~= "") then
      best = one
    end
  end
  return best
end

--- Returns what a record says besides its state.
local function says_of(one: State.Record): string
  local name = one.title or one.id
  return name .. (if name ~= "" and one.msg ~= nil then ", " else "" end) .. (one.msg or "")
end

--- Returns the state in words, such as `working 40%: Pushing image`.
function State.words(one: State.Record): string
  local says = says_of(one)
  return one.state .. (if one.progress ~= nil then " " .. tostring(one.progress) .. "%" else "" end) .. (if says ~= "" then ": " .. says else "" end)
end

--- Returns the words for the tag, such as `40% Pushing image`. The handle of the window shows the state itself.
function State.told(one: State.Record): string
  return String.trim((if one.progress ~= nil then tostring(one.progress) .. "% " else "" end) .. says_of(one))
end

--- Returns how long a record has worked at `now`, such as `5s`, `12m` or `2h`, and the time until this changes, in nanoseconds. It always has three
--- letters, so that the tag does not move. Returns nil if it does not work.
function State.worked(one: State.Record, now: integer): (string, integer) | (nil)
  if one.since == nil then return nil end
  -- The clock of the computer can go back.
  local past = math.max(now - one.since, 0)
  local seconds = past // 1000000000
  local size, unit = if seconds < 60 then 1 elseif seconds < 3600 then 60 else 3600 end, if seconds < 60 then "s" elseif seconds < 3600 then "m" else "h" end
  local text = tostring(seconds // size) .. unit
  return ("\u{a0}"):rep(3 - #text) .. text, size * 1000000000 - past % (size * 1000000000)
end

--- Returns a record as an object of JSON.
function State.plain(one: State.Record): {string: Json.Value}
  local out: mut {string: Json.Value} = { state = one.state }
  if one.id ~= "" then out["id"] = one.id end
  for name, value in pairs({ kind = one.kind or "", app = one.app or "", title = one.title or "", msg = one.msg or "" }) do
    if value ~= "" then out[name] = value end
  end
  if one.progress ~= nil then out["progress"] = one.progress end
  return out
end

--- Removes the records that end with the program: all but `done` and `error`.
function State.ended(records: State.Records)
  for i = #records, 1, -1 do
    local state = assert(records[i]).state
    if state ~= "done" and state ~= "error" then table.remove(records, i) end
  end
end

--- Removes the results that the person has now seen. The program itself is then idle, if it `runs`. Returns true if the records changed.
function State.seen(records: State.Records, runs: boolean): boolean
  local changed = false
  for i = #records, 1, -1 do
    local one = assert(records[i])
    if one.state == "done" or one.state == "error" then
      changed = true
      if one.id == "" and runs then
        records[i] = { id = "", state = "idle", app = one.app }
      else
        table.remove(records, i)
      end
    end
  end
  return changed
end

--- Returns the body of the report `state`. A task of the program has its own `id`.
function State.report(state: string, more?: State.Told): string
  local its: State.Told = more or { msg = "" }
  local out: mut {string} = { "state=" .. state }
  local function add(key: string, value: string?)
    if value ~= nil and value ~= "" then out[#out + 1] = key .. "=" .. value end
  end
  add("id", its.id)
  add("kind", its.kind)
  add("progress", if its.progress ~= nil then tostring(its.progress) else nil end)
  add("title", Codec.base64(its.title or ""))
  -- A longer message would make the report invalid.
  local msg = ((its.msg or ""):gsub("%c+", " "))
  if #msg > 2000 then msg = msg:sub(1, 1997):gsub("[\xC0-\xFF]?[\x80-\xBF]*$", "") .. "…" end
  add("msg", Codec.base64(msg))
  return table.concat(out, ":")
end

--- Reports `state` for this program on its standard output, as the functions below do.
function State.tell(state: string, more?: State.Told)
  assert(Fs.stdout:write(INTRO .. State.report(state, more) .. "\27\\"))
end

--- Reports that the program works. `progress` is a percentage.
function State.working(msg?: string, progress?: integer)
  State.tell("working", { msg = msg, progress = progress })
end

--- Reports that the program waits for the person. `kind` is what it needs: `permission`, `question` or `auth`.
function State.blocked(msg: string, kind?: string)
  State.tell("blocked", { msg = msg, kind = kind or "question" })
end

--- Reports a result, which the window shows until the person has seen it.
function State.done(msg?: string) State.tell("done", { msg = msg }) end

--- Reports a failure, which the window shows until the person has seen it.
function State.failed(msg: string) State.tell("error", { msg = msg }) end

--- Reports that the program waits, and that the person has nothing to do.
function State.idle() State.tell("idle") end

--- Reports that the program works on `msg` while `work` runs, and that it is idle after that.
function State.during(msg: string, work: function())
  State.working(msg)
  work()
  State.idle()
end

return State
