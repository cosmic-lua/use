--- What the program of a window reports about its work. The report is a line in the file `status` of the window (/mnt/acme/README): a word for the state, a
--- percentage if there is one, and what the program says. A program in Teal writes it with the functions at the end of this file, and a script with `echo`:
---
---     State.works("Pushing image", 40)
---
---     echo works 40% Pushing image > /mnt/acme/$winid/status

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local String = require("cosmic.string")

local record State
  --- What a program does now: `idle`, it `works`, it `waits` for the person, it is `done`, or it `failed`. The status of a conversation in /mnt/agent has
  --- the first three of these words too.
  enum Word
    "idle"
    "works"
    "waits"
    "done"
    "failed"
  end

  record Report
    state: State.Word
    progress?: integer
    msg?: string
    --- When it began to work, in nanoseconds since 1970.
    since?: integer
  end

  --- The states that a person has to know about, the most urgent first.
  URGENT: {State.Word}
end

State.URGENT = { "waits", "failed", "works", "done" }

local WORDS <const>: {string: State.Word} = { idle = "idle", works = "works", waits = "waits", done = "done", failed = "failed" }

--- The number of bytes of a message that the tag can need.
local MSG_MOST <const> = 2000

--- Returns `text` as one line of at most `MSG_MOST` bytes.
local function line_of(text: string): string
  -- Marks that change the direction of the text would also change the tag around it.
  local line = String.trim((String.as_utf8(text):gsub("%c+", " "):gsub("\xC2[\x80-\x9F]", " "):gsub("\xE2\x80[\xAA-\xAE]", ""):gsub("\xE2\x81[\xA6-\xA9]", "")))
  if #line <= MSG_MOST then return line end
  return line:sub(1, MSG_MOST - 3):gsub("[\xC0-\xFF]?[\x80-\xBF]*$", "") .. "…"
end

--- Returns the report of the line `text` in the file `status`, or nil if the line does not begin with the word for a state. `last` is the report before
--- it: the time of a work counts on.
function State.read(text: string, last?: State.Report): State.Report?
  local word, rest = line_of(text):match("^(%l+)%f[%s\0]%s*(.*)$")
  local state = WORDS[word or ""]
  if state == nil then return nil end
  local says = rest or ""
  local progress: integer? = nil
  if state == "works" or state == "waits" then
    local percent, more = says:match("^(%d+)%%%f[%s\0]%s*(.*)$")
    local n = math.tointeger(tonumber(percent or ""))
    if n ~= nil and n <= 100 and more ~= nil then progress, says = n, more end
  end
  local since: integer? = nil
  if state == "works" then
    since = if last ~= nil and last.since ~= nil then last.since else Clock.now_ns() end
  end
  return { state = state, progress = progress, msg = if says ~= "" then says else nil end, since = since }
end

--- Returns the state in words, such as `works 40%: Pushing image`.
function State.words(one: State.Report): string
  return one.state .. (if one.progress ~= nil then " " .. tostring(one.progress) .. "%" else "" end) .. (if one.msg ~= nil then ": " .. one.msg else "" end)
end

--- Returns the words for the tag, such as `40% Pushing image`. The handle of the window shows the state itself.
function State.told(one: State.Report): string
  return String.trim((if one.progress ~= nil then tostring(one.progress) .. "% " else "" end) .. (one.msg or ""))
end

--- Returns how long a program has worked at `now`, such as `5s`, `12m` or `2h`, and the time until this changes, in nanoseconds. It always has three
--- letters, so that the tag does not move. Returns nil if it does not work.
function State.worked(one: State.Report, now: integer): (string, integer) | (nil)
  if one.since == nil then return nil end
  -- The clock of the computer can go back.
  local past = math.max(now - one.since, 0)
  local seconds = past // 1000000000
  local size, unit = if seconds < 60 then 1 elseif seconds < 3600 then 60 else 3600 end, if seconds < 60 then "s" elseif seconds < 3600 then "m" else "h" end
  local text = tostring(seconds // size) .. unit
  return ("\u{a0}"):rep(3 - #text) .. text, size * 1000000000 - past % (size * 1000000000)
end

--- Returns whether the report is a result, which stays until the person has seen it, also after the end of the program.
function State.is_result(one: State.Report?): boolean
  return one ~= nil and (one.state == "done" or one.state == "failed")
end

--- Reports `state` for this program. A program without a window tells nobody, and neither does one that an agent runs: the window there shows the state of
--- the agent.
function State.tell(state: State.Word, msg?: string, progress?: integer)
  local own = Env.get("winid") or ""
  if own == "" or Env.get("agentid") ~= nil then return end
  local line = state .. " " .. (if progress ~= nil then tostring(progress) .. "% " else "" end) .. line_of(msg or "")
  -- The window can be closed, and its program still has work to finish.
  local _, _ = Fs.write("/mnt/acme/" .. own .. "/status", String.trim(line) .. "\n")
end

--- Reports that the program works. `progress` is a percentage.
function State.works(msg?: string, progress?: integer) State.tell("works", msg, progress) end

--- Reports that the program waits for the person.
function State.waits(msg: string) State.tell("waits", msg) end

--- Reports a result, which the window shows until the person has seen it.
function State.done(msg?: string) State.tell("done", msg) end

--- Reports a failure, which the window shows until the person has seen it.
function State.failed(msg: string) State.tell("failed", msg) end

--- Reports that the program waits, and that the person has nothing to do.
function State.idle() State.tell("idle") end

--- Reports that the program works on `msg` while `work` runs, and that it is idle after that.
function State.during(msg: string, work: function())
  State.works(msg)
  work()
  State.idle()
end

return State
