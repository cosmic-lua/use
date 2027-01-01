--- Starts an agent, or shows a conversation with one. The conversation belongs to /mnt/agent ([`cosmic.agent.srv`], services/agent.tl), and this
--- window only shows it.
---
---     Agent [COMPANY] [MODEL] [EFFORT]
---     Agent MODEL [EFFORT]
---     Agent ID
---
--- The first two begin a conversation, and the last one shows one of /mnt/agent/index. COMPANY is `anthropic`, `gemini`, `openai` or `openrouter`, whose API
--- answers with the person's key, or the name of an agent service of the computer, such as `claude`. With `any` or nothing, the window lists the models,
--- if none was chosen before. The apps Claude, Gemini, GPT and OpenRouter pass theirs.
---
--- The text of the window is always made from `log` (lib/told.tl), and `event` says when there is more of it. So two windows can show one conversation, and
--- they show what another program sends too. Nothing is lost with a window. What another program prints here is no part of the conversation: it goes
--- with the next line of it.
---
--- This program also runs the agent of the conversation (lib/loops.tl). If two windows show one, the first one runs it.
---
--- `Model`, `Effort` and `Key` in the tag ask for another one. `Comments` gives the open comments on the windows to the agent, and `Comments practice/`
--- those on all files of that folder. Any other line that the person types goes to the agent.

local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Comments = require("lib.comments")
local Complete = require("lib.complete")
local Env = require("cosmic.env")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Loops = require("lib.loops")
local Models = require("cosmic.agent.models")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Settings = require("lib.settings")
local State = require("lib.state")
local String = require("cosmic.string")
local sys = require("cosmic.sys")
local Talks = require("lib.talks")
local Todo = require("lib.todo")
local Told = require("lib.told")
local Win = require("lib.win")

local own <const> = Win.own
--- The conversation of this window and the words that gave it, for a program that starts again.
local KEPT <const> = Talks.kept(own)
--- The folder where the person ran this program.
local folder <const> = assert(sys.getcwd())
local EFFORTS <const> = Complete.EFFORTS

--- The event of a press, with the values of the forms.
local type Event = {string: Json.Value}
--- What this window waits for: its words for the tag, and the kind of lib/state.tl.
local record Needs
  msg: string
  kind: string
end

local function word(event: Event, name: string): string return Json.string_of(event[name]) or "" end

--- Ends this program, because its words name nothing that is there.
local function refuses(why: string): never
  -- The next line in this window is a command again, and no text for this program.
  assert(Win.write(own .. "/consctl", "fieldoff"))
  local _, _ = Fs.stderr:write(why .. "\n")
  Proc.exit(1)
end

