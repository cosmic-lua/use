--- What the program of a window reports about its work. The report is a line in the file `status` of the window (/mnt/acme/README): a word for the state, a
--- percentage if there is one, and what the program says. A program in Teal writes it with the functions at the end of this file, and a script with `echo`:
---
---     State.working("Pushing image", 40)
---
---     echo works 40% Pushing image > /mnt/acme/$winid/status

local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local String = require("cosmic.string")

local record State
  --- What a program does now.
  record Report
    --- `idle`, `working`, `done`, `blocked` or `error`.
    state: string
    progress?: integer
    msg?: string
    --- When it began to work, in nanoseconds since 1970.
    since?: integer
  end
end

--- The states by their words in the file `status`.
local STATES <const>: {string: string} = { waits = "blocked", works = "working", done = "done", failed = "error", idle = "idle" }

--- The number of bytes of a message that the tag can need.
local MSG_MOST <const> = 2000

--- Returns the word for `state` in the file `status`, or "".
function State.word(state: string): string
  for word, its in pairs(STATES) do
    if its == state then return word end
  end
  return ""
end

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
  local state = STATES[word or ""]
  if state == nil then return nil end
  local says = rest or ""
  local progress: integer? = nil
  if state == "working" or state == "blocked" then
    local percent, more = says:match("^(%d+)%%%f[%s\0]%s*(.*)$")
    local n = math.tointeger(tonumber(percent or ""))
    if n ~= nil and n <= 100 and more ~= nil then progress, says = n, more end
  end
  local since: integer? = nil
  if state == "working" then
    since = if last ~= nil and last.since ~= nil then last.since else Clock.now_ns() end
  end
  return { state = state, progress = progress, msg = if says ~= "" then says else nil end, since = since }
end

--- Returns the state in words, such as `working 40%: Pushing image`.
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
  return one ~= nil and (one.state == "done" or one.state == "error")
end

--- Reports `state` for this program: `idle`, `working`, `done`, `blocked` or `error`. A program without a window tells nobody, and neither does one
--- that an agent runs: the window there shows the state of the agent.
function State.tell(state: string, msg?: string, progress?: integer)
  local own = Env.get("winid") or ""
  if own == "" or Env.get("agentid") ~= nil then return end
  local line = State.word(state) .. " " .. (if progress ~= nil then tostring(progress) .. "% " else "" end) .. line_of(msg or "")
  -- The window can be closed, and its program still has work to finish.
  local _, _ = Fs.write("/mnt/acme/" .. own .. "/status", String.trim(line) .. "\n")
end

--- Reports that the program works. `progress` is a percentage.
function State.working(msg?: string, progress?: integer) State.tell("working", msg, progress) end

--- Reports that the program waits for the person.
function State.blocked(msg: string) State.tell("blocked", msg) end

--- Reports a result, which the window shows until the person has seen it.
function State.done(msg?: string) State.tell("done", msg) end

--- Reports a failure, which the window shows until the person has seen it.
function State.failed(msg: string) State.tell("error", msg) end

--- Reports that the program waits, and that the person has nothing to do.
function State.idle() State.tell("idle") end

--- Reports that the program works on `msg` while `work` runs, and that it is idle after that.
function State.during(msg: string, work: function())
  State.working(msg)
  work()
  State.idle()
end

return State
