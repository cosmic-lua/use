--- Lets the Claude Code of the person's computer work with the tools of a program here. The page must come from a bridge, a small server on that
--- computer (cmd/bridge/README.md in the repository of this page, and /guides/bridge).
---
--- Each turn is one process of Claude Code. It continues the conversation of the last turn (`--resume`) and has no other tools than those
--- given here. It speaks JSON lines: https://code.claude.com/docs/en/headless describes most of them. The lines `mcp_message` carry MCP, by which it lists and
--- calls the tools.

local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Http = require("cosmic.http")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")
local Tools = require("cosmic.agent.tools")

local type Object = {string: Json.Value}
local NONE <const>: Object = {}
--- Claude Code tells the model about the computer that it runs on, and has no option to leave that out.
local HERE <const> = "\n\nOther messages can name the folder, the shell and the operating system of another computer. Your tools do not reach it. They work in the machine of this page."

local record ClaudeCode
  --- One conversation, which a program makes and changes.
  record Talk
    --- The id that Claude Code gave the conversation, or "" before the first turn.
    mut session: string
    --- Receives a new `session`, so that the program can store it.
    begun: function(session: string)
    mut model: string
    mut effort: string
    --- The system prompt.
    system: string
    tools: {Tools.Tool}
    --- The tools whose calls can run at the same time. Claude Code waits for the end of each call of the others.
    together: {string: boolean}
    cwd: string
    --- Receives the text of the model: each piece as it arrives (`delta`), and then each whole text (`text`).
    mut on: function(kind: string, text: string)
    --- Returns the words that arrived for the model since the last call.
    mut steering: function(): {string}
    --- Returns whether the turn must stop now.
    mut stopping: function(): boolean
  end
end

--- The page sends the requests to this address to the bridge (bridge.js).
local BRIDGE <const> = "https://bridge.internal/agents"

--- Sends a request to the bridge and returns the body of its answer. While the page loads again, no request succeeds, so this tries for 10 seconds.
--- If only the answer was lost, the bridge gets the request twice.
local function ask(method: string, path: string, body?: string): (string) | (nil, Failure)
  local trouble: Failure? = nil
  for _ = 1, 20 do
    local reply, why = Http.request(method, BRIDGE .. path, { timeout_ns = Http.FOREVER, body = body, max_bytes = 1 << 30 })
    if reply ~= nil then
      if reply.status < 300 then return reply.body end
      return nil, Failure.new(if reply.body ~= "" then reply.body else "the bridge answered " .. tostring(reply.status) end)
    end
    trouble = why
    assert(Clock.sleep(Clock.ms(500)))
  end
  return nil, Failure.new("the bridge does not answer: " .. tostring(trouble))
end

local found = false
--- Returns whether this page comes from a bridge.
function ClaudeCode.here(): boolean
  if not found then
    local reply, _ = Http.request("GET", BRIDGE, { timeout_ns = Clock.seconds(10) })
    -- A bridge that waits for the sign-in answers with 401.
    found = reply ~= nil and (reply.status == 200 or reply.status == 401)
  end
  return found
end

--- Queues the lines of the agent `id` in `lines` until its process ends. One request always waits, so that the page notices if this program ends.
local function follow(id: string, lines: Channel.Queue<Object>)
  local seen = 0
  while not lines:closed() do
    local text, _ = ask("GET", "?" .. id .. "=" .. tostring(seen))
    local all = if text ~= nil then Json.decode_object(text) else nil end
    local came = if all ~= nil then Json.object_of(all[id]) else nil end
    if came == nil then break end
    for _, line in ipairs(Json.array_of(came["lines"]) or {}) do
      seen = seen + 1
      local what = Json.decode_object(Json.string_of(line) or "")
      if what ~= nil then local _, _ = lines:send(what) end
    end
    if came["ended"] == true then break end
  end
  lines:close()
end

