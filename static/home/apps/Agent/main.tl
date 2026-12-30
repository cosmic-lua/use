--- An agent in a window. The body of the window is the transcript. The agent reads, changes and opens windows and files as any other program does,
--- and it runs lines of the shell.
---
---     Agent [COMPANY] [MODEL] [EFFORT]
---
--- An agent works in one of two ways, and the name of its model says which:
---
--- - `opus`: cosmic's own agent (cosmic.agent) works in this program. It calls the API of the company with the person's key.
--- - `claude/opus` and `antigravity/helium`: a program on the person's computer, Claude Code or Antigravity, is the agent. It runs as a child of the
---   bridge (lib/bridge.tl) with the tools below, and uses its own sign-in.
---
--- COMPANY is `any`, `anthropic`, `gemini`, `openai` or `openrouter` for the first way, and `claude` or `antigravity` for the second. The apps Claude,
--- Antigravity, Gemini, GPT and OpenRouter pass theirs.
---
--- The agent asks for a model if none is chosen and the company does not imply one. It asks for a key if none is stored. `Model`, `Effort` and `Key`
--- in its tag ask again. `Say` opens a window for a longer text to this agent (apps/Say). `Comments` gives the open comments on the windows to the model, and `Comments practice/` those on all files of that folder.
--- Any other line that the person types goes to the model.

local Agent = require("cosmic.agent")
local Anthropic = require("cosmic.agent.anthropic")
local Channel = require("cosmic.channel")
local Child = require("cosmic.child")
local Comments = require("lib.comments")
local Choice = require("cosmic.agent.choice")
local Antigravity = require("lib.antigravity")
local Bridge = require("lib.bridge")
local ClaudeCode = require("lib.claude_code")
local Complete = require("lib.complete")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Inbox = require("cosmic.agent.inbox")
local Json = require("cosmic.json")
local Keys = require("cosmic.agent.keys")
local Link = require("lib.link")
local Models = require("cosmic.agent.models")
local Own = require("lib.own")
local Session = require("lib.session")
local Settings = require("lib.settings")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Sessions = require("cosmic.agent.sessions")
local State = require("lib.state")
local String = require("cosmic.string")
local Todo = require("lib.todo")
local Time = require("cosmic.time")
local Tools = require("cosmic.agent.tools")
local sys = require("cosmic.sys")

local own = Link.own
local cwd <const> = assert(sys.getcwd())
--- What a restarted agent needs to continue. The conversation itself is in the database of the sessions (lib/session.tl).
local KEPT <const> = (Env.get("HOME") or "/home") .. "/.agent-" .. own .. ".talk.json"
--- The maximum number of lines that one read returns, unless the call gives `last`.
local LINES_MOST <const> = 400

--- The system prompt: the person's agent.md.
local SYSTEM <const> = Own.text("agent.md")

--- The company of this agent, or "any".
local COMPANY <const> = arg[1] or "any"
local CALLED <const>: {string: string} = { anthropic = "Anthropic", antigravity = "Antigravity", claude = "Claude Code", gemini = "Google", openai = "OpenAI", openrouter = "OpenRouter" }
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
local function outside(company: string): boolean
  return company == ClaudeCode.COMPANY or company == Antigravity.COMPANY
end

--- Returns the company of the model `name`, or nil if no company has it.
local function company_of(name: string): string?
  if Antigravity.model(name) ~= nil then return Antigravity.COMPANY end
  if ClaudeCode.model(name) ~= nil then return ClaudeCode.COMPANY end
  -- OpenRouter has all other names with a slash.
  return if outside(name:match("^[^/]*") or "") then nil else Choice.provider(name) end
end

--- Returns the program on the person's computer that answers with `model` in place of an API (lib/bridge.tl), or "".
local function outsider(): string
  local company = company_of(model) or ""
  return if outside(company) then CALLED[company]! else "" end
end

--- Returns the backend for `model`, or nil if no key of its company is stored, or if this machine cannot reach its program.
local function backend(): Choice.Backend?
  local company = company_of(model) or ""
  if outside(company) then
    local there = Bridge.programs()
    if there == nil or there[company] ~= true then return nil end
    return { provider = Anthropic.provider, sign = function(): {string: string} return {} end, base_url = "", model = model }
  end
  -- The file contains only names, so it is not secret, but [`Keys.read`] requires this mode.
  if Fs.stat(Own.KEYS) ~= nil then assert(Fs.chmod(Own.KEYS, 0x180)) end
  local keys = assert(Keys.read(Own.KEYS))
  if keys[company] == nil then return nil end
  local function env(name: string): string?
    return if name == Keys.VARIABLES[company] then keys[company] else Env.get(name) end
  end
  return assert(Choice.backend(env, { provider = company, model = model }))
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

