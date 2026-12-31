--- An agent in a window. The body of the window is the transcript. The agent reads, changes and opens windows and files as any other program does,
--- and it runs lines of the shell.
---
---     Agent [COMPANY] [MODEL] [EFFORT]
---
--- cosmic's own agent (cosmic.agent) works in this program, with one tool, `run`: programs in Teal, which use the windows by lib/window.tl. The name of the model says who answers (cosmic.agent.choice):
---
--- - `opus`: the API of the company, with the person's key, or what listens at a Unix socket with the name of the company, such as `anthropic`.
--- - `claude/opus` and `antigravity/helium`: Claude Code or Antigravity on the person's computer, with its own sign-in. It answers at a socket of its
---   own, `claude` or `agy`, or at the path in the setting `claude_socket`. Without one, the machine starts it at its socket `computer`. COMPUTER is the address of the `cosmic machine --page` that gives it.
---
--- COMPANY is `any`, `anthropic`, `gemini`, `openai`, `openrouter`, `claude` or `antigravity`. The apps Claude, Antigravity, Gemini, GPT and OpenRouter
--- pass theirs.
---
--- The agent asks for a model if none is chosen and the company does not imply one. It asks for a key if none is stored. `Model`, `Effort` and `Key`
--- in its tag ask again. `Say` opens a window for a longer text to this agent (apps/Say). `Comments` gives the open comments on the windows to the model, and `Comments practice/` those on all files of that folder.
--- Any other line that the person types goes to the model.

local Agent = require("cosmic.agent")
local Channel = require("cosmic.channel")
local Child = require("cosmic.child")
local Comments = require("lib.comments")
local Choice = require("cosmic.agent.choice")
local Complete = require("lib.complete")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Inbox = require("cosmic.agent.inbox")
local Json = require("cosmic.json")
local Keys = require("cosmic.agent.keys")
local Link = require("lib.link")
local Machine = require("cosmic.machine")
local Models = require("cosmic.agent.models")
local Own = require("lib.own")
local Session = require("lib.session")
local Settings = require("lib.settings")
local Poll = require("cosmic.poll")
local Program = require("cosmic.agent.program")
local Proc = require("cosmic.proc")
local Sessions = require("cosmic.agent.sessions")
local State = require("lib.state")
local String = require("cosmic.string")
local Todo = require("lib.todo")
local Time = require("cosmic.time")
local Tools = require("cosmic.agent.tools")
local Worker = require("cosmic.agent.worker")
local sys = require("cosmic.sys")

local own = Link.own
local cwd <const> = assert(sys.getcwd())
-- lib.link has changed to the folder of the agent. A program that the agent starts is there already.
assert(Env.set("FROM"))
--- What a restarted agent needs to continue. The conversation itself is in the database of the sessions (lib/session.tl).
local KEPT <const> = (Env.get("HOME") or "/home") .. "/.agent-" .. own .. ".talk.json"

--- The system prompt: the person's agent.md.
local SYSTEM <const> = Own.text("agent.md")
--- The system prompt of an agent that runs its tools on its own server, which has no tools here.
local REMOTE <const> = Own.text("apps/Agent/remote.md")

--- The company of this agent, or "any".
local COMPANY <const> = arg[1] or "any"
local CALLED <const>: {string: string} = { anthropic = "Anthropic", antigravity = "Antigravity", claude = "Claude Code", gemini = "Google", openai = "OpenAI", openrouter = "OpenRouter" }
--- Returns the name of `company` for the person. Another company is that of a socket agent-NAME.
local function called(company: string): string return CALLED[company] or company end
--- Returns whether `company` is that of a socket /run/agent-NAME.sock, an agent that runs its tools on its own server.
local function remote(company: string): boolean
  return company ~= "" and company ~= "any" and CALLED[company] == nil
end
--- The short name of this window's model, or "" if no model is chosen yet.
local model = ""
--- The effort of the model, or "" for the default of the model.
local effort = ""
local EFFORTS <const> = Complete.EFFORTS

--- Returns the model that was last chosen in any window, or "" if there is none.
local function chosen(): string
  return Settings.now().agent!.model!
end

--- Returns whether the models of `company` run in a program on the person's computer, and not by an API with a key.
local function outside(company: string): boolean return Models.PROGRAMS[company] ~= nil end

--- Returns the value of the environment variable `name` for cosmic.agent. The person's settings come first.
local function variable(name: string): string?
  local path = if name == "COSMIC_CLAUDE_SOCKET" then Settings.now().agent!.claude_socket or "" else "" end
  return if path ~= "" then path else Env.get(name) end
end

--- Returns whether this machine has a way to the program of `company`.
local function reachable(company: string): boolean
  return Program.socket(if company == "antigravity" then "agy" else company end, variable) ~= nil or Machine.sockets()["computer"] ~= nil
end

--- Returns the company of the model `name`, or nil if no company has it.
local function company_of(name: string): string? return Choice.provider(name) end

--- Returns the backend for `model`. Returns nil and why if it cannot answer, and whether only its key is missing.
local function backend(): (Choice.Backend) | (nil, Failure, boolean)
  local company = company_of(model) or ""
  if outside(company) and not reachable(company) then
    local page = Env.get("COMPUTER")
    return nil, Failure.new(if page ~= nil then "[Sign in](" .. page .. "/sign-in) to your computer. `cosmic machine --page 8100` must run in a terminal there."
      else "This page has no way to your computer. Run `cosmic machine --page 8100` in a terminal there, and open the address that it prints." end), false
  end
  -- The file contains only names, so it is not secret, but [`Keys.read`] requires this mode.
  if Fs.stat(Own.KEYS) ~= nil then assert(Fs.chmod(Own.KEYS, 0x180)) end
  local keys = assert(Keys.read(Own.KEYS))
  local function env(name: string): string?
    return if name == Keys.VARIABLES[company] then keys[company] else variable(name) end
  end
  return Choice.backend(env, { provider = company, model = model })