--- Runs one turn of `talk` with `words`, and with the words that `steering` returns meanwhile.
function ClaudeCode.prompt(talk: ClaudeCode.Talk, words: string): (true) | (nil, Failure)
  local made, unmade = ask("POST", "", assert(Json.encode({ model = talk.model, effort = talk.effort, resume = talk.session, system = talk.system .. HERE })))
  if made == nil then return nil, unmade end
  local id = Json.string_of(assert(Json.decode_object(made))["id"]) or ""
  local lines: Channel.Queue<Object> = Channel.new({ capacity = 1 << 20 })
  Poll.spawn(function() follow(id, lines) end)

  --- Why the turn failed. If a line was not sent, the last lines of the process can still give a better reason.
  local trouble: Failure? = nil
  local unsent: Failure? = nil
  local function send(line: Object)
    local ok, why = ask("POST", "/" .. id, assert(Json.encode(line)))
    if ok == nil then unsent = unsent or why end
  end
  local function say(text: string)
    send({ type = "user", message = { role = "user", content = text } })
  end
  --- Answers the MCP message in the line `request`.
  local function mcp(request: Object, message: Object, result: Object)
    -- A notification has no id.
    local number: Json.Value = 0
    if message["id"] ~= nil then number = message["id"]! end
    send({ type = "control_response", response = { subtype = "success", request_id = request["request_id"]!,
      response = { mcp_response = { jsonrpc = "2.0", id = number, result = result } } } })
  end

  local stopped, over, lost = false, false, false
  --- Returns the words that arrived. When the turn stops, they wait for the next one.
  local function heard(): {string}
    return if over or stopped or talk.stopping() then {} else talk.steering() end
  end
  --- Handles one line. Returns the failure of the turn, if it failed.
  local function take(line: Object): Failure?
    local kind = line["type"]
    if kind == "control_request" then
      local message = Json.object_of((Json.object_of(line["request"]) or {})["message"]) or {}
      local params = Json.object_of(message["params"]) or {}
      if message["method"] == "initialize" then
        mcp(line, message, { protocolVersion = params["protocolVersion"]!, capabilities = { tools = NONE }, serverInfo = { name = "machine", version = "1" } })
      elseif message["method"] == "tools/list" then
        local list: mut {Json.Value} = {}
        for _, tool in ipairs(talk.tools) do
          list[#list + 1] = { name = tool.name, description = tool.description, inputSchema = tool.schema, annotations = { readOnlyHint = talk.together[tool.name] == true } }
        end
        mcp(line, message, { tools = Json.array(list) })
      elseif message["method"] ~= "tools/call" then
        mcp(line, message, {})
      elseif not stopped then
        Poll.spawn(function()
          local result = Tools.dispatch(talk.tools, Json.string_of(params["name"]) or "", Json.object_of(params["arguments"]) or {}, { cwd = talk.cwd })
          -- Claude Code gives these words to the model together with the result.
          for _, more in ipairs(heard()) do
            say(more)
          end
          mcp(line, message, { content = Json.array({ { type = "text", text = String.as_utf8(result.text) } }), isError = result.is_error })
        end)
      end
    elseif kind == "system" and line["subtype"] == "init" then
      local session = Json.string_of(line["session_id"]) or ""
      if session ~= talk.session then
        talk.session = session
        talk.begun(session)
      end
    elseif kind == "stream_event" then
      local delta = Json.object_of((Json.object_of(line["event"]) or {})["delta"]) or {}
      if delta["type"] == "text_delta" then
        talk.on("delta", Json.string_of(delta["text"]) or "")
      end
    elseif kind == "assistant" then
      for _, part in ipairs(Json.array_of((Json.object_of(line["message"]) or {})["content"]) or {}) do
        local text = Json.string_of((Json.object_of(part) or {})["text"])
        if text ~= nil then talk.on("text", text) end
      end
    elseif kind == "result" then
      local errors = Json.array_of(line["errors"]) or {}
      local why = Json.string_of(line["result"]) or Json.string_of(errors[1]) or "Claude Code reported an error"
      lost = why:find("No conversation found", 1, true) ~= nil
      if not stopped and line["is_error"] == true then return Failure.new(why) end
      -- Words that arrived during the last answer start another turn.
      local more = heard()
      over, stopped = #more == 0, false
      if not over then say(table.concat(more, "\n\n")) end
    end
    return nil
  end

  send({ type = "control_request", request_id = "start", request = { subtype = "initialize", sdkMcpServers = Json.array({ "machine" }) } })
  say(words)
  while not over and trouble == nil do
    if talk.stopping() and not stopped then
      stopped = true
      send({ type = "control_request", request_id = "stop", request = { subtype = "interrupt" } })
    end
    local line, late = lines:receive(Clock.ms(100))
    if line == false then
      trouble = unsent or Failure.new("Claude Code ended. The terminal of the bridge shows why")
    elseif line ~= nil then
      trouble = take(line)
    elseif late.kind ~= "timeout" then
      trouble = late
    end
  end
  -- A call that still runs takes no more words: they are for the next turn.
  over = true
  lines:close()
  local _, _ = ask("DELETE", "/" .. id)
  local why = trouble
  if why == nil then return true end
  if lost and talk.session ~= "" then
    talk.session = ""
    talk.on("delta", "*Claude Code no longer has the earlier conversation, so this is a new one.*\n\n")
    return ClaudeCode.prompt(talk, words)
  end
  return nil, why
end

return ClaudeCode