--- Returns the text of `name`, and whether it comes from a window. A window has priority over a file. If `opens` is true, a file is first opened in a
--- window.
local function text_of(name: string, opens?: boolean): (string, boolean) | (nil, Failure)
  -- A change in a window can be undone there.
  if opens == true and Link.read(name .. "/ctl") == nil and Fs.read(name) ~= nil then
    local ok, why = Link.write(own .. "/ctl", "open " .. name)
    if ok == nil then return nil, why end
  end
  local body, _ = Link.read(name .. "/body")
  if body ~= nil then return body, true end
  local data, why = Fs.read(name)
  if data == nil then return nil, why end
  return data, false
end

--- Writes `text` to the window `name` and saves it, unless the window has unsaved changes of the person. If no window shows `name`, writes the file.
local function set_text(name: string, text: string, shown: boolean): (true) | (nil, Failure)
  if not shown then
    local made, why = Fs.mkdirs(Fs.dirname(name))
    if made == nil then return nil, why end
    return Fs.write(name, text)
  end
  local state, unread = Link.read(name .. "/ctl")
  if state == nil then return nil, unread end
  local ok, why = Link.write(name .. "/body", text)
  if ok == nil then return nil, why end
  if assert(Json.decode_object(state))["changed"] == true or Fs.basename(name):sub(1, 1) == "+" then
    return true
  end
  local stored, unstored = Link.write(name .. "/ctl", "put")
  if stored == nil then return nil, unstored end
  return true
end

--- Returns the line numbers of the bytes `from` to `to` of `text`, in the form of an address.
local function lines_at(text: string, from: integer, to: integer): string
  local _, before = text:sub(1, from - 1):gsub("\n", "")
  local _, inside = String.trim(text:sub(from, to)):gsub("\n", "")
  return tostring(before + 1) .. (if inside > 0 then "," .. tostring(before + 1 + inside) else "" end)
end

