--- An agent in a window. The body of the window is the transcript. It has the windows and the files that every program has: it reads, changes and opens them,
--- and runs lines of the shell.
---
---     Agent [COMPANY] [MODEL] [EFFORT]    `any`, `anthropic`, `gemini`, `openai` or `openrouter`: the apps Claude, Gemini, GPT and OpenRouter say the company
---
--- It asks for the model where none was chosen and the company does not say it, and for a key where none is kept. `Model`, `Effort` and `Key` in its tag ask again. `Take` gives the model the notes in +Notes and empties that window, and `Read` leaves them there. `Read NAME` is for another
--- window or file. A line that is typed is for the model.

local Agent = require("cosmic.agent")
local Anthropic = require("cosmic.agent.anthropic")
local Auth = require("cosmic.agent.auth")
local Channel = require("cosmic.channel")
local Child = require("cosmic.child")
local Choice = require("cosmic.agent.choice")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Gemini = require("cosmic.agent.gemini")
local Json = require("cosmic.json")
local Keys = require("cosmic.agent.keys")
local Link = require("lib.link")
local OpenAI = require("cosmic.agent.openai")
local OpenRouter = require("cosmic.agent.openrouter")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local type Provider = require("cosmic.agent.provider")
local String = require("cosmic.string")
local Time = require("cosmic.time")
local Tools = require("cosmic.agent.tools")
local sys = require("cosmic.sys")

local own = Link.own
--- The conversation as the model has it. It outlives this program, as the transcript does.
local KEPT <const> = (Env.get("HOME") or "/home") .. "/.agent-" .. own .. ".talk.json"
--- The most lines that one read gives, unless it asks for others.
local LINES_MOST <const> = 400

--- What the model is told first: the person's agent.md.
local SYSTEM <const> = Own.text("agent.md")

--- What answers: a company, its key and its model.
local record Backend
  provider: Provider
  sign: Auth.Sign
  base: string
  model: string
end

--- The company that this agent is of, or "any".
local COMPANY <const> = arg[1] or "any"
local CALLED <const>: {string: string} = { anthropic = "Anthropic", gemini = "Google", openai = "OpenAI", openrouter = "OpenRouter" }
--- The model that a company answers with where none is named.
local FIRST <const>: {string: string} = { anthropic = Agent.MODEL, gemini = Gemini.MODEL, openai = "sol", openrouter = OpenRouter.MODEL }
--- The model of this window, by its short name, or "" where it is still to be chosen.
local model = ""
--- How hard the model thinks, or "" for what suits the model.
local effort = ""
local EFFORTS <const>: {string} = { "low", "medium", "high", "xhigh", "max" }

--- The model that was chosen last, in any window: "" where there is none.
local function chosen(): string
  return Own.setting("agent", "model")
end

--- The model `model` with the key of its company, or nil where that is not kept.
local function backend(): Backend?
  local company = Choice.provider(model) or ""
  -- It holds names alone, so it does not matter who can read it, but Keys asks for that.
  if Fs.stat(Own.KEYS) ~= nil then assert(Fs.chmod(Own.KEYS, 0x180)) end
  local keys = assert(Keys.read(Own.KEYS))
  if keys[company] == nil then return nil end
  local function env(name: string): string?
    return if name == Keys.VARIABLES[company] then keys[company] else Env.get(name) end
  end
  if company == "gemini" then
    return { provider = Gemini.provider, sign = assert(Gemini.sign(env)), base = Gemini.base_url(env), model = Gemini.MODELS[model] or model }
  elseif company == "openai" then
    return { provider = OpenAI.provider, sign = assert(OpenAI.sign(env)), base = OpenAI.base_url(env), model = OpenAI.MODELS[model] or model }
  elseif company == "openrouter" then
    return { provider = OpenRouter.provider, sign = assert(OpenRouter.sign(env)), base = OpenRouter.base_url(env), model = model }
  end
  local whole = if model == "opus" then Agent.MODELS.opus elseif model == "sonnet" then Agent.MODELS.sonnet elseif model == "haiku" then Agent.MODELS.haiku else model end
  return { provider = Anthropic.provider, sign = assert(Auth.from(env, Anthropic.provider.base_url)), base = Anthropic.provider.base_url, model = whole }
