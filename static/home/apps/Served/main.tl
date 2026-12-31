--- A window for a conversation of /mnt/agent ([`cosmic.agent.files`]). This is for the trial branch alone: `Agent NAME` becomes it if the computer has an
--- agent service NAME.
---
---     Served NAME [MODEL] [EFFORT]
---     Served ID
---
--- The first line begins a conversation, and the second one shows one of /mnt/agent/index. The conversation belongs to /mnt/agent, and this window only
--- shows it: the text of the window is always made from `body`. So two windows can show one conversation, and nothing is lost with a window.

local Channel = require("cosmic.channel")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local State = require("lib.state")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Win = require("lib.win")

local own <const> = Win.own
local AGENTS <const> = "/mnt/agent"
--- The conversation of this window, for a program that starts again.
local KEPT <const> = (Env.get("HOME") or "/home") .. "/.served-" .. own

local function word(event: {string: Json.Value}, name: string): string
  return Json.string_of(event[name]) or ""
end

--- Begins a conversation, and returns its id.
local function begun(): string
  local ctl = assert(sys.open(AGENTS .. "/new/ctl", sys.O_RDWR))
  local id = assert(assert(sys.read(ctl, 4096)):match("^id (%w+)"))
  local model = arg[1]! .. (if (arg[2] or "") ~= "" then "/" .. arg[2]! else "" end)
  assert(sys.write(ctl, "model " .. model .. "\n" .. (if (arg[3] or "") ~= "" then "effort " .. arg[3]! .. "\n" else "" end)))
  assert(sys.close(ctl))
  return id
end

