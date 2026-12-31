--- Serves the conversations with agents as files ([`cosmic.agent.files`]), which boot.tl puts at /mnt/agent for all programs. The app Agent shows one in a
--- window.
---
--- A model such as `opus` answers here, by the API of its company with the person's key ([`Talks.backend`]). Each socket of the computer (`cosmic machine
--- --page --socket`) is an agent service, at /n/NAME, but for `computer`. Its first use mounts it, so one that starts later is found too.

local type Agent = require("cosmic.agent")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Comments = require("lib.comments")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.files")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Machine = require("cosmic.machine")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
local Sessions = require("cosmic.agent.sessions")
local String = require("cosmic.string")
local type Sqlite = require("cosmic.sqlite")
local Talks = require("lib.talks")
local Todo = require("lib.todo")
local Tools = require("cosmic.agent.tools")
local Win = require("lib.win")

--- What an agent service is told of this machine. The model of an API has agent.md itself.
local WINDOWS <const> = "This is the machine of the person's page of text windows. Before your first call in a conversation, read ~/agent.md there: it describes the windows, " ..
  "how to change texts so that the person sees it, and what lib.window has. Your window is the one that shows this conversation. "
--- The number of bytes of the output that `shell` returns of a longer one. cosmic.agent refuses a longer answer of a call.
local OUTPUT_MOST <const> = 500000

local function good(text: string): Tools.Result return { text = text, is_error = false } end
local function bad(why: Failure | string): Tools.Result
  return { text = tostring(why), is_error = true }
end
local function word(input: Tools.Object, name: string): string
  return Json.string_of(input[name]) or ""
end

--- Returns the window that shows the conversation of `context`, or nil if there is none.
local function window_of(context: Tools.Context): Win.Row?
  return Talks.window(context.session or "")
end
--- Returns the name of the agent for its comments.
local function author(context: Tools.Context): string
  local window = window_of(context)
  return if window ~= nil then Fs.basename(window.name) else "+Agent" end
end

--- The list of steps that each agent wrote last, by the id of its conversation, since this program started.
local lists: mut {string: string} = {}

--- What the programs of the agent call by lib/window.tl.
local CALLS <const>: {string: function(input: Tools.Object, context: Tools.Context): Tools.Result} = {
  -- The list is the file `files/todo` of the conversation, which its window shows and changes.
  todo = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local id = context.session or ""
    local block = Todo.block(word(input, "steps"))
    if block == "" then
      return bad("the list is empty. Write one step on each line, such as [ ] Read the file")
    end
    local path = Talks.AT .. "/" .. id .. "/files/todo"
    local there, _ = Fs.read(path)
    local now = there or ""
    if lists[id] ~= nil and lists[id] ~= now then
      lists[id] = now
      return bad("The person changed your todo list. It is now:\n\n" .. now .. "\n\nCall `Window.todo` again if the task still needs a list, and keep their changes")
    end
    local ok, why = Fs.write(path, block)
    if ok == nil then return bad(why) end
    lists[id] = block
    return good("")
  end,
  comments = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local window = window_of(context)
    local found, why = Comments.find(word(input, "where"), context.cwd, if window ~= nil then window.id else "" end)
    if found == nil then return bad(why) end
    local text = Comments.listed(found, why, input["all"] == true)
    return good(if text == "" then "There are none." else text end)
  end,
  answer = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local words, closed = word(input, "words"), Json.boolean_of(input["closed"])
    if closed == nil and String.trim(words) == "" then
      return bad("the words are empty. Write an answer, or close the comment")
    end
    local ok, why = Comments.change(word(input, "id"), context.cwd, words, closed, author(context))
    return if ok == nil then bad(why) else good("") end
  end,
  comment = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local ok, why = Comments.add(word(input, "name"), context.cwd, word(input, "on"), word(input, "words"), author(context))
    return if ok == nil then bad(why) else good("") end
  end,
  say = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local name = word(input, "name")
    local from, to = window_of(context), Win.find(name)
    if to == nil then return bad(name .. ": there is no such window") end
    if from == nil then
      return bad("no window shows your conversation, so the other one could not answer you")
    end
    local ok, why = Win.say(to.id, word(input, "words"), from.id)
    return if ok == nil then bad(why) else good("") end
  end,
  shell = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local ends = context.deadline_ns
    -- A little before the program itself ends, so that its output is not lost.
    local left = if ends ~= nil then math.max(((ends - Clock.monotonic_ns()) * 9) // 10, 1) else Child.FOREVER end
    local window = window_of(context)
    local settings = Talks.settings(context.session or "") or {}
    local env = Env.all()
    env["winid"] = if window ~= nil then window.id else "" end
    -- What starts another agent of this kind.
    env["AGENT"] = (settings["model"] or "") .. (if settings["effort"] ~= nil then " " .. settings["effort"]! else "" end)
    -- `todo` in this line prints its list, which the agent then shows.
    local line = "export REPORTS=print FROMID=$winid; " .. Own.commands() .. word(input, "line")
    local ran, why = Child.run({ assert(Proc.executable()), "sh", "-c", line }, { cwd = context.cwd, env = env, stdin = "null", stdout = "capture", stderr = "stdout", timeout_ns = left })
    if ran == nil then return bad(why) end
    local out = String.as_utf8(ran.stdout or "")
    if #out > OUTPUT_MOST then
      out = "… " .. tostring(#out - OUTPUT_MOST) .. " bytes cut …\n" .. String.as_utf8(out:sub(-OUTPUT_MOST))
    end
    local status = Child.shell_status(ran)
    return good(out .. (if status ~= 0 then "\nexit " .. tostring(status) else "" end))
  end,
}

--- Opens the database of `cosmic agent`. One that this version cannot read goes to another name, so that the agents can work.
local function database(): Sqlite.Handle
  local path = assert(Fs.data_dir("cosmic")) .. "/agent/sessions.db"
  local db, why = Sessions.open(path)
  if db ~= nil then return db end
  -- Any other failure, such as a full disk, is not one of the file.
  local said = tostring(why)
  local unread = false
  for _, words in ipairs({ "an older cosmic made", "a newer one, made it", "not a database", "malformed" }) do
    unread = unread or said:find(words, 1, true) ~= nil
  end
  assert(unread, said)
  local old = path .. ".old-" .. tostring(Clock.now_ns() // Clock.seconds(1))
  assert(Fs.stderr:write("agents: " .. said .. ". The file is now " .. old .. "\n"))
  assert(Fs.rename(path, old))
  for _, part in ipairs({ "-wal", "-shm" }) do
    local _, _ = Fs.rename(path .. part, old .. part)
  end
  return assert(Sessions.open(path))
end

--- The instructions of each conversation, by its id: agent.md as it was at the first text since this program started. If they changed, the cache of the model
--- would miss.
local systems: mut {string: string} = {}

Poll.run(function()
  -- The program of the windows serves them at /mnt/acme only to the programs that it starts. This one started before it.
  assert(Directory.mount("/mnt/acme", Net.unix(assert(Service.socket("acme")))))
  assert(Directory.mount("/mnt/snarf", Net.unix(assert(Service.socket("snarf")))))
  assert(Directory.mount("/dev/snarf", Net.unix(assert(Service.socket("snarf-text")))))
  local mounts: mut {string: Directory.Served} = {}
  local mine, theirs: mut {Tools.Tool}, mut {Tools.Tool} = {}, {}
  for _, tool in ipairs(Tools.all()) do
    mine[#mine + 1] = tool
    theirs[#theirs + 1] = if tool.name == "run" then { ...tool, description = WINDOWS .. tool.description } else tool end
  end
  for name, run in pairs(CALLS) do
    local tool: Tools.Tool = { name = name, snippet = "", guidelines = {}, description = "", schema = { type = "object" }, callers = "code", run = run }
    mine[#mine + 1] = tool
    theirs[#theirs + 1] = tool
  end
  local agents <close> = assert(Files.open({
    db = database(),
    cwd = Own.HOME,
    tools = theirs,
    api = function(id: string, model: string, dir: string): (Agent.Options) | (nil, Failure)
      local on, why = Talks.backend(if model:find("/", 1, true) ~= nil then "openrouter" else Talks.company(model) or "" end, model)
      if on == nil then return nil, why end
      local system = systems[id] or Own.text("agent.md")
      systems[id] = system
      return { provider = on.provider, model = on.model, sign = on.sign, base_url = on.base_url, cwd = dir, system = system, tools = mine,
        -- The programs of the model can load the modules of cosmic, and those that this program can load, such as lib.window.
        modules = { "cosmic", Own.base(Own.app("Agent")) },
        where = "Your id is " .. id .. ", and your conversation is /mnt/agent/" .. id .. ". Your folder is " .. dir .. ". A name without a / at the start is relative to it." }
    end,
    service = function(name: string): (string) | (nil, Failure)
      if mounts[name] == nil then
        local path = Machine.sockets()[name]
        if path == nil or name == "computer" then
          return nil, Failure.new("there is no agent service " .. name .. " at this machine: start one on the computer, and open the page of `cosmic machine --page`")
        end
        local mount, why = Directory.mount("/n/" .. name, Net.unix(path))
        if mount == nil then return nil, why end
        mounts[name] = mount
      end
      return "/n/" .. name
    end,
  }))
  local served <close> = assert(Directory.listen(Net.unix(assert(Service.socket("agent"))), agents.at, { stale = "replace" }))
  while not served.closed do
    local _, _ = Clock.sleep(Clock.seconds(3600))
  end
end)