end

--- What was said last, so that what comes next stands apart from it.
local last: "words" | "step" | "none" = "none"
local waiting = ""
local flushed = 0

--- Puts what waits into the transcript.
local function flush()
  if waiting ~= "" then assert(Link.write(own .. "/add", waiting)) end
  waiting, flushed = "", Clock.monotonic_ns()
end

--- What ends the thing that was said last, before another one.
local function apart(): string
  return if last == "step" then "```\n\n" elseif last == "words" then "\n\n" else "" end
end

--- Says words of the model, as they come.
local function speak(text: string)
  if last == "step" then waiting = waiting .. apart() end
  last, waiting = "words", waiting .. text
  if Clock.monotonic_ns() - flushed > Clock.ms(60) then flush() end
end

--- Says what the agent did, a line each, in a block that views/steps.tl draws. The block stays open for the next one.
local function step(text: string)
  if last ~= "step" then waiting = waiting .. apart() .. "```steps\n" end
  last, waiting = "step", waiting .. text:gsub("\n", " ") .. "\n"
  flush()
end

--- The texts that the model changed, and what the person took back in them that it has not heard of yet.
local touched: mut {string: boolean} = {}
local news: mut {string} = {}
--- The asks of other programs that this turn answers, and what the model said last.
local asks: mut {string} = {}
local said = ""
--- What came for this agent and waits. `fresh` is whether something came since the model last heard of that.
local inbox: Channel.Queue<{string: Json.Value}>? = nil
local fresh = false
--- Whether the model works, and how much came meanwhile that it has not heard of.
local works, waits = false, 0
--- Whether the model is to stop where it is.
local halted = false

--- Says at the right of the tag what the agent does, for the person and for other agents.
local function doing(text: string) assert(Link.write(own .. "/status", text)) end

--- The windows whose notes come here by themselves.
local watched: mut {string: boolean} = {}
--- The text called `name`: that of the window that shows it, or else that of the file. The second says whether it is a window's. With `opens` a file gets a window first.
local function text_of(name: string, opens?: boolean): (string, boolean) | (nil, Failure)
  -- What changes in a window can be taken back there.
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

--- Puts `text` in the window that shows `name`, and in the file, unless the person has changes there that they did not save.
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
  return Link.write(name .. "/ctl", "put")
end

--- Which lines of `text` the bytes `from` to `to` are on, as an address has them.
local function lines_at(text: string, from: integer, to: integer): string
  local _, before = text:sub(1, from - 1):gsub("\n", "")
  local _, inside = String.trim(text:sub(from, to)):gsub("\n", "")
  return tostring(before + 1) .. (if inside > 0 then "," .. tostring(before + 1 + inside) else "" end)
end

