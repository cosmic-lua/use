--- A window for a conversation of /mnt/agent ([`cosmic.agent.files`]). This is for the trial branch alone: `Agent NAME` becomes it if the computer has an
--- agent service NAME.
---
---     Served NAME [MODEL] [EFFORT]
---     Served ID
---
--- `Agent NAME`, `Agent ID` and `Claude ID` become this app (apps/Agent).
---
--- The first line begins a conversation, and the second one shows one of /mnt/agent/index. The conversation belongs to /mnt/agent, and this window only
--- shows it: the text of the window is always made from `log` (lib/told.tl), and `event` says when there is more of it. So two windows can show one conversation, and
--- they show what another program sends too. Nothing is lost with a window. What another program prints here is no part of the conversation: it goes
--- with the next line of it.

local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local State = require("lib.state")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Talks = require("lib.talks")
local Told = require("lib.told")
local Win = require("lib.win")

local own <const> = Win.own
local AGENTS <const> = "/mnt/agent"
--- The conversation of this window and the words that gave it, for a program that starts again.
local KEPT <const> = (Env.get("HOME") or "/home") .. "/.served-" .. own

local function word(event: {string: Json.Value}, name: string): string
  return Json.string_of(event[name]) or ""
end

--- Begins a conversation, and returns its id. Claude Code gets the tool `run` of this machine, and none of its own computer: `echo tools own machine >
--- /mnt/agent/ID/ctl` gives it both.
local function begun(): string
  local ctl = assert(sys.open(AGENTS .. "/new/ctl", sys.O_RDWR))
  local id = assert(assert(sys.read(ctl, 4096)):match("^id (%w+)"))
  local model = arg[1]! .. (if (arg[2] or "") ~= "" then "/" .. arg[2]! else "" end)
  assert(sys.write(ctl, "model " .. model .. "\n" .. (if arg[1] == "claude" then "tools machine\n" else "" end) .. (if (arg[3] or "") ~= "" then "effort " .. arg[3]! .. "\n" else "" end)))
  assert(sys.close(ctl))
  return id
end

