--- An agent in a window. The body of the window is the transcript. It has the windows and the files that every program has: it reads, changes and opens them,
--- and runs lines of the shell.
---
---     agent.tl COMPANY [MODEL] [EFFORT]    `any`, `anthropic`, `gemini`, `openai` or `openrouter`: windows.tl has a short name for each, such as Claude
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
local Link = require("link")
local OpenAI = require("cosmic.agent.openai")
local OpenRouter = require("cosmic.agent.openrouter")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local type Provider = require("cosmic.agent.provider")
local String = require("cosmic.string")
local Time = require("cosmic.time")
local Tools = require("cosmic.agent.tools")

local own = Link.own
local HERE <const> = Fs.dirname(arg[0] or "/use/agent.tl")
--- The conversation as the model has it. It outlives this program, as the transcript does.
local KEPT <const> = (Env.get("HOME") or "/home") .. "/.agent-" .. own .. ".talk.json"
--- The most lines that one read gives, unless it asks for others.
local LINES_MOST <const> = 400

local SYSTEM <const> = [[
You work with a person in a page of text windows, in the manner of the editor Acme. A window has a tag, the line at its top, and a body, which is text. The tag begins with the name of the file that the window shows. A window whose name begins with + shows what a program printed: +ls, +Errors, +Notes.

Your own window is the transcript. What you say goes there as Markdown, and the person reads it beside the other windows. Be brief: a few sentences, unless they ask for more. Use no headings. Do not repeat what they can see.

An address is a name and its lines: plan.md:5 or plan.md:5,7. Write addresses like that, bare, whenever you speak of a place: each becomes a link that jumps there.

The person writes about a text by notes. They select words in any window and type, and the note goes to the window +Notes of the folder of that text: about a/plan.md it goes to a/+Notes. A note is an address, a quotation of what they selected, and their words. When they ask you to work through the notes, `take` the window, which reads and empties it, and then do what each note asks. `read` leaves the notes there. `watch` has each new note come to you by itself. The list of windows that comes with each message says where notes wait.

The address of a note ends in #:~:text=, the text fragment of a browser: before-,first words,last words,-after. It finds the words when lines have moved. You need not write one: the name and the lines are enough.

Change text by `change` or `write`, so that the person sees it in a window, where `Undo` in the tag takes it back. When a change of yours is not there any more, they took it back: leave it so. Do what they ask without asking them first. If they only ask a question, answer it and change nothing.

A link of the form [Words](<!what you will be told>) is a button in your transcript: a press sends you those words. Offer one where the person has a choice to make.

`run` runs a line of a POSIX shell in a machine inside the page. It has the usual small tools, `cosmic` (Teal, a typed Lua: `cosmic FILE.tl` runs a program, `cosmic check` checks, `cosmic docs` explains) and no others: no Python, no Node, no package manager. `win` reads and changes the windows, as home.md in the folder of the home says: `win ls`, `win write NAME/tag WORDS`, `win write NAME/ctl del`. What `run` begins ends with it, so start a program that goes on by `win run LINE`: it gets a window of its own, where `Stop` ends it. A program that draws its own window writes to `win write body` and hears presses by `win follow`; /use/counter.tl is one.
]]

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
  local found, _ = Choice.read(assert(Choice.path(Env.get)))
  return if found is string then found else "" end
end

--- The model `model` with the key of its company, or nil where that is not kept.
local function backend(): Backend?
  local company = Choice.provider(model) or ""
  local keys = assert(Keys.read(assert(Keys.path(Env.get))))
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

--- Says words of the model, as they come.
local function speak(text: string)
  if last == "step" then waiting = waiting .. "\n" end
  last, waiting = "words", waiting .. text
  if Clock.monotonic_ns() - flushed > Clock.ms(60) then flush() end
end

--- Says what the agent did, a line each.
local function step(text: string)
  if last == "words" then waiting = waiting .. "\n\n" end
  last, waiting = "step", waiting .. "- " .. text .. "\n"
  flush()
end

--- The texts that the model changed, and what the person took back in them that it has not heard of yet.
local touched: mut {string: boolean} = {}
local news: mut {string} = {}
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
    name = "string: such as plan.md, sub/a.tl, /use/plumb.tl, +ls or +Notes",
    first = "integer: optional: the first line",
    last = "integer: optional: the last line",
  }, function(input: Tools.Object): Tools.Result
    local name = word(input, "name")
    local whole, why = text_of(name)
    if whole == nil then return bad(why) end
    local lines = String.split(whole, "\n")
    local count = if lines[#lines] == "" then #lines - 1 else #lines end
    local first = math.max(Json.integer_of(input["first"]) or 1, 1)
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
  tool("run", "Runs a line of the shell in your folder, and gives what it prints. It ends after 120 seconds.", {
    line = "string: the line",
  }, function(input: Tools.Object): Tools.Result
    local line = word(input, "line")
    step("ran `` " .. (String.split(line, "\n")[1] or "") .. " ``")
    local script = 'win() { cosmic ' .. HERE .. '/win.tl "$@"; }\n' .. line
    local got, why = Child.run({ assert(Proc.executable()), "sh", "-c", script }, { stdin = "null", stdout = "capture", stderr = "stdout", timeout_ns = Clock.seconds(120) })
    if got == nil then return bad(why) end
    local out, status = String.as_utf8(got.stdout or ""), Child.shell_status(got)
    if #out > 32000 then
      out = String.as_utf8(out:sub(1, 16000)) .. "\n… cut …\n" .. String.as_utf8(out:sub(-16000))
    end
    if status ~= 0 then out = out .. "\nexit " .. tostring(status) end
    return good(if String.trim(out) == "" then "It printed nothing." else out end)
  end),
}