end

--- The kind of the last output, which decides how to separate the next one.
local last: "words" | "step" | "none" = "none"
local waiting = ""
local flushed = 0
local writes = false

--- Adds the waiting text to the transcript. Tool calls can run together: the one that writes also writes the text that the others add meanwhile.
local function flush()
  if writes then return end
  writes = true
  while waiting ~= "" do
    local text = waiting
    waiting = ""
    local ok, why = Link.write(own .. "/add", text)
    if ok == nil then
      -- The next one tries again.
      waiting, writes = text .. waiting, false
      error(tostring(why))
    end
  end
  writes, flushed = false, Clock.monotonic_ns()
end

--- Returns the text that ends the last output.
local function apart(): string
  return if last == "step" then "```\n\n" elseif last == "words" then "\n\n" else "" end
end

--- Adds words of the model to the transcript as they arrive.
local function speak(text: string)
  if last == "step" then waiting = waiting .. apart() end
  last, waiting = "words", waiting .. text
  if Clock.monotonic_ns() - flushed > Clock.ms(60) then flush() end
end

--- Adds an action of the agent to the transcript. Consecutive actions share one `steps` block (views/steps.tl), which stays open for the next one.
local function step(text: string)
  if last ~= "step" then waiting = waiting .. apart() .. "```steps\n" end
  last, waiting = "step", waiting .. text:gsub("\n", " ") .. "\n"
  flush()
end

--- The texts that the model changed, and the person's undos in them that the model has not received yet.
local touched: mut {string: boolean} = {}
local news: mut {string} = {}
--- The requests of other programs that this turn answers, and the last text of the model.
local asks: mut {string} = {}
local said = ""
local type Event = {string: Json.Value}
--- The events that wait for the agent. `cosmic docs cosmic.agent.inbox` says when each kind goes to the model.
local inbox: Inbox.Queue<Event> = Inbox.new()
--- Wakes the program when an event arrives. It closes with the window.
local bell: Channel.Queue<boolean>? = nil
--- The number of messages for the model that arrived, and how many of them had arrived when the model last received some.
local arrived, given = 0, 0
--- Whether the person asked for the result of this turn, and not only other programs.
local for_person = false
--- Whether the model is working.
local works = false

--- Adds an event for the agent.
local function put(event: Event, kind: Inbox.Kind)
  inbox:add(event, kind)
  local _, _ = assert(bell):try_send(true)
end

--- Returns the next event, and waits for it if there is none. Returns nil if the window closes.
local function take(): Event?
  while true do
    local event = inbox:next()
    if event ~= nil then return event end
    local rung = assert(bell):receive()
    if rung == nil or rung == false then return nil end
  end
end

--- Reports the state of the agent (lib/state.tl), for the person and for other agents.
local function doing(state: string, msg?: string, kind?: string)
  State.tell(state, { msg = msg, kind = kind })
end

--- The todo list of the agent as it wrote it or last read it, or "", its name in the transcript, and whether it belongs to this turn.
local listed, list_name, lists = "", "", false
--- What the person changed in the list at the end of a turn, for the next one.
local owed = ""
--- What the model learns with the next words after a change of the model or the effort.
local turned = ""

--- Reports that the agent works, with the number of events that wait and the present step of its list.
local function busy()
  local says = if inbox:count() > 0 then tostring(inbox:count()) .. " waiting" else nil end
  local step_now: string? = nil
  local progress: integer? = nil
  if lists then
    step_now, progress = Todo.current(listed), Todo.percent(listed)
  end
  State.working(if says ~= nil and step_now ~= nil then says .. ", " .. step_now else says or step_now end, progress)
end

--- Returns words for the model if the person changed the list or removed it since the agent last saw it.
local function relisted(): string?
  if listed == "" then return nil end
  local now = Todo.last(assert(Link.read(own .. "/body")), list_name)
  if now == nil then
    listed, lists = "", false
    return "The person removed your todo list."
  end
  if now.text == listed then return nil end
  listed = now.text
  return "The person changed your todo list. It is now:\n\n" .. listed
end

--- Returns the number that is the name of a list, or 0.
local function number(name: string): integer return math.tointeger(tonumber(name)) or 0 end

--- Shows `block` as the list of this turn: in the place of the list, or as a new one at the end.
local function list(block: string)
  flush()
  local body = assert(Link.read(own .. "/body"))
  local change = if lists then Todo.change(body, block, list_name) else nil end
  if change ~= nil then
    assert(Link.write(own .. "/ctl", change))
  else
    local before = Todo.last(body, "%d+")
    list_name = tostring(math.max(number(list_name), if before ~= nil then number(before.name) else 0 end) + 1)
    waiting, last = waiting .. apart() .. "```todo " .. list_name .. "\n" .. block .. "\n```\n\n", "none"
    flush()
  end
  listed, lists = block, true
end

--- Sets the step in progress back to waiting, because the turn is over.
local function rest()
  local text = Todo.rested(listed)
  if text ~= listed then list(text) end
end

--- Remembers that the agent changed the text `name`, so that it hears of each undo there.
local function changes(name: string)
  if name ~= "" then touched[name:gsub("^%./", "")] = true end
end

--- Returns the arguments of `Agent` that start another agent of this kind: the company, the model, and the effort if the person chose one.
local function own_kind(): string
  return (company_of(model) or "any") .. " " .. model .. (if effort ~= "" then " " .. effort else "" end)
end

local function good(text: string): Tools.Result return { text = text, is_error = false } end
local function bad(why: Failure | string): Tools.Result
  return { text = tostring(why), is_error = true }
end