--- Returns the transcript `body` as this window shows it: the calls of the agent are one `steps` block (views/steps.tl), without what they gave.
local function shown(body: string): string
  local out: mut {string} = {}
  local steps: mut {string} = {}
  local marks, kind, count = "", "", 0
  local function rest()
    if #steps == 0 then return end
    out[#out + 1] = "```steps\n" .. table.concat(steps, "\n") .. "\n```\n"
    steps = {}
  end
  for line in String.lines(body) do
    if marks ~= "" then
      if line == marks then
        marks = ""
      else
        count = count + 1
        if count == 1 and kind == "call" then
          steps[#steps + 1] = "ran " .. line:sub(1, 200)
        elseif count == 1 and kind == "error" then
          steps[#steps + 1] = "failed: " .. line:sub(1, 200)
        end
      end
      continue
    end
    local begins, what = line:match("^(```+)(%l+)$")
    if begins ~= nil and (what == "call" or what == "result" or what == "error") then
      marks, kind, count = begins, what, 0
    elseif String.trim(line) ~= "" or #steps == 0 then
      rest()
      out[#out + 1] = line
    end
  end
  rest()
  return (table.concat(out, "\n"):gsub("%s+$", ""))
end

Poll.run(function()
  local bell: Channel.Queue<boolean> = Channel.new({ capacity = 1, overflow = "drop_newest" })
  local events = Win.events()
  local id = Fs.read(KEPT) or ""
  if id == "" then
    id = if Fs.stat(AGENTS .. "/" .. arg[1]! .. "/ctl") ~= nil then arg[1]! else begun() end
    assert(Fs.write(KEPT, id))
  end
  local talk <const> = AGENTS .. "/" .. id
  assert(Win.write(own .. "/consctl", "rawon"))
  assert(Win.write(own .. "/ctl", "stops\nview\nline"))
  --- What the window shows of the transcript, the calls that wait for a yes, and what this window says itself.
  local before = assert(Win.read(own .. "/body"))
  local calls: mut {string: string} = {}
  local note = ""
  --- Shows what is new. Returns whether the agent works.
  local function show(): boolean
    local body, unread = Fs.read(talk .. "/body")
    local status, _ = Fs.read(talk .. "/status")
    if body == nil or status == nil then
      note = "**" .. tostring(unread) .. "**"
      body, status = "", "{}"
    end
    local its, _ = Json.decode_object(status)
    local state, why = word(its or {}, "state"), Json.string_of((its or {})["why"])
    local now = shown(body)
    if now == "" then now = "*" .. (assert(Fs.read(talk .. "/ctl")):match("model ([^\n]+)") or "") .. " answers here, by " .. talk .. ".*" end
    if state == "asking" then
      for call, says in pairs(calls) do
        now = now .. "\n\n**May the agent do this?** " .. says .. "\n\n[Allow](<!allow " .. call .. ">) [Deny](<!deny " .. call .. ">)"
      end
      State.tell("blocked", { msg = "asks", kind = "permission" })
    elseif state == "busy" then
      State.working()
    else
      calls = {}
      State.tell(if why ~= nil and why ~= "stopped" then "error" else "idle" end, { msg = why })
    end
    if why ~= nil then now = now .. "\n\n" .. (if why == "stopped" then "*stopped*" else "**The turn failed:** " .. why end) end
    if note ~= "" then now = now .. "\n\n" .. note end
    now = now .. (if state == "busy" then "" else "\n\n" end)
    if now ~= before then
      if String.starts_with(now, before) then
        assert(Win.write(own .. "/cons", now:sub(#before + 1)))
      else
        -- A write to `body` would be a message for this program.
        assert(Win.write(own .. "/addr", ","))
        assert(Win.write(own .. "/data", now))
      end
      before = now
    end
    return state == "busy" or state == "asking"
  end
  -- A read of `confirm` waits, so another program does it.
  local confirm <close> = assert(Child.start({ assert(Proc.executable()), "sh", "-c", "cat " .. AGENTS .. "/confirm" }, { stdin = "null", stdout = "stream", timeout_ns = Child.FOREVER }))
  Poll.spawn(function()
    local from = assert(confirm.stdout_stream)
    local rest = ""
    while true do
      local data = from:read(65536)
      if not (data is string) then break end
      rest = rest .. data
      while true do
        local line, after = rest:match("^([^\n]*)\n(.*)$")
        if line == nil then break end
        rest = after or ""
        local one, _ = Json.decode_object(line)
        if one ~= nil and one["talk"] == id then
          local input = one["input"]
          calls[word(one, "id")] = "`` " .. word(one, "name") .. " " .. (if input ~= nil then assert(Json.encode(input)) else "" end):sub(1, 500) .. " ``"
          local _, _ = bell:try_send(true)
        end
      end
    end
  end)
  --- Asks the agent, or does what a button says. A refusal is shown.
  local function takes(given: string, pressed: boolean)
    local text = String.trim(given)
    note = ""
    local verdict, call = text:match("^(%l+) (%S+)$")
    if pressed and (verdict == "allow" or verdict == "deny") and call ~= nil then
      calls[call] = nil
      local done, why = Fs.write(AGENTS .. "/confirm", verdict .. " " .. id .. " " .. call .. "\n")
      if done == nil then note = "**" .. tostring(why) .. "**" end
    elseif text ~= "" then
      local done, why = Fs.write(talk .. "/cons", text)
      if done == nil then note = "**The agent does not have your words:** " .. tostring(why) end
    end
  end
  Poll.spawn(function()
    for event in events do
      if event["kind"] == "stop" then
        if not show() then Proc.exit(130) end
        local _, _ = Fs.write(talk .. "/ctl", "stop\n")
      elseif event["kind"] == "press" then
        takes(word(event, "text"), true)
      else
        -- Such as the state that this program reports itself.
        continue
      end
      local _, _ = bell:try_send(true)
    end
    bell:close()
  end)
  Poll.spawn(function()
    for text in Win.texts() do
      takes(text, false)
      local _, _ = bell:try_send(true)
    end
  end)
  while true do
    -- `body` has no way to wait for more, so this asks again while the agent works.
    if show() then
      if Clock.sleep(Clock.ms(150)) == nil then break end
    elseif bell:receive() ~= true then
      break
    end
  end
end)