--- What the words of this program say: the conversation or "", the company or `any`, the model or "", and the effort or "".
local function given(): string, string, string, string
  local first, second, third = arg[1] or "", arg[2] or "", arg[3] or ""
  -- `Claude ID` shows a conversation too.
  local named = if first == "claude" and Talks.settings(second) ~= nil then second else first end
  local settings = Talks.settings(named)
  if settings ~= nil then return named, "any", settings["model"] or "", settings["effort"] or "" end
  if first == "" or first == "any" or first == "claude" or Talks.COMPANIES[first] ~= nil or Talks.offers(first) then
    local company = if first == "" then "any" else first end
    -- `Claude opus` is short for `Agent claude/opus`.
    local service = company ~= "any" and Talks.COMPANIES[company] == nil
    local model = if service and second ~= "" and second:find("/", 1, true) == nil then company .. "/" .. second else second end
    if model == "" then return "", company, "", third end
    local known = Talks.model(model)
    -- Each id has a digit. A model with one, such as claude-opus-5-6, has other characters too, and Claude Code itself refuses one that it does not know.
    if known == nil or (service and second:find("^%w*%d%w*$") ~= nil) then
      refuses("Agent: no such conversation or model: " .. second)
    end
    return "", company, known, third
  end
  local model = Talks.model(first)
  if model == nil then
    refuses("Agent: no such conversation, company, model or agent service: " .. first)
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
    { "claude", "Claude Code of your computer: " .. buttons(Complete.MODELS["claude"]!, "model") },
    { "anthropic", "Claude, with a key of Anthropic: " .. buttons(Complete.MODELS["anthropic"]!, "model") },
    { "gemini", "Gemini: " .. buttons(Complete.MODELS["gemini"]!, "model") },
    { "openai", "GPT: " .. buttons(Complete.MODELS["openai"]!, "model") },
    { "openrouter", "OpenRouter: type the name of a model, such as `" .. Models.FIRST["openrouter"]! .. "`" },
  }
  local out: mut {string} = {}
  for _, row in ipairs(rows) do
    local its = row[1]!
    if company == its or (company == "any" and (its ~= "claude" or Talks.offers(its))) or (company == "claude" and its == "anthropic") then
      out[#out + 1] = "- " .. row[2]!
    end
  end
  return "**Which model?**\n\n" .. table.concat(out, "\n")
end

--- Says how the agent service `name` of the computer gets into this page.
local function unreached(name: string): string
  -- An app has its own sign-in to the computer, at this address.
  local host = Env.get("COMPUTER")
  local port = if host ~= nil then host:match(":(%d+)$") or "8100" else "8100" end
  return "This page has no way to the agent service **" .. name .. "**. Run these lines in two terminals of your computer, and " ..
    (if host ~= nil then "[Sign in](" .. host .. "/sign-in) with the code that the second one prints" else "open the address that the second one prints" end) .. ":\n\n```\n" ..
    (if name == "claude" then "cosmic -e 'require(\"cosmic.agent.claude_code.srv\").run()'" else "# start " .. name end) .. "\ncosmic machine --page " .. port .. " --service " .. name .. "\n```\n\n"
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
  -- A window that ended is used again, and then it can have shown another conversation, for other words.
  local words <const> = table.concat(arg, " ")
  local before_restart, _ = Fs.read(KEPT)
  local kept, kept_words = (before_restart or ""):match("^(%w+) (.*)$")
  local id, company, model, effort = given()
  if id == "" and kept ~= nil and kept_words == words then
    local settings = Talks.settings(kept)
    if settings ~= nil then
      id, model, effort = kept, settings["model"] or "", settings["effort"] or ""
    end
  end
  if id == "" then
    local last = Settings.now().agent!
    local known = Talks.model(last.model!)
    if model == "" and known ~= nil and (company == "any" or company == (Talks.company(known) or known:match("^[^/]+"))) then
      model = known
    elseif model == "" and company ~= "any" then
      model = if company == "openrouter" then "openrouter/" .. Models.FIRST[company]! else Models.FIRST[company] or company end
    end
    if effort == "" and company == "any" then effort = last.effort! end
  end
  assert(Win.write(own .. "/ctl", "stops\nview"))
  if before_restart == nil then words_in_tag() end

  local told = Told.new()
  --- What this window says itself, below the transcript, and what it waits for.
  local note = ""
  local needs: Needs? = nil
  --- Whether the window has asked for a model, so that a typed name chooses one, and the company whose key it asks for, or "".
  local choosing, asks = false, ""
  --- The texts that wait until an agent can answer.
  local held: mut {string} = {}
  --- Whether `told` has all that the log had at the start, and whether an answer to the person has ended since then.
  local ready, done = id == "", false
  --- The list of steps of the agent, the list as the window shows it, and the number of texts that wait for their turn.
  local steps, listed, waiting = "", "", 0
  local before, reported = assert(Win.read(own .. "/body")), ""

  --- Returns the folder with the files of the conversation.
  local function talk(): string return Talks.AT .. "/" .. id end

  --- Returns the first line, which says who answers.
  local function heading(): string
    if id == "" then return "" end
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
    local list, _ = Fs.read(talk() .. "/files/todo")
    steps = list or ""
  end

  --- Writes the list of steps if the person changed it in the window.
  local function clicked()
    local shown = Todo.last(assert(Win.read(own .. "/body")), "now")
    if shown == nil or listed == "" or shown.text == listed then return end
    steps = shown.text
    local kept_it, why = Fs.write(talk() .. "/files/todo", steps)
    if kept_it == nil then note = "**" .. tostring(why) .. "**" end
  end

  --- Tells the state of the conversation, for the person and for other agents. A report wakes this program again, as an event.
  local function report()
    local state: string = if needs ~= nil or #told.questions > 0 then "blocked" elseif told.works then "working" elseif told.why ~= nil and told.why ~= "stopped" then "error"
      elseif done and told.why == nil and Win.sender(told.asked) == nil then "done" else "idle" end
    local msg, kind = "", ""
    local progress: integer? = nil
    if state == "blocked" then
      local its: Needs = needs or { msg = "asks", kind = "permission" }
      msg, kind = its.msg, its.kind
    elseif state == "error" then
      msg = told.why!
    elseif state == "working" then
      local now = Todo.current(steps)
      msg = (if waiting > 0 then tostring(waiting) .. " waiting" else "" end) .. (if waiting > 0 and now ~= nil then ", " else "" end) .. (now or "")
      progress = if now ~= nil then Todo.percent(steps) else nil end
    end
    local all = table.concat({ state, msg, kind, tostring(progress) }, "\n")
    if all == reported then return end
    reported = all
    State.tell(state, { msg = msg, kind = kind, progress = progress })
  end

  --- Shows what is new.
  local function show()
    if not ready then return end
    clicked()
    -- Nothing is in progress after the answer.
    local list = if told.works then steps else Todo.rested(steps) end
    listed = if told.works or Todo.percent(list) < 100 then list else "" end
    local parts: mut {string} = {}
    for _, part in ipairs({ heading(), told:text(), if listed ~= "" then "```todo now\n" .. listed .. "\n```" else "" end, note }) do
      if part ~= "" then parts[#parts + 1] = part end
    end
    local now = table.concat(parts, "\n\n") .. (if told.works then "" else "\n\n" end)
    report()
    put(before, now)
    before = now
  end

  --- Whether this program runs the agent.
  local holding = false
  --- How often to try yet to take the agent from a program that had it for one answer: it can be there for a moment after the end.
  local tries = 0
  local holds = Poll.lock("the window runs its agent outside of a task")
  --- Has this program run the agent, unless another one does.
  local function hold()
    -- One at a time: a text must not go before this is done.
    local locked, _ = holds:acquire()
    if locked == nil then return end
    local _released <close> = Defer.new(function() holds:release() end)
    if holding or id == "" then return end
    holding = true
    local known: Channel.Queue<boolean> = Channel.new({ capacity = 2 })
    Poll.spawn(function()
      local _, _ = Loops.hold(id, folder, false, function()
        -- If /mnt/agent goes and comes back, this can end after the files are there again.
        tries = 2
        local _, _ = known:try_send(true)
      end)
      holding = false
      known:close()
    end)
    local _, _ = known:receive()
  end

  --- Follows the log of the conversation.
  local function follow()
    -- How much of the log `told` has, in bytes. An offset has the same bytes also after /mnt/agent was away.
    local at = 0
    --- Takes the whole lines of `text`, and returns what is after them.
    local function takes(text: string): string
      local lines = text:match("^.*\n") or ""
      local worked = told.works
      for line in lines:gmatch("([^\n]*)\n") do
        told:take(line)
      end
      at = at + #lines
      -- The words of an answer change nothing else.
      if lines == "" or not worked or lines:find('"kind":"[^r]') ~= nil or lines:find('"kind":"result"', 1, true) ~= nil then
        look()
      end
      done = not told.works and (done or (ready and lines:find('"kind":"end"', 1, true) ~= nil))
      if lines:find('"kind":"end"', 1, true) ~= nil then tries = 2 end
      ready = true
      ring()
      return text:sub(#lines + 1)
    end
    while true do
      -- `event` first: it then tells of all that comes after the log was read.
      local event, _ = sys.open(talk() .. "/event", sys.O_RDONLY)
      local log, _ = sys.open(talk() .. "/log", sys.O_RDONLY)
      if event ~= nil and log ~= nil then
        -- Also after /mnt/agent was away.
        hold()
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
      if Fs.stat(Talks.AT .. "/index") ~= nil and Fs.stat(talk() .. "/ctl") == nil then
        told.works, told.questions, ready = false, {}, true
        note = "**/mnt/agent has this conversation no more.**"
        ring()
        return
      end
      if Clock.sleep(Clock.seconds(1)) == nil then return end
    end
  end

  --- Begins the conversation. An agent of a service gets the tools of this machine, and none of its own computer: `echo tools own machine >
  --- /mnt/agent/ID/ctl` gives it both.
  local function begin(): (true) | (nil, Failure)
    local ctl, why, errno = sys.open(Talks.AT .. "/clone", sys.O_RDWR)
    if ctl == nil then return nil, Failure.of_errno(errno, why, "/mnt/agent") end
    local its = assert(assert(sys.read(ctl, 4096)):match("^id (%w+)"))
    -- The folder of a service is one of its own computer.
    local here = Talks.company(model) ~= nil
    local wrote, unwrote, code = sys.write(ctl, "model " .. model .. "\n" .. (if here or String.starts_with(model, "claude") then "tools machine\n" else "" end) .. (if here then "dir " .. folder .. "\n" else "" end) .. (if effort ~= "" then "effort " .. effort .. "\n" else "" end))
    local closed, unclosed, number = sys.close(ctl)
    if wrote == nil then return nil, Failure.of_errno(code, unwrote) end
    if not closed then return nil, Failure.of_errno(number, unclosed) end
    id = its
    assert(Fs.write(KEPT, id .. " " .. words))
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
    local function missing(msg: string, kind: string, why: string): boolean
      needs, note = { msg = msg, kind = kind }, why
      return false
    end
    if model == "" then
      choosing = true
      return missing("needs a model", "question", menu(company))
    end
    local its = Talks.company(model)
    local name = model:match("^[^/]+") or model
    if its ~= nil then
      local on, why, unsigned = Talks.backend(its, (model:gsub("^openrouter/", "")))
      if on == nil and unsigned then
        local called, host = Talks.COMPANIES[its] or its, Own.HOSTS[its] or ""
        if asks ~= its then
          asks = its
          assert(Win.write(own .. "/ctl", "hidden " .. host .. " " .. (Own.BEGINS[its] or "") .. " Type a key of " .. called .. " and press Enter"))
        end
        return missing("needs a key", "auth", "**" .. model .. "** needs a key of " .. called .. ". The key is stored outside of the machine and goes only to " .. host .. ". No program or agent can read it.")
      elseif on == nil then
        asks_no_more()
        return missing("needs another model", "question", "**" .. model .. "** cannot answer: " .. tostring(why))
      end
    elseif not Talks.offers(name) then
      asks_no_more()
      choosing = true
      return missing("needs " .. name, "question", unreached(name) .. " [Try again](<!model " .. model .. ">)" .. (if company == "claude" then "\n\n" .. menu(company) else "" end))
    end
    asks_no_more()
    choosing, needs, note = false, nil, ""
    if id == "" then
      local begun, why = begin()
      if begun == nil then
        return missing("needs /mnt/agent", "question", "**The conversation does not begin:** " .. tostring(why) .. " [Try again](<!model " .. model .. ">)")
      end
    end
    hold()
    while #held > 0 do
      local sent, why = Fs.write(talk() .. "/cons", held[1]!)
      if sent == nil then
        return missing("needs its agent", "question", "**The agent does not take your words:** " .. tostring(why) .. " [Try again](<!model " .. model .. ">)")
      end
      table.remove(held, 1)
    end
    look()
    return true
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
      local its = Talks.company(model)
      if its == nil then
        note = "**" .. (if model == "" then "There is no model yet." else model .. " uses its own sign-in and no key." end) .. "** For an agent with a key, press `Model`."
        return
      end
      if Own.FACTOTUM ~= "" and Talks.backend(its, (model:gsub("^openrouter/", ""))) ~= nil then
        -- Only the person can delete a key. The next one is asked for after that.
        assert(Win.write(own .. "/ctl", "forget " .. Own.HOSTS[its]!))
        note = "Press the button to delete the key for " .. Own.HOSTS[its]! .. ". You can then type another one."
        return
      end
      if Own.FACTOTUM == "" then assert(Own.keep(its)) end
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
    local settings = if id ~= "" then Talks.settings(id) else nil end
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
      local where = text:match("^Comments%s+(%S+)$") or if text == "Comments" then "" else nil end
      if (where ~= nil and comments(where)) or sets(text) then return end
    end
    asked(text)
  end

  --- The last text that went to the agent and when, and the texts that `Now` has sent already.
  local last, last_at = "", 0
  local gone: mut {string: boolean} = {}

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
    local what, value = text:match("^(%a+)%s*(%S*)$")
    what = (what or ""):lower()
    if what == "model" or what == "effort" or (what == "key" and value == "") then
      return setting(what, value or "")
    end
    hears(if text == "" then "" else text .. pressed_values(event) end)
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

  if id ~= "" then
    assert(Fs.write(KEPT, id .. " " .. words))
    Poll.spawn(follow)
  end
  -- The log has no line when a program of the agent writes the list of steps, or when the person changes it in another window.
  Poll.spawn(function()
    while Clock.sleep(Clock.seconds(1)) ~= nil do
      if tries > 0 and not holding then
        tries = tries - 1
        hold()
      end
      local list, _ = Fs.read(talk() .. "/files/todo")
      if id ~= "" and (list or "") ~= steps then
        steps = list or ""
        ring()
      end
    end
  end)
  local _ = settle()
  --- Has the texts and the presses take their turns, so that none passes one that waits.
  local turns = Poll.lock("the window takes a text outside of a task")
  local function in_turn(does: function())
    local turn, _ = turns:acquire()
    if turn == nil then return end
    does()
    turns:release()
    ring()
  end
  Poll.spawn(function()
    for event in events do
      local kind = event["kind"]
      if kind == "stop" then
        -- A text can wait that is not in the log yet.
        local status, _ = Fs.read(talk() .. "/status")
        if status == nil or status:find('"state":"idle"', 1, true) ~= nil then Proc.exit(130) end
        local _, _ = Fs.write(talk() .. "/ctl", "stop\n")
      elseif kind == "now" then
        in_turn(function() now(String.trim(word(event, "text"))) end)
      elseif kind == "press" then
        in_turn(function() presses(event) end)
      elseif kind == "typed" then
        in_turn(function()
          -- The event contains only the name of the key.
          if asks ~= "" and String.trim(word(event, "text")) == "key:" .. (Own.HOSTS[asks] or "") then
            if Own.FACTOTUM == "" then assert(Own.keep(asks, "key:" .. Own.HOSTS[asks]!)) end
            local _ = settle()
          end
        end)
      elseif kind == "forgot" then
        in_turn(function() local _ = settle() end)
      end
      -- The person can have changed the list of steps.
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