--- Puts the one `from` in the text `name` as `to`: the lines where that is now.
local function replace(name: string, from: string, to: string): (string) | (nil, Failure)
  local text, shown = text_of(name, true)
  if text == nil then return nil, shown end
  local at, last_byte = text:find(from, 1, true)
  if from == "" or at == nil or last_byte == nil then
    return nil, Failure.new("`old` is not in " .. name .. ": read it again")
  end
  if text:find(from, at + 1, true) ~= nil then
    return nil, Failure.new("`old` is in " .. name .. " more than once: give more of the text around it")
  end
  local now = text:sub(1, at - 1) .. to .. text:sub(last_byte + 1)
  local ok, why = set_text(name, now, shown)
  if ok == nil then return nil, why end
  return lines_at(now, at, at + #to - 1)
end

--- Has the page show an address beside this window, or in the window that has it.
local function show(address: string): (true) | (nil, Failure)
  return Link.write(own .. "/ctl", "open " .. address)
end

local function good(text: string): Tools.Result return { text = text, is_error = false } end
local function bad(why: Failure | string): Tools.Result
  local text = tostring(why)
  step("it did not work: " .. (String.split(text, "\n")[1] or ""))
  return { text = text, is_error = true }
end

--- The words `name` of a call, or "".
local function word(input: Tools.Object, name: string): string
  return Json.string_of(input[name]) or ""
end

--- A tool of the model. Each field is `string`, `integer` or `boolean`, and its meaning after a colon. Those whose meaning begins with `optional` may be left out.
local function tool(name: string, description: string, fields: {string: string}, run: function(input: Tools.Object): Tools.Result): Tools.Tool
  local properties: mut {string: Json.Value} = {}
  local required: mut {Json.Value} = {}
  for field, says in pairs(fields) do
    local kind, meaning = says:match("^(%a+): (.*)$")
    properties[field] = { type = kind or "string", description = meaning or says }
    if meaning ~= nil and not String.starts_with(meaning, "optional") then
      required[#required + 1] = field
    end
  end
  return { name = name, snippet = description, guidelines = {}, description = description,
    schema = { type = "object", properties = properties, required = Json.array(required) },
    run = function(input: Tools.Object, _: Tools.Context): Tools.Result return run(input) end }
end

--- How many notes `text` has, in words, or else how many lines.
local function counted(text: string): string
  local count = 0
  for line in String.lines(text) do
    if line:match("^%[[^%]]+%]%(<") ~= nil then count = count + 1 end
  end
  return if count > 0 then String.counted(count, "note") else String.counted(#String.split(String.trim(text), "\n"), "line") end
end

local TOOLS <const>: {Tools.Tool} = {
  tool("read", "Reads a window or a file, by its name. A window may hold changes that its file does not have yet, and you get those. Each line comes with its number and a tab. A read of +Notes leaves the notes there: `take` them if you are to work through them.", {
    name = "string: such as plan.md, sub/a.tl, /use/home.md, +ls or +Notes",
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
    if #out == 0 then return good("No lines there: it has " .. tostring(count) .. ".") end
    return good(table.concat(out, "\n") .. (if final < count then "\n(" .. tostring(count) .. " lines in all)" else "" end))
  end),
  tool("take", "Reads a window and empties it in the same step, so that no note is lost. For +Notes, once you are to work through the notes there.", {
    name = "string: such as +Notes or sub/+Notes",
  }, function(input: Tools.Object): Tools.Result
    local name = word(input, "name")
    local whole, why = Link.take(name .. "/body")
    if whole == nil then return bad(why) end
    step("took [" .. name .. "](<" .. name .. ">), " .. counted(whole))
    return good(if String.trim(whole) == "" then "It is empty." else whole end)
  end),
  tool("change", "Changes one place in a window or a file, and shows the person where. It is saved, unless the window had changes that the person did not save.", {
    name = "string: the name of the window or the file",
    old = "string: the text there now, exactly and without line numbers, long enough to be there only once",
    new = "string: what takes its place",
  }, function(input: Tools.Object): Tools.Result
    local name, was, now = word(input, "name"), word(input, "old"), word(input, "new")
    local lines, why = replace(name, was, now)
    if lines == nil then return bad(why) end
    touched[name:gsub("^%./", "")] = true
    step("changed " .. name .. ":" .. lines)
    return good("Done. The new text is at " .. name .. ":" .. lines .. ".")
  end),
  tool("write", "Writes a whole new text to a file or a window, and shows it. For a small change of a text use `change`.", {
    name = "string: the name of the file",
    text = "string: all of its text",
  }, function(input: Tools.Object): Tools.Result
    local name, text = word(input, "name"), word(input, "text")
    if name == "" then return bad("it needs a name") end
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
  tool("show", "Has the page show an address to the person, in a window: opens it where none has it yet.", {
    address = "string: such as plan.md, plan.md:5 or plan.md:5,7",
  }, function(input: Tools.Object): Tools.Result
    local address = word(input, "address")
    local ok, why = show(address)
    if ok == nil then return bad(why) end
    step("showed " .. (if address:match(":%d+[%d,]*$") ~= nil then address else "[" .. address .. "](<" .. address .. ">)" end))
    return good("Done.")
  end),
  tool("watch", "Has each new note in a window come to you by itself, a few seconds after it is made, also when there is no such window yet. Those there now come at once.", {
    name = "string: the window, such as +Notes or sub/+Notes",
    off = "boolean: optional: true ends it",
  }, function(input: Tools.Object): Tools.Result
    local name = word(input, "name")
    if input["off"] == true then watched[name:lower()] = nil else watched[name:lower()] = true end
    step(if input["off"] == true then "watches " .. name .. " no more" else "watches " .. name end)
    return good("Done.")
  end),
  tool("ask", "Says something to another agent, or to any program that takes lines, and waits for its answer: what it says at the end of its turn. If something comes for you meanwhile, you get that first, and the answer comes to you later by itself.", {
    name = "string: its window, by the name or the id, such as +Claude or k3f9a",
    words = "string: what you say. It sees nothing of your talk with the person, so say all that it needs",
  }, function(input: Tools.Object): Tools.Result
    local name, words = word(input, "name"), word(input, "words")
    step("asked [" .. name .. "](<" .. name .. ">): " .. words:gsub("\n", " "))
    local answer: string? = nil
    local failed, left = false, false
    Poll.spawn(function()
      local text, why = Link.ask(name, words)
      answer, failed = text or tostring(why), text == nil
      if left then
        local _, _ = assert(inbox):try_send({ kind = "answer", name = name, text = answer or "" })
      end
    end)
    local count = 0
    while answer == nil do
      assert(Clock.sleep(Clock.ms(50)))
      count = count + 1
      local needs: string? = nil
      if count % 20 == 0 then
        local its, _ = Link.read(name .. "/status")
        needs = (its or ""):match("^needs .*")
      end
      if answer == nil and (fresh or halted or needs ~= nil) then
        left = true
        return good("No answer yet: " .. (if needs ~= nil then "it " .. needs .. ", which the person has to give it in its window" else "something came for you first" end) .. ". The answer comes to you by itself.")
      end
    end
    if failed then return bad(answer or "") end
    return good(answer or "")
  end),
  tool("say", "Says something to another agent, or to any program that takes lines, and does not wait. What it answers does not come to you, unless it writes to you.", {
    name = "string: its window, by the name or the id",
    words = "string: what you say",
  }, function(input: Tools.Object): Tools.Result
    local name, words = word(input, "name"), word(input, "words")
    local ok, why = Link.say(name, words)
    if ok == nil then return bad(why) end
    step("said to [" .. name .. "](<" .. name .. ">): " .. words:gsub("\n", " "))
    return good("Done.")
  end),
  tool("run", "Runs a line of the shell in your folder, and gives what it prints. It ends after 120 seconds.", {
    line = "string: the line",
  }, function(input: Tools.Object): Tools.Result
    local line = word(input, "line")
    step("ran `` " .. (String.split(line, "\n")[1] or "") .. " ``")
    local script = (Env.get("COMMANDS") or "") .. line
    local handle, why = Child.start({ assert(Proc.executable()), "sh", "-c", script }, { stdin = "null", stdout = "stream", stderr = "stdout", timeout_ns = Clock.seconds(120) })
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
      if halted then
        local _, _ = sys.kill(-handle.pid, sys.SIGINT)
        break
      end
    end
    local out = String.as_utf8(table.concat(pieces))
    if not over then return good(out .. "\nThe person stopped it here.") end
    local ended = result
    local status = if ended ~= nil then Child.shell_status(ended) else 1 end
    if #out > 32000 then
      out = String.as_utf8(out:sub(1, 16000)) .. "\n… cut …\n" .. String.as_utf8(out:sub(-16000))
    end
    if status ~= 0 then out = out .. "\nexit " .. tostring(status) end
    return good(if String.trim(out) == "" then "It printed nothing." else out end)
  end),
}

-- A choice of a model writes `settings`, so a new version does not replace that file. The words that came before `+Notes` was one are not the person's choice.
if Own.setting("agent", "tag") == "Read Take Model Effort Key" then
  assert(Own.set("agent", "tag", "+Notes Read Take Model Effort Key"))
end
--- What the person can press in the tag of this window.
local WORDS <const>: {string} = String.split(Own.setting("agent", "tag"), " ")
--- Those that were put there before.
local offered: mut {string: boolean} = {}

--- Keeps the conversation `messages`, and what is watched, for this program when it runs again.
local function keep(messages: {Json.Value})
  local names: mut {Json.Value} = {}
  for name in pairs(watched) do
    names[#names + 1] = name
  end
  assert(Fs.write(KEPT, assert(Json.encode({ model = model, effort = effort, messages = Json.array(messages), words = Json.array(WORDS), watched = Json.array(names) }))))
end

--- Takes that back, and gives the conversation: nil where there was none.
local function back(): ({Json.Value})?
  local text = Fs.read(KEPT)
  local kept = if text ~= nil then Json.decode_object(text) else nil end
  if kept == nil then return nil end
  model, effort = word(kept, "model"), word(kept, "effort")
  for _, one in ipairs(Json.array_of(kept["words"]) or {}) do
    offered[Json.string_of(one) or ""] = true
  end
  for _, name in ipairs(Json.array_of(kept["watched"]) or {}) do
    watched[Json.string_of(name) or ""] = true
  end
  return Json.array_of(kept["messages"]) or {}
end

--- The time now. The page shows such a time as how long ago it is.
local function now_text(): string
  return Time.format_rfc3339((Clock.now_ns() // 1000000000) * 1000000000)
end

--- When a time was written into the transcript last.
local timed = 0

--- What the person says or gives, as a quotation. The time comes before it, unless there is one from the same minute.
local function quoted(text: string)
  local time = ""
  if timed == 0 or Clock.now_ns() - timed > Clock.seconds(60) then
    time, timed = now_text() .. "\n\n", Clock.now_ns()
  end
  assert(Link.write(own .. "/add", apart() .. time .. "> " .. String.trim(text):gsub("\n", "\n> ") .. "\n\n"))
  last = "none"
end

--- What the model is told of what the person typed, or of the notes in a window that is watched, or "". It goes into the transcript as well.
local function heard(event: {string: Json.Value}): string
  flush()
  if event["kind"] == "body" then
    local name = word(event, "name")
    local notes, _ = Link.take(name .. "/body")
    if notes == nil or String.trim(notes) == "" then return "" end
    quoted(notes)
    return "New notes from " .. name .. ", which is empty now:\n\n" .. notes
  end
  local words = word(event, "text")
  local from = word(event, "from")
  if event["kind"] == "answer" then
    local name = word(event, "name")
    quoted("[" .. name .. "](<" .. name .. ">) answers: " .. words)
    return name .. " answers what you asked it:\n\n" .. words
  end
  local ask = word(event, "ask")
  if ask ~= "" then asks[#asks + 1] = ask end
  if from ~= "" then
    quoted("[" .. from .. "](<" .. from .. ">): " .. words)
    return "From the program or agent in the window " .. from .. ", not from the person" .. (if ask ~= "" then ". What you say at the end of this turn goes back to it by itself" else "" end) .. ":\n\n" .. words
  end
  local of = word(event, "of")
  if of ~= "" then
    quoted(words)
    return "The person sent you this from the window " .. of .. ":\n\n" .. words
  end
  local how, named = words:match("^(%a+)%s*(%S*)$")
  if event["kind"] == "press" and (how == "Read" or how == "Take") then
    local name = if named == nil or named == "" then "+Notes" else named end
    local text: string? = nil
    if how == "Take" then text = Link.take(name .. "/body") else text = text_of(name) end
    local empty = text == nil or String.trim(text) == ""
    quoted(how .. " [" .. name .. "](<" .. name .. ">)" .. (if empty then ", which has nothing" else ":\n\n" .. (text or "") end))
    if empty then return "" end
    return "The person gives you the text of " .. name .. (if how == "Take" then ", which is empty now" else ", which stays there" end) .. ". Do what it asks, or say what you make of it:\n\n" .. (text or "")
  end
  quoted(words)
  return words
end

--- The windows there are, with how many notes wait in those that have some.
local function windows(): string
  local out: mut {string} = {}
  for line in String.lines(assert(Link.read(""))) do
    local id, name, does = line:match("^(%S+) (%S+) ?(.*)$")
    if id ~= nil and id ~= own and name ~= nil then
      if Fs.basename(name):lower() == "+notes" then
        local text, _ = Link.read(id .. "/body")
        local _, count = (text or ""):gsub("%]%(<%./", "")
        name = name .. " with " .. String.counted(count, "note")
      end
      out[#out + 1] = name .. (if (does or "") ~= "" then " (" .. (does or "") .. ")" else "" end)
    end
  end
  return table.concat(out, ", ")
end

--- What the person does here, one event after another.
local type Events = Channel.Queue<{string: Json.Value}>
--- What waits until the model has done what it does, or until there is one.
local later: mut {{string: Json.Value}} = {}

--- Says something of this program, and not of the model.
local function tell(text: string)
  flush()
  assert(Link.write(own .. "/add", apart() .. text .. "\n\n"))
  last = "none"
end

--- Buttons for the values `names` of the setting `what`.
local function buttons(names: {string}, what: string): string
  local out: mut {string} = {}
  for _, name in ipairs(names) do
    out[#out + 1] = "[" .. name .. "](<!" .. what .. " " .. name .. ">)"
  end
  return table.concat(out, " ")
end
local MENU <const>: {string: string} = {
  anthropic = "Claude: " .. buttons({ "opus", "sonnet", "haiku" }, "model"),
  gemini = "Gemini: " .. buttons({ "helium", "neon", "carbon", "lite" }, "model"),
  openai = "GPT: " .. buttons({ "sol", "astra", "terra", "luna" }, "model"),
  openrouter = "OpenRouter: type a name, such as `" .. OpenRouter.MODEL .. "`",
}

--- Whether it asked for a model, whose name can then be typed.
local choosing = false

local function menu()
  choosing = true
  local out: mut {string} = {}
  for _, company in ipairs({ "anthropic", "gemini", "openai", "openrouter" }) do
    if COMPANY == "any" or COMPANY == company then out[#out + 1] = "- " .. (MENU[company] or "") end
  end
  tell("**Which model?**\n\n" .. table.concat(out, "\n"))
end

--- Takes `name` as the model, or says that it is none. What is picked here is what the next `Agent` begins with.
local function pick(name: string)
  if Choice.provider(name) == nil then
    tell("I know no model " .. name .. ".")
    return
  end
  model, choosing = name, false
  if COMPANY == "any" then assert(Own.set("agent", "model", name)) end
end

--- Takes `name` as the effort, or says that it is none.
local function think(name: string)
  for _, one in ipairs(EFFORTS) do
    if one == name then
      effort = name
      if COMPANY == "any" then assert(Own.set("agent", "effort", name)) end
      return
    end
  end
  tell("I know no effort " .. name .. ". " .. buttons(EFFORTS, "effort"))
end

--- The setting that an event is for, and what it is to be, if it says that. Nil for what is for the model.
local function setting(event: {string: Json.Value}): (string, string) | (nil)
  local text = String.trim(word(event, "text"))
  if event["kind"] == "press" then
    local what, value = text:match("^(%a+)%s*(%S*)$")
    what = (what or ""):lower()
    if what == "model" or what == "effort" or (what == "key" and value == "") then
      return what, value or ""
    end
  elseif event["kind"] == "line" and (choosing or model == "") and Choice.provider(text) ~= nil and not text:find("%s") then
    return "model", text
  end
  return nil
end

--- Takes an event that is for this program ([`setting`]): whether it was one. The key is asked for by `ready`.
local function settings(event: {string: Json.Value}): boolean
  local what, value = setting(event)
  if what == nil then return false end
  if what == "key" then
    assert(Keys.keep(Own.KEYS, Choice.provider(model) or ""))
  elseif what == "model" then
    if value == "" then menu() else pick(value) end
  elseif value == "" then
    tell("**How hard is it to think?** " .. buttons(EFFORTS, "effort"))
  else
    think(value)
  end
  return true
end

--- The model and its key, which it asks for until both are there: nil where this window goes.
local function ready(events: Events): Backend?
  if model == "" then
    menu()
    doing("needs a model")
  end
  local asked = ""
  while true do
    local now = backend()
    if model ~= "" and now ~= nil then
      if asked ~= "" then assert(Link.write(own .. "/ctl", "hidden")) end
      doing("idle")
      return now
    end
    local company = if model == "" then "" else Choice.provider(model) or "" end
    if company ~= asked then
      asked = company
      doing("needs a key")
      tell("**" .. model .. "** needs a key of " .. (CALLED[company] or company) .. ". The browser keeps it and sends it to " .. (Own.HOSTS[company] or "") .. " alone. No program or agent can read it.")
      assert(Link.write(own .. "/ctl", "hidden " .. (Own.HOSTS[company] or "") .. " " .. (Own.BEGINS[company] or "") .. " A key of " .. (CALLED[company] or company) .. ", then Enter"))
    end
    local event = events:receive()
    if event == nil or event == false then return nil end
    if event["kind"] == "typed" then
      -- This is only the name of the key.
      local name = String.trim(word(event, "text"))
      if name == "key:" .. (Own.HOSTS[company] or "") then
        assert(Keys.keep(Own.KEYS, company, name))
      end
    elseif not settings(event) then
      later[#later + 1] = event
    end
  end
end

--- Puts the words of this program in the tag, each one time only: a person may take one out.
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

--- Answers in this window.
local function serve()
  local events, all = assert(Link.follow(own)), assert(Link.follow("page"))
  local queue: Events = Channel.new({ capacity = 256, overflow = "close" })
  inbox = queue
  local held = back()
  if held == nil or model == "" then
    local last_one = chosen()
    local named = arg[2] or ""
    if named ~= "" then
      pick(named)
    elseif COMPANY == "any" or Choice.provider(last_one) == COMPANY then
      model = last_one
    end
    if (arg[3] or "") ~= "" then
      think(arg[3] or "")
    elseif COMPANY == "any" then
      effort = Own.setting("agent", "effort")
    end
    if model == "" and COMPANY ~= "any" then model = FIRST[COMPANY] or "" end
  end
  assert(Link.write(own .. "/ctl", "input\nstops\nview\nline"))
  words_in_tag()
  local messages = held or {}
  -- This program may have ended in the middle of its steps.
  local steps = if held ~= nil then assert(Link.read(own .. "/body")):match(".*```steps\n(.*)$") else nil end
  if steps ~= nil and steps:find("```", 1, true) == nil then last = "step" end
  Poll.spawn(function()
    for event in events do
      if event["kind"] == "stop" then
        -- Where the model does nothing, the program is what there is to stop.
        if not works then Proc.exit(130) end
        halted = true
      end
      if event["kind"] == "press" or event["kind"] == "line" or event["kind"] == "typed" then
        -- Only what the person typed is in the tag.
        if event["kind"] == "line" and event["from"] == nil and event["of"] == nil then
          assert(Link.write(own .. "/ctl", "line"))
        end
        fresh = true
        if works and event["now"] == true then halted = true end
        if works then
          waits = waits + 1
          doing("working, " .. tostring(waits) .. " waiting")
        end
        local _, _ = queue:try_send(event)
      end
    end
    queue:close()
  end)
  Poll.spawn(function()
    for event in all do
      if event["kind"] == "body" and event["typed"] ~= true and watched[word(event, "name"):lower()] == true then
        local _, _ = queue:try_send(event)
      end
      local how, name = word(event, "how"), word(event, "name")
      if how ~= "" and touched[name] == true then
        local pressed = "The person pressed " .. (if how == "undo" then "Undo" else "Redo" end) .. " in " .. name .. ". It put `" .. word(event, "now"):sub(1, 300) .. "` where `" .. word(event, "was"):sub(1, 300) .. "` was."
        news[#news + 1] = pressed
      end
    end
  end)
  for name in pairs(watched) do
    later[#later + 1] = { kind = "body", name = name }
  end
  local first = ready(queue)
  if first == nil then return end
  local function level(name: string): string
    return if effort ~= "" then effort else Agent.effort(name) end
  end
  local function answers(name: string)
    tell("*" .. name .. " answers here, with " .. level(name) .. " effort.*")
  end
  if held == nil then answers(first.model) end
  local cwd = assert(sys.getcwd())
  local agent = Agent.new({ provider = first.provider, sign = first.sign, base_url = first.base, model = first.model, effort = level(first.model), cwd = cwd, tools = TOOLS, system = SYSTEM,
    where = "Your window is " .. own .. ". You work in the folder " .. cwd .. ", where names begin that have no / in front.", messages = messages })
  messages = agent.messages
  keep(messages)
  local streamed = false
  agent.on = function(event: Agent.Event)
    if event.kind == "delta" then
      streamed = true
      speak(event.text)
    elseif event.kind == "text" then
      said = event.text
      if not streamed then speak(event.text) end
      streamed = false
      flush()
    elseif event.kind == "message" then
      keep(messages)
    end
  end
  --- What the person types while the model works goes to it at once. Notes and settings wait for the end of its turn.
  agent.stopping = function(): boolean return halted end
  agent.steering = function(): {string}
    local out: mut {string} = {}
    fresh = false
    if waits > 0 then
      waits = 0
      doing("working")
    end
    while true do
      local event = queue:receive(0)
      if event == nil or event == false then break end
      if event["kind"] == "body" or event["kind"] == "typed" or setting(event) ~= nil then
        later[#later + 1] = event
      else
        -- What was to stop the model reaches it here.
        if event["now"] == true then halted = false end
        local words = heard(event)
        if words ~= "" then out[#out + 1] = words end
      end
    end
    return out
  end
  while true do
    local event: ({string: Json.Value} | false)? = if #later > 0 then table.remove(later, 1) else queue:receive() end
    if event == nil or event == false then break end
    if settings(event) then
      local now = ready(queue)
      if now == nil then break end
      if now.model ~= agent.model or level(now.model) ~= agent.effort then
        agent.model, agent.effort = now.model, level(now.model)
        answers(now.model)
      end
      agent.provider, agent.sign, agent.base_url = now.provider, now.sign, now.base
      keep(messages)
    elseif event["kind"] ~= "typed" then
      choosing = false
      -- A person often makes several notes, one after another.
      if event["kind"] == "body" then assert(Clock.sleep(Clock.seconds(2))) end
      local words = heard(event)
      if words ~= "" then
        if #news > 0 then words = table.concat(news, "\n") .. "\n\n" .. words end
        while #news > 0 do table.remove(news) end
        local before: mut {string: boolean} = {}
        for name in pairs(watched) do
          before[name] = true
        end
        -- The key may be another one since, by an agent in another window.
        local now = backend()
        if now ~= nil then agent.sign = now.sign end
        said = ""
        works, waits, halted = true, 0, false
        doing("working")
        local ok, why = agent:prompt(words .. "\n\n(The time: " .. now_text() .. ". The windows now: " .. windows() .. ")")
        flush()
        if halted then
          said = "The person stopped it."
          speak((if last == "words" then "\n\n" else "" end) .. "*stopped*")
        elseif ok == nil then
          said = "It stopped: " .. tostring(why)
          speak("**It stopped:** " .. tostring(why) .. "\n\n`Key` in the tag takes another key, and `Model` another model.")
        end
        waiting, last = waiting .. apart(), "none"
        flush()
        keep(messages)
        for _, ask in ipairs(asks) do
          assert(Link.answer(ask, said))
        end
        asks, works = {}, false
        doing("idle")
        for name in pairs(watched) do
          if before[name] == nil then later[#later + 1] = { kind = "body", name = name } end
        end
      end
    end
  end
end

Poll.run(serve)
