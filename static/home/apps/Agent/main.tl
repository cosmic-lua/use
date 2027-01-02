--- Starts an agent, or shows a conversation with one. The conversation belongs to /mnt/agent ([`cosmic.agent.srv`], services/agent.tl), and this
--- window only shows it.
---
---     Agent [COMPANY] [MODEL] [EFFORT]
---     Agent MODEL [EFFORT]
---     Agent [COMPANY] ID
---
--- The first two begin a conversation, and the third one shows one of the list that `Agents` shows. COMPANY is `anthropic`, `gemini`, `openai` or `openrouter`, whose API
--- answers with the person's key, or `claude` for the Claude Code of the computer. With `any` or nothing, the window lists the models,
--- if none was chosen before. The apps Claude, Gemini, GPT and OpenRouter pass theirs.
---
--- The text of the window is always made from `log` (lib/told.tl), and `event` says when there is more of it. So two windows can show one conversation, and
--- they show what another program sends too. Nothing is lost with a window. What another program prints here is no part of the conversation: it goes
--- with the next line of it.
---
--- The agent works on without its window: services/agent.tl runs its programs (lib/loops.tl). This program only says which window they belong to, in the file
--- `files/window` of the conversation, with its folder and what its shell has bound. They do not get what that shell has exported. If two windows show one
--- conversation, they belong to the first one, until the other one sends a text. If another computer has the conversations
--- (a line of the script `namespace` mounts /mnt/agent from it), this program runs those of its agents, which can so use the windows and files here while it shows them.
---
--- A conversation with Claude Code belongs to the computer that has it (`cosmic serve agent`, at [`Talks.COMPUTER`]), and its agent uses the windows and files here.
---
--- `Model`, `Effort` and `Key` in the tag ask for another one. `Work` gives the open comments on the windows to the agent, and `Work practice/`
--- those on all files of that folder. Any other line that the person types goes to the agent.

local Apps = require("lib.apps")
local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Comments = require("lib.comments")
local Complete = require("lib.complete")
local Env = require("cosmic.env")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Models = require("cosmic.agent.models")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Settings = require("lib.settings")
local State = require("lib.state")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Talks = require("lib.talks")
local Told = require("lib.told")
local Win = require("lib.win")

local own <const> = Win.own
--- The folder where the person ran this program.
local folder <const> = assert(sys.getcwd())
local EFFORTS <const> = Complete.EFFORTS

--- The event of a press, with the values of the forms.
local type Event = {string: Json.Value}
local function word(event: Event, name: string): string return Json.string_of(event[name]) or "" end

--- Ends this program, because its words name nothing that is there.
local function refuses(why: string): never
  -- The next line in this window is a command again, and no text for this program. Without /mnt/agent, the next text tries again.
  if Talks.answers() then assert(Win.write(own .. "/consctl", "fieldoff")) end
  local _, _ = Fs.stderr:write(why .. "\n")
  Proc.exit(1)
end

--- Who has the conversations ([`Talks.far`]). Another computer asks the models with its own keys.
local far = Talks.far()
--- The folder of the conversations that are not with Claude Code, and whether another computer has all of them.
local here <const>, elsewhere <const> = Talks.AT, far ~= ""

--- Takes the conversations of the person's computer if `its` is true, and those of this page if not. Does nothing if another computer has all of them.
local function computers(its: boolean)
  if elsewhere then return end
  Talks.AT = if its then Talks.COMPUTER else here end
  far = Talks.far()
end

--- What the words of this program say: the conversation or "", the company or `any`, the model or "", and the effort or "".
local function given(): string, string, string, string
  local first, second, third = arg[1] or "", arg[2] or "", arg[3] or ""
  -- The other computer can answer later, as after the page loads again. So this does not ask it.
  local id = if Talks.is_id(second) then second else first end
  if far ~= "" and Talks.is_id(id) and Talks.model(id) == nil then
    return id, if id == second then first else "any" end, "", ""
  end
  local is_company = first == "any" or first == "claude" or Talks.COMPANIES[first] ~= nil
  -- `Claude ID` shows a conversation too, also while the computer is away.
  local named = if second ~= "" and Talks.settings(second) ~= nil then second else first end
  local settings = Talks.settings(named)
  if settings ~= nil then
    return named, if named == second then first else "any" end, settings["model"] or "", settings["effort"] or ""
  end
  -- The computer can have it.
  if first == "claude" and Talks.is_id(second) then
    computers(true)
    return second, if third ~= "" then third else first end, "", ""
  elseif Talks.is_id(first) and Talks.model(first) == nil and Talks.settings(first, Talks.COMPUTER) ~= nil then
    computers(true)
    return first, "any", "", ""
  end
  if first == "" or is_company then
    local company = if first == "" then "any" else first end
    -- `Claude opus` is short for `Agent claude/opus`.
    local model = if company == "claude" and second ~= "" and second:find("/", 1, true) == nil then company .. "/" .. second else second end
    if model == "" then return "", company, "", third end
    local known = Talks.model(model)
    if known == nil then
      refuses("Agent: no such conversation or model: " .. second)
    end
    return "", company, known, third
  end
  local model = Talks.model(first)
  if model == nil then
    refuses("Agent: no such conversation, company or model: " .. first)
  end
  return "", "any", model, second
