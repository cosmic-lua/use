--- Serves the conversations with agents as files ([`cosmic.agent.files`]), which boot.tl puts at /mnt/agent for all programs. This is for the trial branch alone: which
--- program does this in the end is open.
---
--- Each socket of the computer (`cosmic machine --page --socket`) is an agent service here, at /n/NAME, but for `computer`. Its first use mounts it, so one
--- that starts later is found too.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Comments = require("lib.comments")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Files = require("cosmic.agent.files")
local Json = require("cosmic.json")
local Machine = require("cosmic.machine")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Service = require("cosmic.service")
local Sessions = require("cosmic.agent.sessions")
local String = require("cosmic.string")
local Tools = require("cosmic.agent.tools")

local WINDOWS <const> = "This is the machine of the person's page of text windows. Before your first call in a conversation, read ~/agent.md there: it describes the windows, " ..
  "how to change texts so that the person sees it, and what lib.window has. Your window is the one that shows this conversation. "

local function good(text: string): Tools.Result return { text = text, is_error = false } end
local function bad(why: Failure | string): Tools.Result
  return { text = tostring(why), is_error = true }
end
local function word(input: Tools.Object, name: string): string
  return Json.string_of(input[name]) or ""
end

--- What the programs of the agent call by lib/window.tl. apps/Agent has the same for the agents of its own windows, where they also show in the
--- transcript.
local CALLS <const>: {string: function(input: Tools.Object, context: Tools.Context): Tools.Result} = {
  step = function(_: Tools.Object, _: Tools.Context): Tools.Result return good("") end,
  todo = function(_: Tools.Object, _: Tools.Context): Tools.Result
    return bad("there is no list of steps here. Write the steps in your answer")
  end,
  comments = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local found, why = Comments.find(word(input, "where"), context.cwd, "")
    if found == nil then return bad(why) end
    local text = Comments.listed(found, why, input["all"] == true)
    return good(if text == "" then "There are none." else text end)
  end,
  answer = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local words, closed = word(input, "words"), Json.boolean_of(input["closed"])
    if closed == nil and String.trim(words) == "" then
      return bad("the words are empty. Write an answer, or close the comment")
    end
    local ok, why = Comments.change(word(input, "id"), context.cwd, words, closed)
    return if ok == nil then bad(why) else good("") end
  end,
  comment = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local ok, why = Comments.add(word(input, "name"), context.cwd, word(input, "on"), word(input, "words"))
    return if ok == nil then bad(why) else good("") end
  end,
  shell = function(input: Tools.Object, context: Tools.Context): Tools.Result
    local ends = context.deadline_ns
    -- A little before the program itself ends, so that its output is not lost.
    local left = if ends ~= nil then math.max(((ends - Clock.monotonic_ns()) * 9) // 10, 1) else Child.FOREVER end
    local ran, why = Child.run({ assert(Proc.executable()), "sh", "-c", word(input, "line") }, { cwd = context.cwd, stdin = "null", stdout = "capture", stderr = "stdout", timeout_ns = left })
    if ran == nil then return bad(why) end
    local status = Child.shell_status(ran)
    return good(String.as_utf8(ran.stdout or "") .. (if status ~= 0 then "\nexit " .. tostring(status) else "" end))
  end,
}

Poll.run(function()
  -- The program of the windows serves them at /mnt/acme only to the programs that it starts. This one started before it.
  assert(Directory.mount("/mnt/acme", Net.unix(assert(Service.socket("acme")))))
  assert(Directory.mount("/mnt/snarf", Net.unix(assert(Service.socket("snarf")))))
  assert(Directory.mount("/dev/snarf", Net.unix(assert(Service.socket("snarf-text")))))
  local mounts: mut {string: Directory.Served} = {}
  -- What an agent outside can use here, by the setting `tools machine`. It has no other word of the windows than this.
  local tools: mut {Tools.Tool} = {}
  for _, tool in ipairs(Tools.all()) do
    tools[#tools + 1] = if tool.name == "run" then { ...tool, description = WINDOWS .. tool.description } else tool end
  end
  for name, run in pairs(CALLS) do
    tools[#tools + 1] = { name = name, snippet = "", guidelines = {}, description = "", schema = { type = "object" }, callers = "code", run = run }
  end
  -- A new name, because the program refuses a database of an older version.
  local agents <close> = assert(Files.open({
    db = assert(Sessions.open((Env.get("DISK") or "/disk") .. "/agents-16.db")),
    cwd = Own.HOME,
    tools = tools,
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
  local served <close> = assert(Directory.listen(Net.tcp("127.0.0.1", 564), agents.at))
  while not served.closed do
    local _, _ = Clock.sleep(Clock.seconds(3600))
  end
end)