--- Replaces the only occurrence of `from` in the text `name` with `to`. Returns the line numbers of the new text.
local function replace(name: string, from: string, to: string): (string) | (nil, Failure)
  local text, shown = text_of(name, true)
  if text == nil then return nil, shown end
  local at, last_byte = text:find(from, 1, true)
  if from == "" or at == nil or last_byte == nil then
    return nil, Failure.new("`old` is not in " .. name .. ". Read the text again")
  end
  if text:find(from, at + 1, true) ~= nil then
    return nil, Failure.new("`old` is in " .. name .. " more than once. Include more of the text around it")
  end
  local now = text:sub(1, at - 1) .. to .. text:sub(last_byte + 1)
  local ok, why = set_text(name, now, shown)
  if ok == nil then return nil, why end
  return lines_at(now, at, at + #to - 1)
end

--- Shows an address in the window that has it, or in a new window beside this one.
local function show(address: string): (true) | (nil, Failure)
  local ok, why = Link.write(own .. "/ctl", "open " .. address)
  if ok == nil then return nil, why end
  return true
end

--- Returns the arguments of `Agent` that start another agent of this kind: the company, the model, and the effort if the person chose one.
local function own_kind(): string
  return (company_of(model) or "any") .. " " .. model .. (if effort ~= "" then " " .. effort else "" end)
end

local function good(text: string): Tools.Result return { text = text, is_error = false } end
local function bad(why: Failure | string): Tools.Result
  local text = tostring(why)
  step("failed: " .. (String.split(text, "\n")[1] or ""))
  return { text = text, is_error = true }
end

--- Returns the string `name` of a call, or "".
local function word(input: Tools.Object, name: string): string
  return Json.string_of(input[name]) or ""
end

--- Builds a tool for the model. Each field is its type (`string`, `integer` or `boolean`), a colon and its meaning. A field is not required if its
--- meaning starts with `optional`.
local function tool(name: string, description: string, fields: {string: string}, run: function(input: Tools.Object): Tools.Result): Tools.Tool
  local properties: mut {string: Json.Value} = {}
  local required: mut {string} = {}
  for field, says in pairs(fields) do
    local kind, meaning = says:match("^(%a+): (.*)$")
    properties[field] = { type = kind or "string", description = meaning or says }
    if meaning ~= nil and not String.starts_with(meaning, "optional") then
      required[#required + 1] = field
    end
  end
  -- `pairs` gives another order in each process. The cache of the model needs the same text in each request.
  table.sort(required)
  return { name = name, snippet = description, guidelines = {}, description = description,
    schema = { type = "object", properties = properties, required = Json.array(required) },
    run = function(input: Tools.Object, _: Tools.Context): Tools.Result return run(input) end }
end

local TOOLS <const>: {Tools.Tool} = {
  tool("read", "Reads a window or a file. If a window has unsaved changes, returns the changed text. Each line starts with its number and a tab.", {
    name = "string: the name of the window or file, such as plan.md, sub/a.tl, /use/home.md or +ls",
    first = "integer: optional: the first line, or -40 for the last 40 lines",
    last = "integer: optional: the last line",
  }, function(input: Tools.Object): Tools.Result
    local name = word(input, "name")
    local whole, why = text_of(name)
    if whole == nil then return bad(why) end
    local lines = String.split(whole, "\n")
    local count = if lines[#lines] == "" then #lines - 1 else #lines end
    local wanted = Json.integer_of(input["first"]) or 1
    local first = math.max(if wanted < 0 then count + 1 + wanted else wanted end, 1)
    local final = math.min(Json.integer_of(input["last"]) or (first + LINES_MOST - 1), count)
    local out: mut {string} = {}
    for n = first, final do
      out[#out + 1] = tostring(n) .. "\t" .. (lines[n] or "")
    end
    step("read " .. (if count == 0 or first > final then "[" .. name .. "](<" .. name .. ">)" else name .. ":" .. tostring(first) .. "," .. tostring(final) end))
    if #out == 0 then
      return good("There are no such lines. The text has " .. tostring(count) .. ".")
    end
    return good(table.concat(out, "\n") .. (if final < count then "\n(" .. tostring(count) .. " lines in total)" else "" end))
  end),
  tool("comments", "Lists the open comments on the texts, the newest first, each with its id, its address, the words that it is on, and what was said.", {
    where = "string: optional: a folder, for all files below it, or one text. Without it, these are the comments on the open windows",
    all = "boolean: optional: true lists the closed ones too",
  }, function(input: Tools.Object): Tools.Result
    local where = word(input, "where")
    local found, unread = Comments.find(where, cwd, own)
    if found == nil then return bad(unread) end
    local text = Comments.listed(found, unread, input["all"] == true)
    step("read the comments" .. (if where ~= "" then " in [" .. where .. "](<" .. where .. ">)" else "" end))
    return good(if text == "" then "There are none." else text end)
  end),
  tool("comment", "Answers a comment, closes it, or makes a new one. Your name and the time go with it.", {
    id = "string: the id of the comment, such as plan.md#c3. For a new comment, the name of the text",
    words = "string: optional: what you say. To close a comment without an answer, leave it out",
    on = "string: optional: for a new comment, the exact words of the text that it is on",
    closed = "boolean: optional: true closes the comment, and false opens it again",
  }, function(input: Tools.Object): Tools.Result
    local id, words, on = word(input, "id"), word(input, "words"), word(input, "on")
    if on ~= "" then
      local ok, why = Comments.add(id, cwd, on, words)
      if ok == nil then return bad(why) end
      step("commented on [" .. id .. "](<" .. id .. ">): " .. words:gsub("\n", " "))
      return good("Done.")
    end
    local closed = if input["closed"] == nil then nil else input["closed"] == true end
    if closed == nil and String.trim(words) == "" then
      return bad("`words` is empty. Write an answer, or close the comment")
    end
    local ok, why = Comments.change(id, cwd, words, closed)
    if ok == nil then return bad(why) end
    local name = id:match("^(.*)#") or id
    step((if closed == true then "closed" elseif closed == false then "opened" else "answered" end) .. " the comment on [" .. name .. "](<" .. name .. ">)" .. (if words ~= "" then ": " .. words:gsub("\n", " ") else "" end))
    return good("Done.")
  end),
  tool("change", "Replaces one text in a window or a file, and shows the new text to the person. Saves the file, unless the window contains unsaved changes of the person.", {
    name = "string: the name of the window or the file",
    old = "string: the exact current text, without line numbers. It must occur only once",
    new = "string: the text that replaces it",
  }, function(input: Tools.Object): Tools.Result
    local name, was, now = word(input, "name"), word(input, "old"), word(input, "new")
    local lines, why = replace(name, was, now)
    if lines == nil then return bad(why) end
    touched[name:gsub("^%./", "")] = true
    step("changed " .. name .. ":" .. lines)
    return good("Done. The new text is at " .. name .. ":" .. lines .. ".")
  end),
  tool("write", "Replaces the whole text of a file or a window, and shows it. For a small change, use `change`.", {
    name = "string: the name of the file",
    text = "string: the whole text",
  }, function(input: Tools.Object): Tools.Result
    local name, text = word(input, "name"), word(input, "text")
    if name == "" then return bad("`name` is empty. Give the name of the file") end
    local was, shown = text_of(name, true)
    local ok, why = set_text(name, text, was ~= nil and shown == true)
    if ok == nil then return bad(why) end
    if was == nil then
      local opened, unopened = show(name)
      if opened == nil then return bad(unopened) end
    end
    touched[name:gsub("^%./", "")] = true
    step("wrote [" .. name .. "](<" .. name .. ">), " .. String.counted(#String.split(String.trim(text), "\n"), "line"))
    return good("Done.")
  end),
  tool("show", "Shows an address to the person. Opens a window for it if there is none.", {
    address = "string: the address, such as plan.md, plan.md:5 or plan.md:5,7",
  }, function(input: Tools.Object): Tools.Result
    local address = word(input, "address")
    local ok, why = show(address)
    if ok == nil then return bad(why) end
    step("showed " .. (if address:match(":%d+[%d,]*$") ~= nil then address else "[" .. address .. "](<" .. address .. ">)" end))
    return good("Done.")
  end),
  tool("ask", "Sends a message to another agent, or to any program that takes lines, and waits for its answer, which is the last text of its turn. If a message for you arrives first, you receive that message, and the answer follows later automatically.", {
    name = "string: the name or the id of its window, such as +Claude or k3f9a",
    words = "string: the message. The other agent cannot see your conversation with the person, so include everything that it needs",
  }, function(input: Tools.Object): Tools.Result
    local name, words, before = word(input, "name"), word(input, "words"), given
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
      assert(Clock.sleep(Clock.ms(50)))
      count = count + 1
      local needs: string? = nil
      if count % 20 == 0 then
        local its, _ = Link.state(name)
        if its ~= nil and its.state == "blocked" then
          needs = if its.msg ~= "" then its.msg else "waits for the person" end
        end
      end
      if answer == nil and (arrived ~= before or inbox:stopping() or needs ~= nil) then
        left = true
        return good("No answer yet: " .. (if needs ~= nil then "the agent " .. needs .. ", and only the person can help, in its window" else "a message for you arrived first" end) .. ". You receive the answer automatically.")
      end
    end
    if failed then return bad(answer or "") end
    return good(answer or "")
  end),
  tool("say", "Sends a message to another agent, or to any program that takes lines, and does not wait. You do not receive an answer, unless the other agent sends you a message.", {
    name = "string: the name or the id of its window",
    words = "string: the message",
  }, function(input: Tools.Object): Tools.Result
    local name, words = word(input, "name"), word(input, "words")
    local ok, why = Link.say(name, words)
    if ok == nil then return bad(why) end
    step("said to [" .. name .. "](<" .. name .. ">): " .. words:gsub("\n", " "))
    return good("Done.")
  end),
  tool("todo", "Shows the person the steps of your task as a list in your transcript, with the state of each. Give the whole list each time: it replaces the one before. Use it for a task of three or more steps. Call it at the start, and again as soon as the state of a step changes.", {
    steps = "string: one step on each line, after its mark: `[ ]` waits, `[~]` is in progress, `[x]` is done, `[!]` needs the person",
  }, function(input: Tools.Object): Tools.Result
    local block = Todo.block(word(input, "steps"))
    if block == "" then
      return bad("`steps` is empty. Write one step on each line, such as [ ] Read the file")
    end
    local changed = relisted()
    if changed ~= nil then
      return bad(changed .. "\n\nCall `todo` again if the task still needs a list, and keep their changes")
    end
    list(block)
    busy()
    return good("Done.")
  end),
  tool("run", "Runs a line of the shell in your folder and returns its output. The line is stopped after 120 seconds.", {
    line = "string: the line",
  }, function(input: Tools.Object): Tools.Result
    local line = word(input, "line")
    step("ran `` " .. (String.split(line, "\n")[1] or "") .. " ``")
    -- `win state` in this line prints the report of the line, so that it does not replace the state of the agent.
    local script = "unset FROM; export REPORTS=print FROMID=$WINDOWID; " .. (Env.get("COMMANDS") or "") .. line
    local env = Env.all()
    env["AGENT"] = own_kind()
    local handle, why = Child.start({ assert(Proc.executable()), "sh", "-c", script }, { env = env, stdin = "null", stdout = "stream", stderr = "stdout", timeout_ns = Clock.seconds(120) })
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
      assert(Clock.sleep(Clock.ms(5)))
      if inbox:stopping() then
        local _, _ = sys.kill(-handle.pid, sys.SIGINT)
        break
      end
    end
    local out = String.as_utf8(table.concat(pieces))
    if not over then return good(out .. "\nThe person stopped the line here.") end
    local ended = result
    local status = if ended ~= nil then Child.shell_status(ended) else 1 end
    if #out > 32000 then
      out = String.as_utf8(out:sub(1, 16000)) .. "\n… cut …\n" .. String.as_utf8(out:sub(-16000))
    end
    if status ~= 0 then out = out .. "\nexit " .. tostring(status) end
    return good(if String.trim(out) == "" then "The line printed nothing." else out end)
  end),
}

--- The words that this program adds to its tag.
local WORDS <const>: {string} = String.split(Settings.now().agent!.tag!, " ")
--- The words that it added before.
local offered: mut {string: boolean} = {}

--- The id of the conversation in Claude Code or Antigravity, or "", and which of them has it.
local session, session_by = "", ""
--- Who had the last turn of the session of this window: "" for the API, or Claude Code or Antigravity. It is nil before the first turn.
local wrote: string? = nil
--- Whether the conversation can be stored. If not, the agent works without it.
local stores = true

--- Stores the state of this program for its next start.
local function keep()
  assert(Fs.write(KEPT, assert(Json.encode({ model = model, effort = effort, session = session, session_by = session_by, wrote = wrote or false, words = Json.array(WORDS), listed = listed, list_name = list_name, owed = owed, turned = turned }))))
end

--- Restores the stored state and returns true, or returns false if nothing is stored.
local function back(): boolean
  local text = Fs.read(KEPT)
  local kept = if text ~= nil then Json.decode_object(text) else nil end
  if kept == nil then return false end
  model, effort, session, session_by = word(kept, "model"), word(kept, "effort"), word(kept, "session"), word(kept, "session_by")
  wrote = Json.string_of(kept["wrote"])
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
  antigravity = "Antigravity of this computer: " .. buttons(Antigravity.CHOICES, "model"),
  gemini = "Gemini: " .. buttons(Complete.MODELS["gemini"]!, "model"),
  openai = "GPT: " .. buttons(Complete.MODELS["openai"]!, "model"),
  openrouter = "OpenRouter: type the name of a model, such as `" .. Models.FIRST["openrouter"]! .. "`",
}

--- Whether the agent has asked for a model, so that a typed name chooses one.
local choosing = false

local function menu()
  choosing = true
  local out: mut {string} = {}
  local there: {string: boolean}? = if COMPANY == "any" then Bridge.programs() else nil end
  for _, company in ipairs({ ClaudeCode.COMPANY, Antigravity.COMPANY, "anthropic", "gemini", "openai", "openrouter" }) do
    -- `Agent` offers only the programs that are there. A window of a program also offers the models that need only a key.
    if COMPANY == company or (COMPANY == "any" and (not outside(company) or (there ~= nil and there[company] == true))) or (outside(COMPANY) and company == "anthropic") then
      out[#out + 1] = "- " .. (MENU[company] or "")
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
  if what == "key" and outside(company_of(model) or "") then
    tell(CALLED[company_of(model)!]! .. " uses its own sign-in and no key. For an agent with a key, press `Model`.")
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

--- Says that this machine cannot start the program of `model`, and offers the models that need only a key.
local function unreached(company: string)
  local name, program = CALLED[company]!, if company == Antigravity.COMPANY then "agy" else "claude" end
  choosing = true
  tell("**" .. model .. "** needs " .. name .. ". " .. Bridge.missing(company, program) .. " [Try again](<!model " .. model .. ">)\n\n" .. (MENU["anthropic"] or ""))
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
    local now = backend()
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
      doing("blocked", "needs " .. CALLED[company]!, "question")
      unreached(company)
    elseif company ~= asked then
      asked = company
      doing("blocked", "needs a key", "auth")
      tell("**" .. model .. "** needs a key of " .. (CALLED[company] or company) .. ". The key is stored outside of the machine and goes only to " .. (Own.HOSTS[company] or "") .. ". No program or agent can read it.")
      assert(Link.write(own .. "/ctl", "hidden " .. (Own.HOSTS[company] or "") .. " " .. (Own.BEGINS[company] or "") .. " Type a key of " .. (CALLED[company] or company) .. " and press Enter"))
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
        tell("*Your words wait for " .. CALLED[company]! .. ".*")
      end
    end
  end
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
      pick(if outside(COMPANY) and named:find("/", 1, true) == nil then COMPANY .. "/" .. named else named end)
    elseif company_of(last_one) ~= nil and (COMPANY == "any" or company_of(last_one) == COMPANY) then
      model = last_one
    end
    if (arg[3] or "") ~= "" then
      think(arg[3] or "")
    elseif COMPANY == "any" then
      effort = Settings.now().agent!.effort!
    end
    if model == "" and COMPANY ~= "any" then
      model = Models.FIRST[COMPANY] or if COMPANY == ClaudeCode.COMPANY then "claude/opus" else "antigravity/helium" end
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
  local by = outsider()
  local function answers(name: string)
    tell("*" .. name .. " answers here by " .. (if by ~= "" then by else "the API of " .. CALLED[company_of(model) or ""]! end) .. ", with " .. level(name) .. " effort.*")
  end
  if not held then answers(first.model) end
  -- `where` stays the same for the whole session, also after a new start. Otherwise the cache of the model misses, and Claude refuses its earlier
  -- thinking. So it does not name the model or the effort: `run` gives them in the variable AGENT.
  local where = "Your id is " .. own .. ", which is also the id of your window and of your session. Your folder is " .. cwd .. ". A name without a / at the start is relative to it."
  --- Says that the conversation is not stored from now on.
  local function unstored(why: Failure)
    if stores then tell("*This conversation is not stored: " .. tostring(why) .. "*") end
    stores = false
  end
  --- Returns an agent with the backend `on`, which continues `stored`.
  local function made(on: Choice.Backend, stored?: Sessions.Loaded): Agent.Session
    return Agent.new({ provider = on.provider, sign = on.sign, base_url = on.base_url, model = on.model, effort = level(on.model), cwd = cwd, tools = TOOLS, system = SYSTEM,
      where = where, messages = if stored ~= nil then stored.messages else nil end, restarts = if stored ~= nil then stored.restarts else nil end,
      ended = if stored ~= nil then stored.ended else nil end })
  end
  local agent = made(first)
  --- Whether `agent` holds the conversation of the session. Claude Code and Antigravity add to the session without it.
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
  local function hears(event: Agent.Event)
    if event.kind == "delta" or event.kind == "text" then comes(event.kind, event.text) end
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
  local talk: Bridge.Talk = { session = session, model = "", effort = "", system = SYSTEM .. "\n\n" .. where, tools = TOOLS, together = { ask = true, read = true }, cwd = cwd, on = comes,
    steering = steering, stopping = stopping, begun = function(id: string)
      session = id
      keep()
    end, said = function(_: string, _: Json.Value, _?: string) end, turned = function(_: Json.Value, _?: number, _?: string)
    end }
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
    if wrote ~= nil and wrote ~= "" then
      -- The calls of Claude Code and Antigravity are not in the form that each API takes.
      local cleared, uncleared = one:clear()
      if cleared == nil then return nil, uncleared end
    end
    agent, joined = one, true
    return true
  end
  --- Lets the next turn go to the session of this window, whoever has the turn. Returns what the model learns if another program had the last turn.
  local function record(): string
    if stores then
      local entered, why = Session.enter(own, cwd, agent.model)
      if entered == nil then
        alone(why)
      elseif by == "" and not joined then
        local ok, unjoined = join()
        if ok == nil then alone(unjoined) end
      end
    end
    if by ~= "" then joined = false end
    local learns = ""
    -- Without the database `wrote` stays, because the session does not have this turn.
    if stores then
      if wrote ~= nil and wrote ~= by then
        learns = "Another program had the last turn in this window. `cosmic agent show --session " .. own .. " --full` prints what was said. "
      end
      if by == "" then wrote = by end
    end
    keep()
    -- A late result can come after a change of the model.
    local its, began = by, Clock.now_ns()
    talk.said = function(role: string, content: Json.Value, name?: string)
      -- A call of Antigravity can end after the turn. In the conversation of an API its result would have no call.
      if not stores or joined then return end
      -- A program that did not start has no turn.
      if wrote ~= its then
        wrote = its
        keep()
      end
      local ok, why = Session.add(own, role, content, agent.model, name)
      if ok == nil then unstored(why) end
    end
    talk.turned = function(line: Json.Value, cost?: number, failed?: string)
      if not stores then return end
      local ok, why = Session.turn(own, { model = agent.model, effort = agent.effort, system = talk.system, began = began, line = line, cost = cost, error = failed })
      if ok == nil then unstored(why) end
      began = Clock.now_ns()
    end
    return learns
  end
  while true do
    local event = take()
    if event == nil then break end
    if settings(event) then
      local now = ready()
      if now == nil then break end
      local its = outsider()
      local other = its ~= by
      if now.model ~= agent.model or level(now.model) ~= agent.effort or other then
        agent.model, agent.effort, by = now.model, level(now.model), its
        answers(now.model)
        turned = "The person changed your model or effort. Your company, model and effort are now: " .. own_kind() .. ". "
        if if stores then its ~= (wrote or its) else other end then
          tell("*" .. (if its == "" then "This model does not know what was said here before." else its .. " does not know what the last model said." end) ..
              (if stores then " It can read it in the session of this window." else "" end) .. "*")
        end
      end
      agent.provider, agent.sign, agent.base_url = now.provider, now.sign, now.base_url
      keep()
    elseif event["kind"] ~= "typed" then
      choosing = false
      local words = heard(event)
      if words ~= "" then
        if #news > 0 then words = table.concat(news, "\n") .. "\n\n" .. words end
        while #news > 0 do table.remove(news) end
        -- An agent in another window can have changed the key.
        local now = backend()
        if now ~= nil then agent.sign = now.sign end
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
        -- The two do not know the conversations of each other.
        if by ~= "" and by ~= session_by then
          session, talk.session, session_by = "", "", by
        end
        local learns = record()
        local whole = words .. "\n\n(" .. turned .. learns .. "The time: " .. now_text() .. ". The windows now: " .. windows() .. ")"
        local ok: true? = nil
        local why: Failure? = nil
        if by ~= "" then
          talk.model, talk.effort = agent.model, agent.effort
          if by == "Antigravity" then
            ok, why = Antigravity.prompt(talk, whole)
          else
            ok, why = ClaudeCode.prompt(talk, whole)
          end
        else
          ok, why = agent:prompt(whole)
          local db, id = agent.db, agent.id
          if ok == nil and not inbox:stopping() and db ~= nil and id ~= nil then
            -- The database, and not the model, can be the cause. Then the next turn does without it.
            local marked, unmarked = Sessions.mark(db, id, 0, false)
            if marked == nil then alone(unmarked) end
          end
        end
        if ok ~= nil or wrote == by then turned = "" end
        flush()
        if inbox:stopping() then
          said = "The person stopped the turn."
          result = "idle"
          speak((if last == "words" then "\n\n" else "" end) .. "*stopped*")
        elseif ok == nil then
          said = "The turn failed: " .. tostring(why)
          result, says = "error", String.split(said, "\n")[1] or ""
          local help = if by == "Claude Code" and ClaudeCode.signed_out(tostring(why)) then
            "Claude Code on your computer needs a new sign-in. Run `claude` in a terminal there, type `/login`, and then send your message again."
            else
            "To use " .. (if by ~= "" then "another model, press `Model`" else "another key or another model, press `Key` or `Model`" end) .. " in the tag."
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