Poll.run(function()
  local bell: Channel.Queue<boolean> = Channel.new({ capacity = 1, overflow = "drop_newest" })
  local events = Win.events()
  local first = arg[1] or ""
  local before_restart, _ = Fs.read(KEPT)
  -- A window that ended is used again, and then it can have shown another conversation, for other words.
  local words <const> = table.concat(arg, " ")
  local kept, kept_words = (before_restart or ""):match("^(%w+) (.*)$")
  local id = if Talks.of(first) ~= nil then first elseif kept_words == words then kept or "" else "" end
  if id == "" then
    if not Talks.offers(first) then
      local _, _ = Fs.stderr:write("Served: no such conversation or agent service: " .. first .. "\n")
      Proc.exit(1)
    end
    id = begun()
  end
  assert(Fs.write(KEPT, id .. " " .. words))
  local talk <const> = AGENTS .. "/" .. id
  assert(Win.write(own .. "/consctl", "rawon"))
  assert(Win.write(own .. "/ctl", "stops\nview\nline"))
  local told = Told.new()
  --- What this window says itself, below the transcript.
  local note = ""
  local before, reported = assert(Win.read(own .. "/body")), ""
  --- Whether `told` has all that the log had at the start.
  local ready = false
  --- Shows what is new.
  local function show()
    if not ready then return end
    local now = told:text()
    if now == "" then
      local ctl, _ = Fs.read(talk .. "/ctl")
      now = "*" .. ((ctl or ""):match("model ([^\n]+)") or "The agent") .. " answers here, by " .. talk .. ".*"
    end
    if note ~= "" then now = now .. "\n\n" .. note end
    if not told.works then now = now .. "\n\n" end
    local state = if #told.questions > 0 then "blocked" elseif told.works then "working" elseif told.why ~= nil and told.why ~= "stopped" then "error" else "idle" end
    -- A report wakes this program again, as an event.
    if state ~= reported then
      reported = state
      State.tell(state, if state == "blocked" then { msg = "asks", kind = "permission" } elseif state == "error" then { msg = told.why } else {} end)
    end
    local there = assert(Win.read(own .. "/body"))
    -- The window keeps only the end of a long text.
    local whole = there == before or (#there > 262144 and String.ends_with(before, there))
    if whole and now == before then return end
    if whole and String.starts_with(now, before) then
      assert(Win.write(own .. "/cons", now:sub(#before + 1)))
    else
      -- A write to `body` would be a message for this program.
      assert(Win.write(own .. "/addr", ","))
      assert(Win.write(own .. "/data", now))
    end
    before = now
  end
  Poll.spawn(function()
    -- How much of the log `told` has, in bytes. An offset has the same bytes also after /mnt/agent was away.
    local at = 0
    --- Takes the whole lines of `text`, and returns what is after them.
    local function takes(text: string): string
      local lines = text:match("^.*\n") or ""
      for line in lines:gmatch("([^\n]*)\n") do
        told:take(line)
      end
      at = at + #lines
      ready = true
      local _, _ = bell:try_send(true)
      return text:sub(#lines + 1)
    end
    while true do
      -- `event` first: it then tells of all that comes after the log was read.
      local event, _ = sys.open(talk .. "/event", sys.O_RDONLY)
      local log, _ = sys.open(talk .. "/log", sys.O_RDONLY)
      if event ~= nil and log ~= nil then
        local rest = ""
        while true do
          local more, _ = sys.pread(log, 65536, at + #rest)
          if more == nil then break end
          rest = rest .. more
          -- A first read shows all that is there at once: no old question or old failure comes as if it were new.
          if more == "" then
            rest = takes(rest)
            local grown, _ = sys.read(event, 4096)
            if grown == nil or grown == "" then break end
          end
        end
      end
      if event ~= nil then local _, _ = sys.close(event) end
      if log ~= nil then local _, _ = sys.close(log) end
      if Fs.stat(AGENTS .. "/index") ~= nil and Fs.stat(talk .. "/ctl") == nil then
        told.works, told.questions, ready = false, {}, true
        note = "**/mnt/agent has this conversation no more.**"
        local _, _ = bell:try_send(true)
        return
      end
      if Clock.sleep(Clock.seconds(1)) == nil then return end
    end
  end)
  --- Asks the agent, or does what a button says. A refusal is shown.
  local function takes(given: string, pressed: boolean)
    local text = String.trim(given)
    note = ""
    local verdict, call = text:match("^(%l+) (%S+)$")
    if pressed and (verdict == "allow" or verdict == "deny") and call ~= nil then
      local done, why = Fs.write(AGENTS .. "/confirm", verdict .. " " .. id .. " " .. call .. "\n")
      if done == nil then note = "**" .. tostring(why) .. "**" end
    elseif text ~= "" then
      local done, why = Fs.write(talk .. "/cons", text)
      if done == nil then note = "**The agent does not have your words:** " .. tostring(why) end
    end
    local _, _ = bell:try_send(true)
  end
  Poll.spawn(function()
    for event in events do
      if event["kind"] == "stop" then
        -- A text can wait that is not in the log yet.
        local status, _ = Fs.read(talk .. "/status")
        if status == nil or status:find('"state":"idle"', 1, true) ~= nil then Proc.exit(130) end
        local _, _ = Fs.write(talk .. "/ctl", "stop\n")
      elseif event["kind"] == "press" then
        takes(word(event, "text"), true)
      end
    end
    bell:close()
  end)
  Poll.spawn(function()
    for text in Win.texts() do
      takes(text, false)
    end
  end)
  repeat
    show()
    -- An answer can come in many small pieces.
    local slept = Clock.sleep(Clock.ms(50))
  until slept == nil or bell:receive() ~= true
end)
