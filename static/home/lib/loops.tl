--- The tools of this machine for the agent of a conversation ([`cosmic.agent.loop`]), whichever model answers and wherever that runs. The window that shows
--- the conversation gives them (apps/Agent), so the programs of the agent have its variable winid, its folder and its mounts. Without a window,
--- services/agent.tl starts a program for it.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Comments = require("lib.comments")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Loop = require("cosmic.agent.loop")
local Own = require("lib.own")
local Proc = require("cosmic.proc")
local Sessions = require("cosmic.agent.sessions")
local String = require("cosmic.string")
local Talks = require("lib.talks")
local Todo = require("lib.todo")
local Tools = require("cosmic.agent.tools")
local Win = require("lib.win")
local Worker = require("cosmic.agent.worker")

local record Loops
  --- The database of `cosmic agent`, which has the conversations.
  DB: string
  --- What the programs of an agent can load: the modules of cosmic, and those that this program can load, such as lib.window. They have that one as Window
  --- without a require.
  MODULES: {string}
  --- Returns the tools for the agents of the conversations in the folder `at`.
  tools: function(at: string): {Tools.Tool}
  --- Returns the first text for each agent.
  told: function(id: string): string
  --- Returns which conversation this is.
  place: function(at: string, id: string, dir: string): string
end

Loops.DB = assert(Fs.data_dir("cosmic")) .. "/agent/sessions.db"
Loops.MODULES = { "cosmic", Own.CAME, "Window=lib.window" }

--- The number of bytes of the output that `shell` returns of a longer one. cosmic.agent refuses a longer answer of a call.
local OUTPUT_MOST <const> = 500000

local function good(text: string): Tools.Result return { text = text, is_error = false } end
local function bad(why: Failure | string): Tools.Result
  return { text = tostring(why), is_error = true }
end
local function word(input: Tools.Object, name: string): string
  return Json.string_of(input[name]) or ""
end

--- Returns the variables for the programs of the agent. FROM and FROMID tell the program of the window who started it, and the programs of the agent come
--- from its window. `agentid` is the id of the conversation.
local function environment(id: string): mut {string: string}
  local env = Env.all()
  env["FROM"], env["FROMID"], env["agentid"] = nil, Win.own, id
  -- How this window goes on is not theirs to say.
  env["COSMIC_RESUME"] = nil
  return env
end

--- Returns the name of the agent for its comments.
local function author(): string
  local window = if Win.own ~= "" then Win.find(Win.own) else nil end
  return if window ~= nil then Fs.basename(window.name) else "+Agent" end
end

--- The list of steps that each agent wrote last, by the id of its conversation, since this program started.
local lists: mut {string: string} = {}