--- Returns the string `name` of a call, or "".
local function word(input: Tools.Object, name: string): string
  return Json.string_of(input[name]) or ""
end

--- Returns when a call by the program of `context` must end, or nil for no limit. This is a little before the time of the program ends, because that ends
--- the program without an output.
local function end_of(context: Tools.Context): integer?
  local ends = context.deadline_ns
  if ends == nil then return nil end
  return ends - math.min((ends - Clock.monotonic_ns()) // 10, Clock.seconds(2))
end

--- Returns whether the time `ends` of [`end_of`] is over.
local function late(ends?: integer): boolean return ends ~= nil and Clock.monotonic_ns() > ends end

--- The number of bytes of the output that `shell` returns of a longer one. cosmic.agent refuses a longer answer of a call.
local OUTPUT_MOST <const> = 500000

--- What the programs of the model call by lib/window.tl, because only this program can do it.
local CALLS <const>: {string: function(input: Tools.Object, context: Tools.Context): Tools.Result} = {
  step = function(input: Tools.Object, _: Tools.Context): Tools.Result
    step(word(input, "text"))
    changes(word(input, "changed"))
    return good("")
  end,
  ask = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local name, words, before, ends = word(input, "name"), word(input, "words"), given, end_of(context)
    step("asked [" .. name .. "](<" .. name .. ">): " .. words:gsub("\n", " "))
    local answer: string? = nil
    local failed, left, person = false, false, for_person
    Poll.spawn(function()
      local text, why = Link.ask(name, words)
      answer, failed = text or tostring(why), text == nil
      if left then
        put({ kind = "answer", name = name, text = answer or "", person = person }, "steer")
      end
    end)
    local count = 0
    while answer == nil do
      -- The program can end before the answer comes, and then this task is cancelled.
      if Clock.sleep(Clock.ms(50)) == nil or inbox:stopping() then
        left = true
        -- It can also have come during this sleep.
        if answer ~= nil then
          put({ kind = "answer", name = name, text = answer or "", person = person }, "steer")
        end
        return bad("stopped before the answer. You receive the answer automatically")
      end
      count = count + 1
      local needs: string? = nil
      if count % 20 == 0 then
        local its, _ = Link.state(name)
        if its ~= nil and its.state == "blocked" then
          needs = if its.msg ~= "" then its.msg else "waits for the person" end
        end
      end
      if answer == nil and (arrived ~= before or needs ~= nil or late(ends)) then
        left = true
        return good("No answer yet: " .. (if needs ~= nil then "the agent " .. needs .. ", and only the person can help, in its window" elseif arrived ~= before then "a message for you arrived first" else "the time of your program ends" end) .. ". You receive the answer automatically.")
      end
    end
    if failed then return bad(answer or "") end
    return good(answer or "")
  end,
  todo = function(input: Tools.Object, _: Tools.Context): Tools.Result
    local block = Todo.block(word(input, "steps"))
    if block == "" then
      return bad("the list is empty. Write one step on each line, such as [ ] Read the file")
    end
    local changed = relisted()
    if changed ~= nil then
      return bad(changed .. "\n\nCall `Window.todo` again if the task still needs a list, and keep their changes")
    end
    list(block)
    busy()
    return good("Done.")
  end,
  comments = function(input: Tools.Object, _: Tools.Context): Tools.Result
    local where = word(input, "where")
    local found, unread = Comments.find(where, cwd, own)
    if found == nil then return bad(unread) end
    local text = Comments.listed(found, unread, input["all"] == true)
    step("read the comments" .. (if where ~= "" then " in [" .. where .. "](<" .. where .. ">)" else "" end))
    return good(if text == "" then "There are none." else text end)
  end,
  answer = function(input: Tools.Object, _: Tools.Context): Tools.Result
    local id, words, closed = word(input, "id"), word(input, "words"), Json.boolean_of(input["closed"])
    if closed == nil and String.trim(words) == "" then
      return bad("the words are empty. Write an answer, or close the comment")
    end
    local ok, why = Comments.change(id, cwd, words, closed)
    if ok == nil then return bad(why) end
    local name = id:match("^(.*)#") or id
    step((if closed == true then "closed" elseif closed == false then "opened" else "answered" end) .. " the comment on [" .. name .. "](<" .. name .. ">)" .. (if words ~= "" then ": " .. words else "" end))
    return good("")
  end,
  comment = function(input: Tools.Object, _: Tools.Context): Tools.Result
    local name, words = word(input, "name"), word(input, "words")
    local ok, why = Comments.add(name, cwd, word(input, "on"), words)
    if ok == nil then return bad(why) end
    step("commented on [" .. name .. "](<" .. name .. ">): " .. words)
    return good("")
  end,
  shell = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local line, ends = word(input, "line"), end_of(context)
    step("ran `` " .. (String.split(line, "\n")[1] or "") .. " ``")
    -- `win state` in this line prints the report of the line, so that it does not replace the state of the agent.
    local script = "export REPORTS=print FROMID=$WINDOWID; " .. (Env.get("COMMANDS") or "") .. line
    local env = Env.all()
    env["AGENT"] = own_kind()
    local handle, why = Child.start({ assert(Proc.executable()), "sh", "-c", script }, { env = env, stdin = "null", stdout = "stream", stderr = "stdout", timeout_ns = if ends ~= nil then math.max(ends - Clock.monotonic_ns(), 1) else Child.FOREVER end })
    if handle == nil then return bad(why) end
    local pieces: mut {string} = {}
    local result: Child.Result? = nil
    local over = false
    Poll.spawn(function()
      local from = assert(handle.stdout_stream)
      while true do
        local data = from:read(65536)
        if data == nil or data == false then break end
        pieces[#pieces + 1] = data
      end
      result = handle:wait()
      over = true
    end)
    while not over do
      -- The program can end before its line, and then this task is cancelled.
      if Clock.sleep(Clock.ms(5)) == nil or inbox:stopping() or late(ends) then
        local _, _ = sys.kill(-handle.pid, sys.SIGINT)
        break
      end
    end
    local out = String.as_utf8(table.concat(pieces))
    if #out > OUTPUT_MOST then
      out = String.as_utf8(out:sub(1, OUTPUT_MOST // 2)) .. "\n… " .. tostring(#out - OUTPUT_MOST) .. " bytes cut …\n" .. String.as_utf8(out:sub(-(OUTPUT_MOST // 2)))
    end
    -- An error ends the program, so that it does nothing more after a stop.
    if inbox:stopping() then return bad(out .. "\nThe person stopped the line here.") end
    if not over or (ends ~= nil and late(ends)) then
      return good(out .. "\nThe line was stopped here, because the time of the program ends.")
    end
    local ended = result
    local status = if ended ~= nil then Child.shell_status(ended) else 1 end
    if status ~= 0 then out = out .. "\nexit " .. tostring(status) end
    return good(out)
  end,
}

--- The model has one tool, `run` of cosmic.agent.
local TOOLS <const> = Tools.all()
for name, run in pairs(CALLS) do
  TOOLS[#TOOLS + 1] = { name = name, snippet = "", guidelines = {}, description = "", schema = { type = "object" }, callers = "code", run = run }
end

--- The words that this program adds to its tag.
local WORDS <const>: {string} = String.split(Settings.now().agent!.tag!, " ")
--- The words that it added before.
local offered: mut {string: boolean} = {}

--- Whether the conversation can be stored. If not, the agent works without it.
local stores = true

--- Stores the state of this program for its next start.
local function keep()
  assert(Fs.write(KEPT, assert(Json.encode({ model = model, effort = effort, words = Json.array(WORDS), listed = listed, list_name = list_name, owed = owed, turned = turned }))))
end

--- Restores the stored state and returns true, or returns false if nothing is stored.
local function back(): boolean
  local text = Fs.read(KEPT)
  local kept = if text ~= nil then Json.decode_object(text) else nil end
  if kept == nil then return false end
  model, effort = word(kept, "model"), word(kept, "effort")
  listed, list_name, owed, turned = word(kept, "listed"), word(kept, "list_name"), word(kept, "owed"), word(kept, "turned")
  for _, one in ipairs(Json.array_of(kept["words"]) or {}) do
    offered[Json.string_of(one) or ""] = true
  end
  return true
end

--- Returns the current time. The page shows such a time as the time since then.
local function now_text(): string
  return Time.format_rfc3339((Clock.now_ns() // 1000000000) * 1000000000)
end

--- The time of the last timestamp in the transcript, or 0.
local timed = 0

--- Adds the person's words to the transcript as a quote. A timestamp comes first, unless the last one is less than a minute old.
local function quoted(text: string)
  local time = ""
  if timed == 0 or Clock.now_ns() - timed > Clock.seconds(60) then
    time, timed = now_text() .. "\n\n", Clock.now_ns()
  end
  waiting = waiting .. apart() .. time .. "> " .. String.trim(text):gsub("\n", "\n> ") .. "\n\n"
  last = "none"
  flush()
end

--- Returns the values of the forms of the transcript that a press sends with its words: a block `form` after them, a
--- line `name: value` for each, with `[x]` or `[ ]` for a checkbox. Returns "" for an event without values.
local function pressed_values(event: {string: Json.Value}): string
  local values = if event["kind"] == "press" then Json.object_of(event["values"]) else nil end
  if values == nil then return "" end
  local names: mut {string} = {}
  for name in pairs(values) do
    names[#names + 1] = name
  end
  if #names == 0 then return "" end
  table.sort(names)
  local lines: mut {string} = {}
  for i, name in ipairs(names) do
    local on = Json.boolean_of(values[name])
    local value = if on ~= nil then (if on then "[x]" else "[ ]" end) else (Json.string_of(values[name]) or "") end
    lines[i] = name .. ": " .. value:gsub("\n", " ")
  end
  return "\n\n```form\n" .. table.concat(lines, "\n") .. "\n```"
end

--- Returns the text that the model receives for an event, or "" if there is none. Also adds the event to the transcript.
local function heard(event: {string: Json.Value}): string
  flush()
  local words = word(event, "text")
  local from = word(event, "from")
  if event["kind"] == "answer" then
    local name = word(event, "name")
    quoted("[" .. name .. "](<" .. name .. ">) answers: " .. words)
    return name .. " answers your message:\n\n" .. words
  end
  local ask = word(event, "ask")
  if ask ~= "" then asks[#asks + 1] = ask end
  if from ~= "" then
    local name = word(event, "name")
    quoted("[" .. name .. "](<" .. name .. ">): " .. words)
    return "From the program or agent " .. from .. " in the window " .. name .. ", not from the person" .. (if ask ~= "" then ". It receives the last text of this turn automatically" else "" end) .. ":\n\n" .. words
  end
  local of = word(event, "of")
  if of ~= "" then
    quoted(words)
    return "The person sent you this from the window " .. of .. ":\n\n" .. words
  end
  -- `Comments` in the tag, with a folder or a text after it if the person typed one. A line that names none is a message.
  local where = words:match("^Comments%s+(%S+)$") or if words == "Comments" then "" else nil end
  local none: {string} = {}
  local found, unread: {Comments.Found}?, {string} = nil, none
  if where ~= nil then
    local all, wrong = Comments.find(where, cwd, own)
    if all ~= nil then found, unread = all, wrong end
  end
  if where ~= nil and found ~= nil then
    local open: mut {string} = {}
    for _, one in ipairs(found) do
      if one.item.closed then continue end
      local address = one.name .. ":" .. one.item.lines
      open[#open + 1] = "- [" .. address .. "](<" .. one.of.path .. ":" .. one.item.lines .. one.item.fragment .. ">) " .. one.item.says[#one.item.says]!.text:gsub("\n", " ")
    end
    local count = String.counted(#open, "open comment") .. (if where ~= "" then " in " .. where else " on the open windows" end)
    for _, one in ipairs(unread) do
      open[#open + 1] = "- cannot read " .. one
    end
    quoted(count .. (if #open > 0 then ":\n\n" .. table.concat(open, "\n") else "" end))
    if #open == 0 then return "" end
    return "The person asks you to work on these comments:\n\n" .. Comments.listed(found, unread)
  end
  words = words .. pressed_values(event)
  quoted(words)
  return words
end

--- Lists the open windows with their status.
local function windows(): string
  local out: mut {string} = {}
  for line in String.lines(assert(Link.read(""))) do
    local id, name, does = line:match("^(%S+) (%S+) ?(.*)$")
    if id ~= nil and id ~= own and name ~= nil then
      out[#out + 1] = id .. " " .. name .. (if (does or "") ~= "" then " (" .. (does or "") .. ")" else "" end)
    end
  end
  return table.concat(out, ", ")
end

--- Adds a message of this program, not of the model, to the transcript.
local function tell(text: string)
  waiting = waiting .. apart() .. text .. "\n\n"
  last = "none"
  flush()
end

--- Returns a button for each of the values `names` of the setting `what`.
local function buttons(names: {string}, what: string): string
  local out: mut {string} = {}
  for _, name in ipairs(names) do
    out[#out + 1] = "[" .. name .. "](<!" .. what .. " " .. name .. ">)"
  end
  return table.concat(out, " ")
end
local MENU <const>: {string: string} = {
  anthropic = "Claude, with a key of Anthropic: " .. buttons(Complete.MODELS["anthropic"]!, "model"),
  claude = "Claude Code of this computer: " .. buttons(Complete.MODELS["claude"]!, "model"),
  antigravity = "Antigravity of this computer: " .. buttons(Complete.MODELS["antigravity"]!, "model"),
  gemini = "Gemini: " .. buttons(Complete.MODELS["gemini"]!, "model"),
  openai = "GPT: " .. buttons(Complete.MODELS["openai"]!, "model"),
  openrouter = "OpenRouter: type the name of a model, such as `" .. Models.FIRST["openrouter"]! .. "`",
}

--- Returns the companies of the sockets /run/agent-NAME.sock, in order.
local function agents(): {string}
  local out: mut {string} = {}
  for name in pairs(Machine.sockets()) do
    local company = name:match("^agent%-(.+)$")
    if company ~= nil and remote(company) then out[#out + 1] = company end
  end
  table.sort(out)
  return out
end

--- Whether the agent has asked for a model, so that a typed name chooses one.
local choosing = false

local function menu()
  choosing = true
  local out: mut {string} = {}
  for _, company in ipairs({ "claude", "antigravity", "anthropic", "gemini", "openai", "openrouter" }) do
    -- `Agent` offers the programs only if it can reach the computer. A window of a program also offers the models that need only a key.
    if COMPANY == company or (COMPANY == "any" and (not outside(company) or reachable(company))) or (outside(COMPANY) and company == "anthropic") then
      out[#out + 1] = "- " .. (MENU[company] or "")
    end
  end
  for _, company in ipairs(agents()) do
    if COMPANY == company or COMPANY == "any" then
      -- What listens there lists its models; one that lists none has its default.
      local models, _ = Choice.models(company)
      local names = models or { company .. "/default" }
      out[#out + 1] = "- " .. company .. ", which runs its own tools: " .. buttons(names, "model")
    end
  end
  tell("**Which model?**\n\n" .. table.concat(out, "\n"))
end

--- Writes the setting `name` for the next `Agent`.
local function remember(name: string, value: string)
  if COMPANY ~= "any" then return end
  local ok, why = Settings.set("agent", name, value)
  if ok == nil then tell("The next agent does not start with it: " .. tostring(why)) end
end

--- Sets the model to `name`, or reports that it is unknown. The next `Agent` starts with the same model.
local function pick(name: string)
  if company_of(name) == nil then
    tell("There is no model " .. name .. ".")
    return
  end
  model, choosing = name, false
  remember("model", name)
end

--- Sets the effort to `name`, or reports that it is unknown.
local function think(name: string)
  for _, one in ipairs(EFFORTS) do
    if one == name then
      effort = name
      remember("effort", name)
      return
    end
  end
  tell("There is no effort " .. name .. ". Choose one: " .. buttons(EFFORTS, "effort"))
end

--- Returns the setting that an event changes, and its new value or "". Returns nil if the event is for the model.
local function setting(event: {string: Json.Value}): (string, string) | (nil)
  local text = String.trim(word(event, "text"))
  if event["kind"] == "press" then
    local what, value = text:match("^(%a+)%s*(%S*)$")
    what = (what or ""):lower()
    if what == "model" or what == "effort" or (what == "key" and value == "") then
      return what, value or ""
    end
  elseif event["kind"] == "line" and (choosing or model == "") and company_of(text) ~= nil and not text:find("%s") then
    return "model", text
  elseif event["kind"] == "line" then
    -- `Model NAME` and `Effort NAME` are commands if a company has such a model: OpenRouter has each name with a slash. Any other line is for the model.
    local what, value = text:match("^(%u%l+)%s+(%S+)$")
    if what == "Model" and value ~= nil and company_of(value) ~= nil then
      return "model", value
    end
    if what == "Effort" and value ~= nil then
      for _, one in ipairs(EFFORTS) do
        if one == value then return "effort", value end
      end
    end
  end
  return nil
end

--- Returns when an event goes to the model. A setting waits for the end of the turn.
local function kind_of(event: Event): Inbox.Kind
  if event["kind"] == "typed" or setting(event) ~= nil then return "setting" end
  return if event["now"] == true then "now" else "steer" end
end

--- Handles an event that changes a setting ([`setting`]) and returns true, or returns false for any other event. [`ready`] asks for a missing key.
local function settings(event: {string: Json.Value}): boolean
  local what, value = setting(event)
  if what == nil then return false end
  if what == "key" and (outside(company_of(model) or "") or remote(company_of(model) or "")) then
    tell(called(company_of(model) or "") .. " uses its own sign-in and no key. For an agent with a key, press `Model`.")
  elseif what == "key" then
    assert(Keys.keep(Own.KEYS, company_of(model) or ""))
  elseif what == "model" then
    if value == "" then menu() else pick(value) end
  elseif value == "" then
    tell("**Which effort?** " .. buttons(EFFORTS, "effort"))
  else
    think(value)
  end
  return true
end

--- Says why the program of `model` cannot start, and offers the models that need only a key.
local function unreached(why: Failure)
  choosing = true
  tell("**" .. model .. "** needs " .. called(company_of(model) or "") .. ". " .. tostring(why) .. " [Try again](<!model " .. model .. ">)\n\n" .. (MENU["anthropic"] or ""))
end

--- Asks for the model and its key until both are present, and returns the backend. Returns nil if the window closes.
local function ready(): Choice.Backend?
  --- The words that wait for the model.
  local held: mut {Event} = {}
  if model == "" then
    doing("blocked", "needs a model", "question")
    menu()
  end
  local asked = ""
  while true do
    local now, why, unsigned = backend()
    if model ~= "" and now ~= nil then
      if asked ~= "" then assert(Link.write(own .. "/ctl", "hidden")) end
      doing("idle")
      if #held > 0 then
        -- They go before what came after them.
        while inbox:count() > 0 do
          held[#held + 1] = inbox:next()!
        end
        for _, one in ipairs(held) do
          put(one, kind_of(one))
        end
      end
      return now
    end
    local company = if model == "" then "" else company_of(model) or "" end
    if company ~= asked and outside(company) then
      if asked ~= "" and not outside(asked) then assert(Link.write(own .. "/ctl", "hidden")) end
      asked = company
      doing("blocked", "needs " .. called(company), "question")
      unreached(why!)
    elseif company ~= asked and not (unsigned == true) then
      asked = company
      doing("blocked", "needs another model", "question")
      tell("**" .. model .. "** cannot answer: " .. tostring(why))
    elseif company ~= asked then
      asked = company
      doing("blocked", "needs a key", "auth")
      tell("**" .. model .. "** needs a key of " .. called(company) .. ". The key is stored outside of the machine and goes only to " .. (Own.HOSTS[company] or "") .. ". No program or agent can read it.")
      assert(Link.write(own .. "/ctl", "hidden " .. (Own.HOSTS[company] or "") .. " " .. (Own.BEGINS[company] or "") .. " Type a key of " .. called(company) .. " and press Enter"))
    end
    local event = take()
    if event == nil then return nil end
    if event["kind"] == "typed" then
      -- The event contains only the name of the key.
      local name = String.trim(word(event, "text"))
      if name == "key:" .. (Own.HOSTS[company] or "") then
        assert(Keys.keep(Own.KEYS, company, name))
      end
    elseif settings(event) then
      -- The person tries again: say again what is missing.
      if outside(company) then asked = "" end
    else
      held[#held + 1] = event
      if outside(company) then
        tell("*Your words wait for " .. called(company) .. ".*")
      end
    end
  end
end

--- Returns whether the failure `why` of a turn says that Claude Code has no valid sign-in.
local function signed_out(why: string): boolean
  local words = why:lower()
  return words:find("authenticat", 1, true) ~= nil or words:find("/login", 1, true) ~= nil or words:find("not logged in", 1, true) ~= nil
end

--- Adds the words of this program to the tag. It adds each word only once, because the person can remove it.
local function words_in_tag()
  local left, right = assert(Link.read(own .. "/tag")):match("^([^|]*)(.*)$")
  local out = String.trim(left or "")
  for _, one in ipairs(WORDS) do
    if offered[one] ~= true and (" " .. out .. " "):find(" " .. one .. " ", 1, true) == nil then
      out = out .. " " .. one
    end
  end
  if out ~= String.trim(left or "") then
    assert(Link.write(own .. "/tag", out .. " " .. (right or "")))
  end
end

--- Returns whether an event comes from the person. The answer of another agent belongs to the one who caused the question.
local function asked_by_person(event: {string: Json.Value}): boolean
  return if event["kind"] == "answer" then event["person"] == true else event["from"] == nil end
end

--- Runs the agent in this window.
local function serve()
  local events, all = assert(Link.follow(own)), assert(Link.follow("page"))
  bell = Channel.new({ capacity = 1, overflow = "drop_newest" })
  local held = back()
  owed = relisted() or owed
  -- If this program ended in the middle of a turn, the list of that turn is newer than the stored one.
  local left = Todo.last(assert(Link.read(own .. "/body")), "%d+")
  if left ~= nil and number(left.name) > number(list_name) then
    listed, list_name = left.text, left.name
  end
  if listed ~= "" then
    lists = true
    rest()
    lists = false
  end
  if not held or model == "" then
    local last_one = chosen()
    local named = arg[2] or ""
    if named ~= "" then
      -- `Claude opus` is short for `claude/opus`.
      pick(if (outside(COMPANY) or remote(COMPANY)) and named:find("/", 1, true) == nil then COMPANY .. "/" .. named else named end)
    elseif company_of(last_one) ~= nil and (COMPANY == "any" or company_of(last_one) == COMPANY) then
      model = last_one
    end
    if (arg[3] or "") ~= "" then
      think(arg[3] or "")
    elseif COMPANY == "any" then
      effort = Settings.now().agent!.effort!
    end
    if model == "" and COMPANY ~= "any" then
      model = Models.FIRST[COMPANY]!
    end
  end
  assert(Link.write(own .. "/ctl", "input\nstops\nview\nline"))
  words_in_tag()
  -- The program can have ended inside a `steps` block.
  local steps = if held then assert(Link.read(own .. "/body")):match(".*```steps\n(.*)$") else nil end
  if steps ~= nil and steps:find("```", 1, true) == nil then last = "step" end
  Poll.spawn(function()
    for event in events do
      if event["kind"] == "stop" then
        -- If the model is idle, `Stop` ends the program.
        if not works then Proc.exit(130) end
        inbox:stop()
      end
      if event["kind"] == "press" or event["kind"] == "line" or event["kind"] == "typed" then
        -- Clear the tag only for a line that the person typed there.
        if event["kind"] == "line" and event["from"] == nil and event["of"] == nil then
          assert(Link.write(own .. "/ctl", "line"))
        end
        -- `Say` is for the person and not for the model: it opens a window for a longer text to this agent.
        if event["kind"] ~= "typed" and event["from"] == nil and event["of"] == nil and String.trim(word(event, "text")) == "Say" then
          assert(Link.run("Say"))
          continue
        end
        local kind = kind_of(event)
        if kind ~= "setting" then
          arrived = arrived + 1
        elseif works and event["now"] == true then
          inbox:stop()
        end
        put(event, kind)
        if works then busy() end
      end
    end
    assert(bell):close()
  end)
  Poll.spawn(function()
    for event in all do
      local how, name = word(event, "how"), word(event, "name")
      if how ~= "" and touched[name] == true then
        local pressed = "The person pressed " .. (if how == "undo" then "Undo" else "Redo" end) .. " in " .. name .. ". This replaced `" .. word(event, "was"):sub(1, 300) .. "` with `" .. word(event, "now"):sub(1, 300) .. "`."
        news[#news + 1] = pressed
      end
    end
  end)
  local first = ready()
  if first == nil then return end
  local function level(name: string): string
    return if effort ~= "" then effort else Agent.effort(name) end
  end
  local function answers(name: string)
    local company = company_of(model) or ""
    if remote(company) then
      tell("*" .. name .. " answers here by the socket agent-" .. company .. ", with " .. level(name) .. " effort. Its tools run on its own server.*")
      return
    end
    tell("*" .. name .. " answers here by " .. (if outside(company) then "" else "the API of " end) .. called(company) .. ", with " .. level(name) .. " effort.*")
  end
  if not held then answers(first.model) end
  -- `where` stays the same for the whole session, also after a new start. Otherwise the cache of the model misses, and Claude refuses its earlier
  -- thinking. So it does not name the model or the effort: `Window.sh` gives them in the variable AGENT.
  local where = "Your id is " .. own .. ", which is also the id of your window and of your session. Your folder is " .. cwd .. ". A name without a / at the start is relative to it."
  --- Says that the conversation is not stored from now on.
  local function unstored(why: Failure)
    if stores then tell("*This conversation is not stored: " .. tostring(why) .. "*") end
    stores = false
  end
  --- Runs the programs of the model. They can load the modules of cosmic, and those that this program can load, such as lib.window.
  local worker = Worker.new()
  --- Returns an agent with the backend `on`, which continues `stored`.
  local function made(on: Choice.Backend, stored?: Sessions.Loaded): Agent.Session
    return Agent.new({ provider = on.provider, sign = on.sign, base_url = on.base_url, model = on.model, effort = level(on.model), cwd = cwd, tools = if remote(on.provider.name) then {} else TOOLS end,
      system = if remote(on.provider.name) then REMOTE else SYSTEM end, worker = worker, modules = { "cosmic", Own.base(Own.app("Agent")) },
      where = where, messages = if stored ~= nil then stored.messages else nil end, restarts = if stored ~= nil then stored.restarts else nil end,
      ended = if stored ~= nil then stored.ended else nil end })
  end
  local agent = made(first)
  --- Whether `agent` holds the conversation of the session.
  local joined = false
  --- Lets the agent go on without the database.
  local function alone(why: Failure)
    agent.db, agent.id = nil, nil
    unstored(why)
    -- A call without a result would make the model refuse each later turn. Without a database this changes only the memory.
    assert(agent:settle())
  end
  keep()
  local streamed = false
  local function comes(kind: string, text: string)
    if kind == "delta" then
      streamed = true
      speak(text)
    else
      said = text
      if not streamed then speak(text) end
      streamed = false
      flush()
    end
  end
  --- Shows what a program did without lib/window.tl, and why it failed.
  local function ran(result: Tools.Result)
    for _, one in ipairs(result.changes or {}) do
      if one.path ~= "" then
        step((if one.edits ~= nil then "changed" else "wrote" end) .. " [" .. one.path .. "](<" .. one.path .. ">)")
      end
    end
    if result.is_error and not inbox:stopping() then
      -- The last error is that of the program. Its output comes before.
      local why = ("\n" .. result.text):match(".*\nError: ([^\n]*)") or result.text:match("^[^\n]*") or ""
      step("failed: " .. why)
    end
  end
  local function hears(event: Agent.Event)
    if event.kind == "delta" or event.kind == "text" then
      comes(event.kind, event.text)
    elseif event.kind == "tool" and event.remote ~= nil then
      -- The server of the agent runs it, and gives its result.
      local title = word(event.input, "title")
      step(event.remote .. ": " .. event.name .. (if title ~= "" then " " .. title else "" end))
    elseif event.kind == "tool" then
      local title = word(event.input, "title")
      step("started " .. (if title ~= "" then title else "a program" end))
    elseif event.kind == "result" and event.remote ~= nil then
      if event.result.is_error then
        step(event.remote .. ": failed: " .. (event.result.text:match("^[^\n]*") or ""))
      end
    elseif event.kind == "result" then
      ran(event.result)
    end
  end
  local function stopping(): boolean return inbox:stopping() end
  local function steering(): {string}
    local out: mut {string} = {}
    given = arrived
    local steers = inbox:steering()
    if #steers > 0 then busy() end
    local changed = relisted()
    if changed ~= nil then
      out[#out + 1] = changed
      busy()
    end
    for _, event in ipairs(steers) do
      if asked_by_person(event) then for_person = true end
      local words = heard(event)
      if words ~= "" then out[#out + 1] = words end
    end
    return out
  end
  agent.on, agent.stopping, agent.steering = hears, stopping, steering
  --- Lets `agent` continue the session of this window.
  local function join(): (true) | (nil, Failure)
    local stored, unread = Session.load(own)
    if stored == nil then return nil, unread end
    local db, unopened = Session.db()
    if db == nil then return nil, unopened end
    local one = made({ provider = agent.provider, sign = agent.sign, base_url = agent.base_url or "", model = agent.model }, stored)
    one.on, one.stopping, one.steering, one.db, one.id = hears, stopping, steering, db, own
    -- The program can have ended while a tool ran.
    local settled, unsettled = one:settle()
    if settled == nil then return nil, unsettled end
    agent, joined = one, true
    return true
  end
  --- Lets the next turn go to the session of this window.
  local function record()
    if not stores then return end
    local entered, why = Session.enter(own, cwd, agent.model)
    if entered == nil then return alone(why) end
    if joined then return end
    local ok, unjoined = join()
    if ok == nil then alone(unjoined) end
  end
  --- Takes over the backend `now`. The next program or API gets what was said so far.
  local function moves(now: Choice.Backend)
    if now.model ~= agent.model or level(now.model) ~= agent.effort or now.provider.name ~= agent.provider.name or now.base_url ~= agent.base_url then
      agent:close()
      agent.provider, agent.base_url, agent.model, agent.effort = now.provider, now.base_url, now.model, level(now.model)
      -- An agent of a socket agent-NAME has no tools here, and its own system prompt.
      agent.tools, agent.system = if remote(now.provider.name) then {} else TOOLS end, if remote(now.provider.name) then REMOTE else SYSTEM end
    end
    agent.sign = now.sign
  end
  while true do
    local event = take()
    if event == nil then break end
    if settings(event) then
      local now = ready()
      if now == nil then break end
      if now.model ~= agent.model or level(now.model) ~= agent.effort or now.provider.name ~= agent.provider.name then
        answers(now.model)
        turned = "The person changed your model or effort. Your company, model and effort are now: " .. own_kind() .. ". "
      end
      moves(now)
      keep()
    elseif event["kind"] ~= "typed" then
      choosing = false
      local words = heard(event)
      if words ~= "" then
        if #news > 0 then words = table.concat(news, "\n") .. "\n\n" .. words end
        while #news > 0 do table.remove(news) end
        -- An agent in another window can have changed the key, and a socket can have come or gone.
        local now = backend()
        if now ~= nil then moves(now) end
        said = ""
        local result, says = "", ""
        for_person = asked_by_person(event)
        works, given = true, arrived
        inbox:begin()
        doing("working")
        local changed = relisted() or owed
        owed = ""
        if changed ~= "" then words = words .. "\n\n(" .. changed .. ")" end
        lists = false
        record()
        local whole = words .. "\n\n(" .. turned .. "The time: " .. now_text() .. ". The windows now: " .. windows() .. ")"
        local ok, why = agent:prompt(whole)
        local db, id = agent.db, agent.id
        if ok == nil and not inbox:stopping() and db ~= nil and id ~= nil then
          -- The database, and not the model, can be the cause. Then the next turn does without it.
          local marked, unmarked = Sessions.mark(db, id, 0, false)
          if marked == nil then alone(unmarked) end
        end
        if ok ~= nil then turned = "" end
        flush()
        if inbox:stopping() then
          said = "The person stopped the turn."
          result = "idle"
          speak((if last == "words" then "\n\n" else "" end) .. "*stopped*")
        elseif ok == nil then
          said = "The turn failed: " .. tostring(why)
          result, says = "error", String.split(said, "\n")[1] or ""
          local company = company_of(model) or ""
          local page = Env.get("COMPUTER")
          local help = if company == "claude" and signed_out(tostring(why)) then
            "Claude Code on your computer needs a new sign-in. Run `claude` in a terminal there, type `/login`, and then send your message again."
            elseif outside(company) and page ~= nil then
            "If `cosmic machine --page 8100` on your computer ended, start it again there, [sign in](" .. page .. "/sign-in), and then send your message again. To use another model, press `Model` in the tag."
            else
            "To use " .. (if outside(company) or remote(company) then "another model, press `Model`" else "another key or another model, press `Key` or `Model`" end) .. " in the tag."
            end
          speak((if last == "words" then "\n\n" else "" end) .. "**The turn failed:** " .. tostring(why) .. "\n\n" .. help)
        end
        waiting, last = waiting .. apart(), "none"
        flush()
        -- Nothing is in progress after the turn.
        if lists then
          owed = relisted() or ""
          if lists then rest() end
        end
        keep()
        for _, ask in ipairs(asks) do
          assert(Link.answer(ask, said))
        end
        asks, works = {}, false
        doing(if result ~= "" then result elseif for_person then "done" else "idle" end, says)
      end
    end
  end
end

Poll.run(serve)