end

--- Returns a button for each of the values `names` of the setting `what`.
local function buttons(names: {string}, what: string): string
  local out: mut {string} = {}
  for _, name in ipairs(names) do
    out[#out + 1] = "[" .. name .. "](<!" .. what .. " " .. name .. ">)"
  end
  return table.concat(out, " ")
end

--- Returns the models that the person can choose in a window for `company`.
local function menu(company: string): string
  local rows <const>: {{string}} = {
    { "claude", "Claude Code of " .. (if far ~= "" then far else "your computer" end) .. ": " .. buttons(Complete.MODELS["claude"]!, "model") },
    { "anthropic", "Claude, with a key of Anthropic: " .. buttons(Complete.MODELS["anthropic"]!, "model") },
    { "gemini", "Gemini: " .. buttons(Complete.MODELS["gemini"]!, "model") },
    { "openai", "GPT: " .. buttons(Complete.MODELS["openai"]!, "model") },
    { "openrouter", "OpenRouter: type the name of a model, such as `" .. Models.FIRST["openrouter"]! .. "`" },
  }
  local out: mut {string} = {}
  for _, row in ipairs(rows) do
    local its = row[1]!
    if company == its or (company == "any" and (its ~= "claude" or far ~= "" or Talks.answers(Talks.COMPUTER))) or (company == "claude" and its == "anthropic") then
      out[#out + 1] = "- " .. row[2]!
    end
  end
  return "**Which model?**\n\n" .. table.concat(out, "\n")
end

--- Says how the Claude Code of the computer gets into this page.
local function unreached(): string
  -- An app has its own sign-in to the computer, at this address.
  local host = Env.get("COMPUTER")
  local port = if host ~= nil then host:match(":(%d+)$") or "8100" else "8100" end
  return "This page has no way to the **Claude Code** of your computer. Run these lines in two terminals of your computer, and " ..
    (if host ~= nil then "[Sign in](" .. host .. "/sign-in) with the code that the second one prints" else "open the address that the second one prints" end) .. ":\n\n```\n" ..
    "cosmic serve agent\ncosmic machine --page " .. port .. " --service agent\n```\n\n"
end

--- Returns the values of the forms in the transcript as a Markdown list, with a blank line before it, or "" if `event` has none. A block `form` here would be a
--- new form in the transcript, and the next press would send its old values.
local function pressed_values(event: Event): string
  local lines: mut {string} = {}
  for name, value in pairs(Json.object_of(event["values"]) or {}) do
    local on = Json.boolean_of(value)
    lines[#lines + 1] = "- " .. name .. ": " .. (if on ~= nil then (if on then "[x]" else "[ ]" end) else Json.string_of(value) or "" end)
  end
  if #lines == 0 then return "" end
  table.sort(lines)
  return "\n\n" .. table.concat(lines, "\n")
end

--- Adds the words of the settings to the tag. Only a new window gets them, because the person can remove them.
local function words_in_tag()
  local out = String.trim(assert(Win.read(own .. "/tag")):match("^[^|]*") or "")
  for _, one in ipairs(String.split(Settings.now().agent!.tag!, " ")) do
    if (" " .. out .. " "):find(" " .. one .. " ", 1, true) == nil then out = out .. " " .. one end
  end
  assert(Win.write(own .. "/ctl", "tag " .. out))
end

--- Returns how many bytes `one` and `other` have in common at their start.
local function common(one: string, other: string): integer
  if String.starts_with(other, one) then return #one end
  local at = 0
  while one:sub(at + 1, at + 4096) == other:sub(at + 1, at + 4096) do
    at = at + 4096
  end
  while one:byte(at + 1) == other:byte(at + 1) do
    at = at + 1
  end
  return at
end

--- Returns the end of the last whole line in the first `at` bytes of `text`.
local function line_end(text: string, at: integer): integer
  local out = at
  while out > 0 and text:byte(out) ~= 10 do
    out = out - 1
  end
  return out
end

--- Returns where the text `there` of this window has what `before` has after its first `stays` bytes: how many bytes stay, and how many `there` has for them.
--- The person can have changed something in some lines, and another program can have printed at the end. Returns 0 and 0 if the whole text must be written.
local function place(before: string, there: string, stays: integer): integer, integer
  -- The window keeps only the end of a long text. The first character can be a part of one.
  if #there > 262144 and String.ends_with(before, there:sub(9)) then
    local at = #there - (#before - stays)
    if at > 8 then return stays, at end
    return 0, 0
  end
  local whole = line_end(before, stays)
  local kept = before:sub(1, whole)
  local _, lines = kept:gsub("\n", "")
  local at = 0
  for _ = 1, lines do
    local ends = there:find("\n", at + 1, true)
    if ends == nil then return 0, 0 end
    at = ends
  end
  -- With other lines above, the last one that stays is not there.
  local last = kept:match("[^\n]*\n$") or ""
  if not String.ends_with(there:sub(1, at), last) then return 0, 0 end
  return whole, at
end

--- Shows `now` in the place of `before`, the text that this window had. Writes only from the first line that differs, because an answer comes in many small
--- pieces, and because the person can have made choices in a form above.
local function put(before: string, now: string)
  if now == before then return end
  local there = assert(Win.read(own .. "/body"))
  local stays = common(before, now)
  if stays < #before then stays = line_end(now, stays) end
  local at = stays
  if there ~= before then
    stays, at = place(before, there, stays)
  end
  if at > 0 and at == #there then
    assert(Win.write(own .. "/cons", now:sub(stays + 1)))
    return
  end
  -- An address counts characters. A write to `body` would be a message for this program.
  local characters = assert(utf8.len(there, 1, at))
  assert(Win.write(own .. "/addr", if at > 0 then "#" .. tostring(characters) .. ",$" else "," end))
  assert(Win.write(own .. "/data", now:sub(stays + 1)))
end

Poll.run(function()
  local bell: Channel.Queue<boolean> = Channel.new({ capacity = 1, overflow = "drop_newest" })
  local function ring()
    local _, _ = bell:try_send(true)
  end
  local events = Win.events()
  -- First, so that what comes now is a text for the agent.
  assert(Win.write(own .. "/consctl", "fieldon"))
  Talks.wait()
  local id, company, model, effort = given()
  if id == "" then
    local last = Settings.now().agent!
    local known = Talks.model(last.model or "")
    if model == "" and known ~= nil and (company == "any" or company == (Talks.company(known) or known:match("^[^/]+"))) then
      model = known
    elseif model == "" and company ~= "any" then
      model = if company == "openrouter" then "openrouter/" .. Models.FIRST[company]! else Models.FIRST[company] or company end
    end
    if effort == "" and company == "any" then effort = last.effort or "" end
  end
  assert(Win.write(own .. "/ctl", "stops\nview"))
  if Fs.read("/prog/self/resume") == nil then words_in_tag() end
  if id ~= "" and far ~= "" and not elsewhere then
    Win.resumes({ "claude", id, company })
  else
    Win.resumes()
  end

  local told = Told.new()
  --- What this window says itself, below the transcript, and what it waits for.
  local note = ""
  local needs: string? = nil
  --- Whether the window has asked for a model, so that a typed name chooses one, and the company whose key it asks for, or "".
  local choosing, asks = false, ""
  --- The texts that wait until an agent can answer.
  local held: mut {string} = {}
  for _, text in ipairs(Json.decode_array(Env.get("AGENT_WAITS") or "[]")!) do
    table.insert(held, Json.string_of(text) or "")
  end
  assert(Env.set("AGENT_WAITS", nil))
  --- Whether `told` has all that the log had at the start, and whether an answer to the person has ended since then.
  local ready, done = id == "", false
  --- Whether the window has shown the log as it was at the start, so that an end of an answer is a new one.
  local caught = id == ""
  --- Whether the other computer does not answer now, and whether a text that waits is to go once it answers.
  local away, resend = false, false
  --- Whether the conversation is to begin once the other computer answers, and whether a program runs those of the agent now.
  local begins, looped = false, false
  --- Whether a task asks each second if the other computer answers.
  local asking = false
  --- The text that goes to another computer now, or whose write failed, and whether the log has shown it since: that computer can have taken it all the same.
  local sending: string? = nil
  local came = false
  --- How many of the lists of steps in `files/steps` `told` has, in bytes, and the number of texts that wait for their turn.
  local listed, waiting = 0, 0
  local before, reported = assert(Win.read(own .. "/body")), ""

  --- Returns the folder with the files of the conversation.
  local function talk(): string return Talks.AT .. "/" .. id end

  --- Returns the first line, which says who answers.
  local function heading(): string
    if id == "" then return "" end
    if far ~= "" then
      return "*" .. (if model ~= "" then model .. (if effort ~= "" then ", with " .. effort .. " effort," else "" end) .. " answers at " .. far .. ". " else "" end) .. "The conversation is " .. talk() .. ".*"
    end
    local its = Talks.company(model)
    return "*" .. model .. " answers here" .. (if its ~= nil then " by the API of " .. (Talks.COMPANIES[its] or its) else "" end) .. (if effort ~= "" then ", with " .. effort .. " effort" else "" end) .. ". The conversation is " .. talk() .. ".*"
  end

  --- Reads what the conversation has beside its log.
  local function look()
    if id == "" then return end
    local settings = Talks.settings(id)
    if settings ~= nil then
      model, effort = settings["model"] or "", settings["effort"] or ""
    end
    local said, _ = Fs.read(talk() .. "/status")
    local status = Json.decode_object(said or "")
    waiting = if status ~= nil then Json.integer_of(status["waiting"]) or 0 else 0 end
    looped = status ~= nil and status["loop"] == true
  end

  --- Gives `told` the lists of steps that are new. Returns whether there were any.
  local function lists(): boolean
    if id == "" then return false end
    local text, _ = Fs.read(talk() .. "/files/steps")
    local more = (text or ""):sub(listed + 1):match("^.*\n") or ""
    for line in more:gmatch("[^\n]+") do
      local one = Json.decode_object(line)
      if one ~= nil then
        table.insert(told.written, { line = Json.integer_of(one["line"]) or 0, text = Json.string_of(one["text"]) or "" })
      end
    end
    listed = listed + #more
    return more ~= ""
  end

  --- Tells the state of the conversation, for the person and for other agents. A report wakes this program again, as an event.
  local function report()
    local state: State.Word = if needs ~= nil or #told.questions > 0 then "waits" elseif told.works then "works" elseif told.why ~= nil and told.why ~= "stopped" then "failed"
      elseif done and told.why == nil and Win.sender(told.asked) == nil then "done" else "idle" end
    local msg = ""
    if state == "waits" then
      msg = needs or "asks"
    elseif state == "failed" then
      msg = told.why!
    elseif state == "works" then
      local share = told:share()
      msg = (if waiting > 0 then tostring(waiting) .. " waiting" else "" end) .. (if waiting > 0 and share ~= "" then ", " else "" end) .. share
    end
    -- How full the context is has its place in the tag when the agent does not work.
    local full = if told.works then "" else told:full() end
    local step = told:step()
    local all = table.concat({ state, msg, full, step }, "\n")
    if all == reported then return end
    reported = all
    State.tell(state, msg)
    assert(Win.write(own .. "/status", if full ~= "" then "[" .. full .. "](<!Context>)" else "" end))
    assert(Win.write(own .. "/ctl", String.trim("above " .. step)))
  end

  --- Shows what is new.
  local function show()
    if not ready then return end
    -- Also those that came after the last line of the log.
    told:catches(told.line + 1)
    local parts: mut {string} = {}
    for _, part in ipairs({ heading(), told:text(), if away then "**" .. far:gsub("^your", "Your") .. " does not answer.** This window tries again each second." .. (if elsewhere then "" else "\n\n" .. unreached() end) else "" end, note }) do
      if part ~= "" then parts[#parts + 1] = part end
    end
    local now = table.concat(parts, "\n\n") .. (if told.works then "" else "\n\n" end)
    report()
    put(before, now)
    before = now
  end

  --- Whether this program runs those of an agent of another computer.
  local holding = false
  local holds = Poll.lock("the window gives the tools outside of a task")
  --- Gives the agent the tools of this machine: says that its programs belong to this window, if they have none or a text goes from here. If another computer
  --- has the conversation, this program runs them itself, unless another one does.
  local function gives()
    if id == "" then return end
    -- One at a time: a text must not go before this is done.
    local locked, _ = holds:acquire()
    if locked == nil then return end
    local _released <close> = Defer.new(function() holds:release() end)
    if far == "" then
      local its = Talks.place(id).window
      if #held == 0 and its ~= "" and its ~= own then return end
      -- If this fails, so does the next text.
      local _, _ = Talks.belongs(id, { window = own, folder = folder, binds = Env.get("BINDS") or "" })
      return
    end
    if holding then return end
    -- The transcript of a model with an API that has no tools of its own computer is about the files of the machine where it began.
    if Talks.company(model) ~= nil and not ((Talks.settings(id) or {})["tools"] or ""):find("own", 1, true) then
      return
    end
    holding = true
    local known: Channel.Queue<boolean> = Channel.new({ capacity = 2 })
    Poll.spawn(function()
      local had = false
      -- Here, because few windows need it.
      local Loops = require("lib.loops")
      local _, _ = Loops.hold(id, folder, function(_: function())
        had = true
        local _, _ = known:try_send(true)
      end)
      holding = false
      known:close()
      if not had then return end
      -- If /mnt/agent goes and comes back, this can end after the files are there again.
      look()
      if not looped then gives() end
    end)
    local _, _ = known:receive()
  end

  --- Has the texts and the presses take their turns, so that none passes one that waits.
  local turns = Poll.lock("the window takes a text outside of a task")
  local function in_turn(does: function())
    local turn, _ = turns:acquire()
    if turn == nil then return end
    does()
    turns:release()
    ring()
  end

  --- Sends the texts that wait, once the other computer answers again.
  local sends_again: function() = function() end

  --- Follows the log of the conversation.
  local function follow()
    -- How much of the log `told` has, in bytes. An offset has the same bytes also after /mnt/agent was away.
    local at = 0
    --- Takes the whole lines of `text`, and returns what is after them.
    local function takes(text: string): string
      local lines = text:match("^.*\n") or ""
      local worked = told.works
      local _ = lists()
      for line in lines:gmatch("([^\n]*)\n") do
        told:take(line)
        if sending ~= nil and line:find('"kind":"ask"', 1, true) ~= nil and String.trim(told.asked) == String.trim(sending!) then
          came = true
        end
      end
      at = at + #lines
      -- The words of an answer change nothing else.
      if lines == "" or not worked or lines:find('"kind":"[^r]') ~= nil or lines:find('"kind":"result"', 1, true) ~= nil then
        look()
      end
      done = not told.works and (done or (caught and lines:find('"kind":"end"', 1, true) ~= nil))
      if lines:find('"kind":"call"', 1, true) ~= nil then
        -- An action that goes on for a second gets its sign.
        Poll.spawn(function()
          if Clock.sleep(Clock.seconds(1)) ~= nil then ring() end
        end)
      end
      ready, caught, away = true, true, false
      if resend then
        resend = false
        Poll.spawn(sends_again)
      end
      ring()
      return text:sub(#lines + 1)
    end
    while true do
      -- `event` first: it then tells of all that comes after the log was read.
      local event, _ = sys.open(talk() .. "/event", sys.O_RDONLY)
      local log, _ = sys.open(talk() .. "/log", sys.O_RDONLY)
      if far ~= "" and (log == nil) ~= away then
        away = log == nil
        ready = true
        look()
        ring()
      end
      resend = far ~= "" and log ~= nil and #held > 0
      if event ~= nil and log ~= nil then
        -- Also after /mnt/agent was away.
        gives()
        local rest, changed = "", false
        while true do
          local more, _ = sys.pread(log, 65536, at + #rest)
          if more == nil then break end
          rest = rest .. more
          -- A first read shows all that is there at once: no old question or old failure comes as if it were new.
          if more == "" then
            rest = takes(rest)
            -- The program that ran those of the agent can be gone with its window.
            if changed then
              look()
              if not looped then gives() end
            end
            local grown, _ = sys.read(event, 65536)
            if grown == nil or grown == "" then break end
            changed = grown:find('"status"', 1, true) ~= nil
          end
        end
      end
      if event ~= nil then local _, _ = sys.close(event) end
      if log ~= nil then local _, _ = sys.close(log) end
      if Talks.lacks(id) then
        away = false
        told.works, told.questions, ready = false, {}, true
        note = "**" .. Talks.AT .. " has this conversation no more.**"
        ring()
        return
      end
      if Clock.sleep(Clock.seconds(1)) == nil then return end
    end
  end

  --- Whether /mnt/agent keeps the conversation, so that this window can show it again.
  local kept = id ~= ""
  --- Returns the lines of `ctl` for the tools and the folder of the agent. Claude Code gets the tools of this machine, and none of its own computer: `echo tools own machine >
  --- /n/agent/ID/ctl` gives it both. If another computer has all conversations, its agents have both from the start, and work in the folder of its service.
  local function tools(): string
    if elsewhere then return "tools own machine\n" end
    -- The folder of a conversation at the computer is one there.
    return "tools machine\n" .. (if far == "" then "dir " .. folder .. "\n" else "" end)
  end

  --- Begins the conversation.
  local function begin(): (true) | (nil, Failure)
    local ctl, why, errno = sys.open(Talks.AT .. "/clone", sys.O_RDWR)
    if ctl == nil then return nil, Failure.of_errno(errno, why, Talks.AT) end
    local said, unread, lost = sys.read(ctl, 4096)
    local its = if said ~= nil then said:match("^(%w+)\n") else nil end
    if its == nil then
      local _, _ = sys.close(ctl)
      return nil, if said == nil then Failure.of_errno(lost, unread, Talks.AT) else Failure.new(Talks.AT .. " gives no id") end
    end
    local wrote, unwrote, code = sys.write(ctl, (if model ~= "" then "model " .. model .. "\n" else "" end) .. tools() .. (if effort ~= "" then "effort " .. effort .. "\n" else "" end))
    local closed, unclosed, number = sys.close(ctl)
    if wrote == nil then return nil, Failure.of_errno(code, unwrote) end
    if not closed then return nil, Failure.of_errno(number, unclosed) end
    id = its
    Poll.spawn(follow)
    return true
  end

  --- Has the page take no key any more.
  local function asks_no_more()
    if asks ~= "" then assert(Win.write(own .. "/ctl", "hidden")) end
    asks = ""
  end

  --- Asks for the model or its key if one is missing. Otherwise begins the conversation, if there is none yet, and gives it the texts that waited.
  --- Returns whether an agent can answer.
  local function settle(): boolean
    begins = false
    --- Calls `settle` again once the other computer answers.
    local function waits()
      begins = true
      if asking then return end
      asking = true
      -- No file can tell that its files are there again.
      Poll.spawn(function()
        while begins do
          if Clock.sleep(Clock.seconds(1)) == nil then return end
          if Talks.answers() then
            in_turn(function()
              if begins then local _ = settle() end
            end)
          end
        end
        asking = false
      end)
    end
    local function missing(msg: string, why: string): boolean
      needs, note = msg, why
      return false
    end
    if model == "" and (far == "" or id == "") then
      choosing = true
      return missing("needs a model", menu(company))
    end
    local its = Talks.company(model)
    if id == "" then
      computers(its == nil)
      away = false
    end
    if far ~= "" and id == "" and not elsewhere and not Talks.answers() then
      asks_no_more()
      -- The wait for the answer can have set `away`.
      choosing, away = true, false
      waits()
      return missing("needs Claude Code", unreached() .. " [Try again](<!model " .. model .. ">)" .. (if company == "claude" then "\n\n" .. menu(company) else "" end))
    elseif far ~= "" then
      -- That computer says so itself if it has no key or no Claude Code.
      asks_no_more()
    elseif its ~= nil then
      local on, why, unsigned = Talks.backend(its, (model:gsub("^openrouter/", "")))
      if on == nil and unsigned then
        local called, host = Talks.COMPANIES[its] or its, Own.HOSTS[its] or ""
        if asks ~= its then
          asks = its
          assert(Win.write(own .. "/ctl", "hidden " .. host .. " " .. (Own.BEGINS[its] or "") .. " Type a key of " .. called .. " and press Enter"))
        end
        return missing("needs a key", "**" .. model .. "** needs a key of " .. called .. ". The key is stored outside of the machine and goes only to " .. host .. ". No program or agent can read it.")
      elseif on == nil then
        asks_no_more()
        return missing("needs another model", "**" .. model .. "** cannot answer: " .. tostring(why))
      end
    end
    asks_no_more()
    choosing, needs, note = false, nil, ""
    if id == "" then
      local begun, why = begin()
      if begun == nil and far ~= "" and Talks.answers() then
        -- It was gone without a word, and is back.
        begun, why = begin()
      end
      if begun == nil and far ~= "" and not Talks.answers() then
        away = true
        waits()
        return missing("needs " .. Talks.AT, "")
      end
      away = false
      if begun == nil then
        return missing("needs " .. Talks.AT, "**The conversation does not begin:** " .. tostring(why) .. " [Try again](<!model " .. model .. ">)")
      end
    end
    gives()
    while #held > 0 do
      if came then
        table.remove(held, 1)
        sending, came = nil, false
        continue
      end
      -- If the log is not read yet, or the same words can wait there, nothing tells this text from an older one. It can then go twice, and is never lost.
      sending = if far ~= "" and caught and waiting == 0 then held[1] else nil end
      local sent, why = Fs.write(talk() .. "/cons", held[1]!)
      if sent == nil then
        return missing("needs its agent", "**The agent does not take your words:** " .. tostring(why) .. " [Try again](<!model " .. model .. ">)")
      end
      table.remove(held, 1)
      sending, came = nil, false
      -- /mnt/agent keeps a conversation from its first text on.
      if not kept then
        kept = true
        if far ~= "" and not elsewhere then
          Win.resumes({ "claude", id, company })
        else
          Win.resumes({ company, id })
        end
      end
    end
    look()
    return true
  end

  sends_again = function()
    in_turn(function()
      if #held == 0 then return end
      local _ = settle()
    end)
  end

  --- Gives `text` to the agent, or keeps it until one can answer.
  local function asked(text: string)
    held[#held + 1] = text
    if not settle() then note = note .. "\n\n*Your words wait.*" end
  end

  --- Changes the setting `name` of the conversation, and of the next `Agent`.
  local function change(name: string, value: string)
    -- Another window can have changed it.
    look()
    if name == "model" and id ~= "" and not elsewhere and (Talks.company(value) == nil) ~= (far ~= "") and waiting == 0 and Fs.read(talk() .. "/log") == "" then
      -- The conversation has no text yet, also not from another window, and its folder has no agent for this model. So the window begins one in the other folder.
      if company == "any" then local _, _ = Settings.set("agent", name, value) end
      local _, _ = Fs.remove_tree(talk())
      local env = Env.all()
      if #held > 0 then env["AGENT_WAITS"] = assert(Json.encode(held)) end
      note = tostring(Proc.exec({ assert(Proc.executable()), "sh", "-c", Apps.functions() .. 'Agent "$@"', "sh", if company == "any" then "any" else Talks.company(value) or "claude" end, value, effort }, { env = env }))
      return
    end
    if id ~= "" and value ~= (if name == "model" then model else effort end) then
      local changed, why = Fs.write(talk() .. "/ctl", name .. " " .. value .. "\n")
      if changed == nil then
        note = "**" .. tostring(why) .. "**"
        return
      end
    end
    if name == "model" then model = value else effort = value end
    local ok = settle()
    if company ~= "any" then return end
    local kept_it, why = Settings.set("agent", name, value)
    if kept_it == nil and ok then
      note = "The next agent does not start with it: " .. tostring(why)
    end
  end

  --- Does what `what` and `value` say of the settings: `model`, `effort` or `key`. Without a value, asks for one.
  local function setting(what: string, value: string)
    if what == "key" then
      if far ~= "" then
        note = "**" .. far:gsub("^your", "Your") .. " uses its own keys.**"
        return
      end
      local its = Talks.company(model)
      if its == nil then
        note = "**" .. (if model == "" then "There is no model yet." else model .. " uses its own sign-in and no key." end) .. "** For an agent with a key, press `Model`."
        return
      end
      if Talks.backend(its, (model:gsub("^openrouter/", ""))) ~= nil then
        -- Only the person can delete a key. The next one is asked for after that.
        assert(Win.write(own .. "/ctl", "forget " .. Own.HOSTS[its]!))
        note = "Press the button to delete the key for " .. Own.HOSTS[its]! .. ". You can then type another one."
        return
      end
      local _ = settle()
    elseif what == "model" then
      local known = if value ~= "" then Talks.model(value) else nil end
      if known ~= nil then return change("model", known) end
      choosing = true
      note = (if value ~= "" then "There is no model " .. value .. ".\n\n" else "" end) .. menu(company)
    else
      for _, one in ipairs(EFFORTS) do
        if one == value then return change("effort", value) end
      end
      note = "**Which effort?** " .. buttons(EFFORTS, "effort")
    end
  end

  --- Does the setting that a line of the person changes and returns true, or returns false if the line is for the agent.
  local function sets(line: string): boolean
    if choosing and not line:find("%s") and Talks.model(line) ~= nil then
      setting("model", line)
      return true
    end
    -- `Model NAME` and `Effort NAME` are commands only if there is such a model or effort.
    local what, value = line:match("^(%u%l+)%s+(%S+)$")
    if value == nil then return false end
    local fits = what == "Model" and Talks.model(value) ~= nil
    for _, one in ipairs(EFFORTS) do
      fits = fits or (what == "Effort" and one == value)
    end
    if fits then setting(what!:lower(), value) end
    return fits
  end

  --- Gives the open comments of `where` to the agent. Returns false if there is no such place.
  local function comments(where: string): boolean
    local settings = if id ~= "" and far == "" then Talks.settings(id) else nil end
    local dir = if settings ~= nil then settings["dir"] or Own.HOME else folder end
    local found, _ = Comments.find(where, dir, false, own)
    if found == nil then return false end
    local text = Comments.listed(found)
    if text == "" then
      note = "There are no open comments " .. (if where ~= "" then "in " .. where else "on the open windows" end) .. "."
    else
      asked("Work on these comments:\n\n" .. text)
    end
    return true
  end

  --- Does what a text of the person says. A text of another program is always for the agent.
  local function hears(text: string)
    if text == "" then return end
    if Win.sender(text) == nil then
      if text == "Context" then
        if id == "" then
          note = "There is no conversation yet."
          return
        end
        local shown, why = Win.run("Context " .. id)
        if shown == nil then note = "**" .. tostring(why) .. "**" end
        return
      end
      local where = text:match("^Work%s+(%S+)$") or if text == "Work" then "" else nil end
      if (where ~= nil and comments(where)) or sets(text) then return end
    end
    asked(text)
  end

  --- The last text that went to the agent and when, and the texts that `Now` has sent already.
  local last, last_at = "", 0
  local gone: mut {string: boolean} = {}

  --- Shows the code and the whole output of the action `call` in the window `+Output`.
  local function output(call: string): (true) | (nil, Failure)
    local log, unread = Fs.read(talk() .. "/log")
    if log == nil then return nil, unread end
    local title, program, said, began = "", "", "", ""
    for line in log:gmatch("[^\n]+") do
      if line:find(call, 1, true) == nil then continue end
      local one = Json.decode_object(line)
      if one == nil or Json.string_of(one["id"]) ~= call then continue end
      local text = Json.string_of(one["text"]) or ""
      if one["kind"] == "call" then
        local input = Json.object_of(one["input"]) or {}
        title, began = Json.string_of(input["title"]) or Json.string_of(one["name"]) or "", Json.string_of(one["at"]) or ""
        program = Json.string_of(input["code"]) or (if one["input"] ~= nil then assert(Json.encode(one["input"]!, { layout = "expanded" })) else "" end)
      elseif one["kind"] == "result" then
        said = text
      end
    end
    local name = Win.path("+Output", folder)
    local there = Win.find(name)
    local its = if there ~= nil then there.id else "" end
    if its == "" then
      local made, unmade = Win.make(name)
      if made == nil then return nil, unmade end
      its = made
    end
    --- Returns `text` in a fence that it does not have.
    local function fenced(kind: string, text: string): string
      local fence = "```"
      while text:find(fence, 1, true) ~= nil do
        fence = fence .. "`"
      end
      return fence .. kind .. "\n" .. text .. (if String.ends_with(text, "\n") then "" else "\n" end) .. fence
    end
    local at = began:match("^[%d-]+T[%d:]+")
    local all = "**" .. title .. "**" .. (if at ~= nil then "\n\n```quiet\n" .. at .. "Z\n```" else "" end) .. "\n\n" .. fenced("lua", program) .. "\n\n" .. (if said == "" then "*no output*" else fenced("", said) end) .. "\n"
    local wrote, unwrote = Win.write(its .. "/body", all)
    if wrote == nil then return nil, unwrote end
    return Win.write(its .. "/ctl", "view\nclean\nshow")
  end

  --- Does what the press of a button or of a word in the tag says.
  local function presses(event: Event)
    local text = String.trim(word(event, "text"))
    local verdict, call = text:match("^(%l+) (%S+)$")
    if (verdict == "allow" or verdict == "deny") and call ~= nil then
      note = ""
      local decided, why = Fs.write(Talks.AT .. "/confirm", verdict .. " " .. id .. " " .. call .. "\n")
      if decided == nil then note = "**" .. tostring(why) .. "**" end
      return
    end
    if verdict == "output" and call ~= nil then
      local shown, why = output(call)
      if shown == nil then note = "**" .. tostring(why) .. "**" end
      return
    end
    local what, value = text:match("^(%a+)%s*(%S*)$")
    what = (what or ""):lower()
    if what == "model" or what == "effort" or (what == "key" and value == "") then
      return setting(what, value or "")
    end
    hears(if text == "" or text == "Context" then text else text .. pressed_values(event) end)
  end

  --- Ends the answer that runs, so that `text` comes next. The text comes by `cons` too, before this or after it.
  local function now(text: string)
    if id == "" or not told.works then return end
    if last == text and Clock.monotonic_ns() - last_at < Clock.seconds(2) then
      -- The agent has it already.
      if String.trim(told.asked) == text then return end
    else
      gone[text] = true
    end
    local _, _ = Fs.write(talk() .. "/ctl", "stop\n")
    hears(text)
  end

  if id ~= "" then Poll.spawn(follow) end
  if id == "" and model ~= "" then computers(Talks.company(model) == nil) end
  if far == "" then
    local _ = settle()
  else
    -- It can be gone without a word, and this then waits.
    Poll.spawn(function()
      in_turn(function() local _ = settle() end)
    end)
    Poll.spawn(function()
      if Clock.sleep(Clock.seconds(3)) == nil or (if id ~= "" then ready else needs ~= nil end) then
        return
      end
      ready, away = true, true
      ring()
    end)
  end
  Poll.spawn(function()
    for event in events do
      local kind = event["kind"]
      if kind == "stop" then
        -- A text can wait that is not in the log yet.
        local status, _ = Fs.read(talk() .. "/status")
        local nothing = status == nil and (far == "" or id == "" or Talks.lacks(id))
        if nothing or (status ~= nil and status:find('"state":"idle"', 1, true) ~= nil) then
          Proc.exit(130)
        end
        local _, _ = Fs.write(talk() .. "/ctl", "stop\n")
      elseif kind == "now" then
        in_turn(function() now(String.trim(word(event, "text"))) end)
      elseif kind == "press" then
        in_turn(function() presses(event) end)
      elseif kind == "typed" then
        in_turn(function()
          -- The event contains only the name of the key.
          if asks ~= "" and String.trim(word(event, "text")) == "key:" .. (Own.HOSTS[asks] or "") then
            local _ = settle()
          end
        end)
      elseif kind == "forgot" then
        in_turn(function() local _ = settle() end)
      end
      ring()
    end
    bell:close()
  end)
  Poll.spawn(function()
    for given_text in Win.texts() do
      local text = String.trim(given_text)
      in_turn(function()
        if gone[text] == true then
          gone[text] = nil
        else
          last, last_at = text, Clock.monotonic_ns()
          hears(text)
        end
      end)
    end
  end)
  repeat
    show()
    -- An answer can come in many small pieces.
    local slept = Clock.sleep(Clock.ms(50))
  until slept == nil or bell:receive() ~= true
end)