--- Returns what the programs of an agent, whose conversation is in the folder `at`, call by lib/window.tl.
local function calls(at: string): {string: function(input: Tools.Object, context: Tools.Context): Tools.Result}
  return {
    -- The list is the file `files/todo` of the conversation, which its window shows and changes.
    todo = function(input: Tools.Object, context: Tools.Context): Tools.Result
      local id = context.session or ""
      local block = Todo.block(word(input, "steps"))
      if block == "" then
        return bad("the list is empty. Write one step on each line, such as [ ] Read the file")
      end
      local path = at .. "/" .. id .. "/files/todo"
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
      local found, why = Comments.find(word(input, "where"), context.cwd, input["all"] == true, Win.own)
      if found == nil then return bad(why) end
      local text = Comments.listed(found)
      return good(if text == "" then "There are none." else text end)
    end,
    answer = function(input: Tools.Object, _: Tools.Context): Tools.Result
      local words, closed = word(input, "words"), Json.boolean_of(input["closed"])
      if closed == nil and String.trim(words) == "" then
        return bad("the words are empty. Write an answer, or close the comment")
      end
      local ok, why = Comments.change(word(input, "id"), words, closed, author())
      return if ok == nil then bad(why) else good("") end
    end,
    comment = function(input: Tools.Object, context: Tools.Context): Tools.Result
      local ok, why = Comments.add(word(input, "name"), context.cwd, word(input, "on"), word(input, "words"), author())
      return if ok == nil then bad(why) else good("") end
    end,
    say = function(input: Tools.Object, _: Tools.Context): Tools.Result
      local name = word(input, "name")
      local to = Win.find(name)
      if to == nil then return bad(name .. ": there is no such window") end
      if Win.own == "" then
        return bad("no window shows your conversation, so the other one could not answer you")
      end
      local ok, why = Win.say(to.id, word(input, "words"))
      return if ok == nil then bad(why) else good("") end
    end,
    shell = function(input: Tools.Object, context: Tools.Context): Tools.Result
      local ends = context.deadline_ns
      -- A little before the program itself ends, so that its output is not lost.
      local left = if ends ~= nil then math.max(((ends - Clock.monotonic_ns()) * 9) // 10, 1) else Child.FOREVER end
      local settings = Talks.settings(at, context.session or "") or {}
      local env = environment(context.session or "")
      -- What starts another agent of this kind.
      env["AGENT"] = (settings["model"] or "") .. (if settings["effort"] ~= nil then " " .. settings["effort"]! else "" end)
      -- `todo` in this line prints its list, which the agent then shows.
      local line = "export REPORTS=print FROMID=$winid; " .. Own.commands() .. word(input, "line")
      local ran, why = Child.run({ assert(Proc.executable()), "sh", "-c", line }, { cwd = context.cwd, env = env, stdin = "null", stdout = "capture", stderr = "stdout", ends_with_parent = true, timeout_ns = left })
      if ran == nil then return bad(why) end
      local out = String.as_utf8(ran.stdout or "")
      if #out > OUTPUT_MOST then
        out = "… " .. tostring(#out - OUTPUT_MOST) .. " bytes cut …\n" .. String.as_utf8(out:sub(-OUTPUT_MOST))
      end
      local status = Child.shell_status(ran)
      return good(out .. (if status ~= 0 then "\nexit " .. tostring(status) else "" end))
    end,
  }
end

--- The instructions of each conversation, by its id: agent.md as it was at the first text since this program started. If they changed, the cache of the model
--- would miss.
local systems: mut {string: string} = {}

--- Returns the first text for each agent, by an API or elsewhere. Claude Code gets it as the instructions of an MCP server, of which it reads 4,096 characters:
--- these are what cosmic says of the tools, [`Loops.place`] and this text.
function Loops.told(id: string): string
  local text = systems[id] or Own.text("agent.md")
  systems[id] = text
  return text
end

--- Returns which conversation this is. It has no window, because another one can show the conversation later, and the cache of the model would then miss.
function Loops.place(at: string, id: string, dir: string): string
  return "Your conversation is " .. at .. "/" .. id .. ". Your folder is " .. dir .. ". A name without a / at the start is relative to it."
end

--- Returns the tools for the agents of the conversations in the folder `at`.
function Loops.tools(at: string): {Tools.Tool}
  local tools: mut {Tools.Tool} = {}
  for _, tool in ipairs(Tools.all()) do
    tools[#tools + 1] = tool
  end
  for name, run in pairs(calls(at)) do
    tools[#tools + 1] = { name = name, snippet = "", guidelines = {}, description = "", schema = { type = "object" }, callers = "code", run = run }
  end
  return tools
end

--- Gives the tools to the conversation `id` in the folder `at` until they are needed no more. `cwd` is the folder for the calls: that of the window, or the home
--- folder. A model with an API that this machine asks works in the folder of the conversation, if it has one. If `leaves` is true, this ends when no answer is to come. `ready` is called once this program has the loop. Returns nil and a Failure if another program has it.
function Loops.hold(at: string, id: string, cwd: string, leaves: boolean, ready?: function()): (true) | (nil, Failure)
  local db, unread = Sessions.open(Loops.DB)
  if db == nil then return nil, unread end
  local _closed <close> = db
  local settings = if at == Talks.AT then Talks.settings(at, id) else nil end
  local dir = if settings ~= nil and Talks.company(settings["model"] or "") ~= nil then settings["dir"] or cwd else cwd end
  return Loop.hold(at, {
    id = id,
    db = db,
    cwd = dir,
    leaves = leaves,
    tools = Loops.tools(at),
    -- Also those of its folder.
    modules = { Loops.MODULES[1]!, Loops.MODULES[2]!, Loops.MODULES[3]!, "." },
    instructions = function(): string
      return Loops.place(at, id, dir) .. "\n\n" .. Loops.told(id)
    end,
    worker = function(): Worker.Set
      return Worker.new(nil, { env = environment(id), timeout_ns = Child.FOREVER })
    end,
  }, ready)
end

return Loops