--- What the person can press in the tag of this window.
local WORDS <const>: {string} = { "Read", "Take", "Model", "Effort", "Key" }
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

--- What the person says or gives, as a quotation below a line and the time.
local function quoted(text: string)
  assert(Link.write(own .. "/add", (if last == "none" then "" else "\n\n" end) .. "---\n\n" .. now_text() .. "\n\n> " .. String.trim(text):gsub("\n", "\n> ") .. "\n\n"))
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
    local id, name = line:match("^(%S+) (.+)$")
    if id ~= nil and id ~= own and name ~= nil then
      if Fs.basename(name):lower() == "+notes" then
        local text, _ = Link.read(id .. "/body")
        local _, count = (text or ""):gsub("%]%(<%./", "")
        name = name .. " with " .. String.counted(count, "note")
      end
      out[#out + 1] = name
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
  assert(Link.write(own .. "/add", (if last == "none" then "" else "\n\n" end) .. text .. "\n\n"))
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
  if COMPANY == "any" then assert(Choice.keep(assert(Choice.path(Env.get)), name)) end
end

--- Takes `name` as the effort, or says that it is none.
local function think(name: string)
  for _, one in ipairs(EFFORTS) do
    if one == name then
      effort = name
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
    assert(Keys.keep(assert(Keys.path(Env.get)), Choice.provider(model) or ""))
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
  if model == "" then menu() end
  local asked = ""
  while true do
    local now = backend()
    if model ~= "" and now ~= nil then
      if asked ~= "" then assert(Link.write(own .. "/ctl", "hidden")) end
      return now
    end
    local company = if model == "" then "" else Choice.provider(model) or "" end
    if company ~= asked then
      asked = company
      tell("**" .. model .. "** needs a key of " .. (CALLED[company] or company) .. ". It stays in this browser, and goes to that company alone.")
      assert(Link.write(own .. "/ctl", "hidden A key of " .. (CALLED[company] or company) .. ", then Enter"))
    end
    local event = events:receive()
    if event == nil or event == false then return nil end
    if event["kind"] == "typed" then
      local key = String.trim(word(event, "text"))
      local fault = Keys.fault(company, key)
      if fault == nil then
        assert(Keys.keep(assert(Keys.path(Env.get)), company, key))
      else
        tell("That is no key: " .. fault .. ".")
        asked = ""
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
  local held = back()
  if held == nil or model == "" then
    local last_one = chosen()
    local named = arg[2] or ""
    if named ~= "" then
      pick(named)
    elseif COMPANY == "any" or Choice.provider(last_one) == COMPANY then
      model = last_one
    end
    if (arg[3] or "") ~= "" then think(arg[3] or "") end
    if model == "" and COMPANY ~= "any" then model = FIRST[COMPANY] or "" end
  end
  assert(Link.write(own .. "/ctl", "input\nview\nline"))
  words_in_tag()
  local messages = held or {}
  Poll.spawn(function()
    for event in events do
      if event["kind"] == "press" or event["kind"] == "line" or event["kind"] == "typed" then
        if event["kind"] == "line" then assert(Link.write(own .. "/ctl", "line")) end
        local _, _ = queue:try_send(event)
      end
    end
    queue:close()
  end)
  Poll.spawn(function()
    for event in all do
      if event["kind"] == "body" and watched[word(event, "name"):lower()] == true then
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
  local cwd = Env.get("PWD") or "/home"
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
      if not streamed then speak(event.text) end
      streamed = false
      flush()
    elseif event.kind == "message" then
      keep(messages)
    end
  end
  --- What the person types while the model works goes to it at once. Notes and settings wait for the end of its turn.
  agent.steering = function(): {string}
    local out: mut {string} = {}
    while true do
      local event = queue:receive(0)
      if event == nil or event == false then break end
      if event["kind"] == "body" or event["kind"] == "typed" or setting(event) ~= nil then
        later[#later + 1] = event
      else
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
        local ok, why = agent:prompt(words .. "\n\n(The time: " .. now_text() .. ". The windows now: " .. windows() .. ")")
        if ok == nil then
          speak("**It stopped:** " .. tostring(why) .. "\n\n`Key` in the tag takes another key, and `Model` another model.")
        end
        tell(now_text())
        keep(messages)
        for name in pairs(watched) do
          if before[name] == nil then later[#later + 1] = { kind = "body", name = name } end
        end
      end
    end
  end
end

Poll.run(serve)
