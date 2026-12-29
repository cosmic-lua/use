--- Lets the Antigravity of the person's computer work with the tools of a program here, by the bridge (lib/bridge.tl).
---
--- Each turn is one process of `agy acp`, which continues the conversation of the last turn. It speaks the Agent Client Protocol
--- (https://agentclientprotocol.com). It asks for the tools at an address of the bridge, by MCP. The bridge passes these requests on as lines
--- `{"mcp": NUMBER, "message": MESSAGE}`, and gives Antigravity what this program answers.

local Bridge = require("lib.bridge")
local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")
local Tools = require("cosmic.agent.tools")

local type Object = {string: Json.Value}
local NONE <const>: Object = {}

local record Antigravity
  COMPANY: string
  CHOICES: {string}
end

--- A model of Antigravity: its name there, and its highest effort.
local record Model
  name: string
  most: string
end
local MODELS <const>: {string: Model} = {
  helium = { name = "gemini-helium", most = "xhigh" }, neon = { name = "gemini-4-neon", most = "xhigh" }, carbon = { name = "gemini-4-carbon", most = "high" },
  hydrogen = { name = "gemini-4-hydrogen", most = "xhigh" }, opus = { name = "claude-opus-5-5", most = "high" }, sonnet = { name = "claude-sonnet-5-5", most = "high" },
}
--- The company of these models, in names such as `antigravity/helium`.
Antigravity.COMPANY = "antigravity"
--- The names of the models, in the order of the menu.
Antigravity.CHOICES = { "antigravity/helium", "antigravity/neon", "antigravity/carbon", "antigravity/hydrogen", "antigravity/opus", "antigravity/sonnet" }

--- Returns the short name of the model `name`, such as `helium` for `antigravity/helium`, or nil if Antigravity has no such model.
function Antigravity.model(name: string): string?
  local short = name:match("^antigravity/(%a+)$")
  return if short ~= nil and MODELS[short] ~= nil then short else nil end
end

--- Returns the id of a model with an effort, as Antigravity names it.
local function id_of(name: string, effort: string): string
  local one = assert(MODELS[Antigravity.model(name) or ""])
  local high = effort == "xhigh" or effort == "max"
  return one.name .. "-" .. (if high then one.most else effort end)
end

--- The words of a turn that the person stopped before Antigravity received them. The next turn begins with them.
local left = ""

--- Runs one turn of `talk` with `words`, and with the words that `steering` returns meanwhile.
function Antigravity.prompt(talk: Bridge.Talk, words: string): (true) | (nil, Failure)
  local made, unmade = Bridge.ask("POST", "", assert(Json.encode({ program = "antigravity", system = talk.system })))
  if made == nil then return nil, unmade end
  local agent = assert(Json.decode_object(made))
  local id = Json.string_of(agent["id"]) or ""
  if agent["program"] ~= "antigravity" then
    local _, _ = Bridge.ask("DELETE", "/" .. id)
    return nil, Failure.new("this bridge has no Antigravity. Start a newer version of cmd/bridge")
  end
  local lines: Channel.Queue<Object> = Channel.new({ capacity = 1 << 20 })
  Poll.spawn(function() Bridge.follow(id, lines) end)

  -- A tool can end after the turn, when `talk` belongs to another one.
  local said = talk.said
  local trouble: Failure? = nil
  --- Why a line was not sent. The process has ended then, so the turn ends when its last lines are read.
  local unsent: Failure? = nil
  local function send(line: Object)
    local ok, why = Bridge.ask("POST", "/" .. id, assert(Json.encode(line)))
    if ok == nil then unsent = unsent or why end
  end
  --- What receives the answer to each request, by the number of the request. An error comes without a result.
  local answers: mut {integer: function(result: Object?, why: string)} = {}
  local count = 0
  local function request(method: string, params: Object, done: function(result: Object?, why: string))
    count = count + 1
    answers[count] = done
    send({ jsonrpc = "2.0", id = count, method = method, params = params })
  end

  local prompting, stopped, over, listed = false, false, false, false
  --- Returns the words that arrived. When the turn stops, they wait for the next one.
  local function heard(): {string}
    return if over or stopped or talk.stopping() then {} else talk.steering() end
  end

  --- The message of the model that arrives now: its id and its text.
  local message, text = "", ""
  local function whole()
    if text ~= "" then
      said("assistant", text)
      talk.on("text", text)
    end
    text = ""
  end

  --- Answers the request `number` for the tools.
  local function mcp(number: Json.Value, asked: Object)
    local method, params = asked["method"], Json.object_of(asked["params"]) or {}
    local result: Object? = nil
    if method == "initialize" then
      result = { protocolVersion = params["protocolVersion"]!, capabilities = { tools = NONE }, serverInfo = { name = "machine", version = "1" } }
    elseif method == "ping" then
      result = NONE
    elseif method == "tools/list" then
      local list: mut {Json.Value} = {}
      for _, tool in ipairs(talk.tools) do
        -- Without this mark the model does not see the tool at first.
        list[#list + 1] = { name = tool.name, description = tool.description, inputSchema = tool.schema, _meta = { ["antigravity/alwaysLoad"] = true } }
      end
      result = { tools = Json.array(list) }
    elseif method == "tools/call" then
      local out: mut {Json.Value} = {}
      local bad = true
      if stopped or over then
        out[1] = { type = "text", text = "The person stopped the turn." }
      else
        local name, given, call = Json.string_of(params["name"]) or "", Json.object_of(params["arguments"]) or {}, id .. "-" .. tostring(number)
        whole()
        said("assistant", Json.array({ { type = "tool_use", id = call, name = name, input = given } }))
        local got = Tools.dispatch(talk.tools, name, given, { cwd = talk.cwd })
        out[1], bad = { type = "text", text = String.as_utf8(got.text) }, got.is_error == true
        -- Antigravity takes no words during a turn, so they come with the result of a tool.
        for _, more in ipairs(heard()) do
          out[#out + 1] = { type = "text", text = "This is not from the tool. It arrived for you while the tool ran:\n\n" .. more }
        end
        said("user", Json.array({ { type = "tool_result", tool_use_id = call, content = Json.array(out), is_error = bad } }))
      end
      result = { content = Json.array(out), isError = bad }
    end
    local body = ""
    -- A notification has no id and gets no answer.
    if asked["id"] ~= nil then
      local reply: mut {string: Json.Value} = { jsonrpc = "2.0", id = asked["id"]! }
      if result ~= nil then
        reply["result"] = result
      else
        reply["error"] = { code = -32601, message = "no such method" }
      end
      body = assert(Json.encode(reply))
    end
    local _, _ = Bridge.ask("POST", "/" .. id .. "/" .. tostring(number), body)
    if method == "tools/list" then listed = true end
  end

  --- The time of the last line after the answer of the model was complete.
  local answered: integer? = nil
  local function say(what: string)
    prompting = true
    said("user", what)
    request("session/prompt", { sessionId = talk.session, prompt = Json.array({ { type = "text", text = what } }) }, function(result: Object?, why: string)
      local reason = if result ~= nil then Json.string_of(result["stopReason"]) or "" else why end
      talk.turned(result or NONE, nil, if reason ~= "end_turn" then reason else nil end)
      if stopped then
        over = true
      elseif reason ~= "end_turn" then
        trouble = Failure.new("Antigravity ended the turn: " .. reason)
      else
        -- The last pieces of the text can come after this answer.
        answered = Clock.monotonic_ns()
      end
    end)
  end
  --- When the conversation is there. The model must see the tools in its first turn, so the words wait until Antigravity has the list.
  local ready: integer? = nil
  local function opened()
    -- A conversation that continues has the default model again.
    request("session/set_model", { sessionId = talk.session, modelId = id_of(talk.model, talk.effort) }, function(result: Object?, why: string)
      if result == nil then trouble = Failure.new(why) else ready = Clock.monotonic_ns() end
    end)
  end
  local function start()
    -- The bridge adds the folder and the address of the tools.
    if talk.session ~= "" then
      request("session/resume", { sessionId = talk.session }, function(result: Object?, why: string)
        if result ~= nil then
          opened()
        elseif why:find("Failed to read session", 1, true) == nil then
          trouble = Failure.new(why)
        else
          talk.session = ""
          talk.on("delta", "*Antigravity no longer has the earlier conversation, so this is a new one.*\n\n")
          start()
        end
      end)
      return
    end
    request("session/new", NONE, function(result: Object?, why: string)
      if result == nil then
        trouble = Failure.new(why)
        return
      end
      talk.session = Json.string_of(result["sessionId"]) or ""
      talk.begun(talk.session)
      opened()
    end)
  end

  --- Handles one line of Antigravity.
  local function take(line: Object)
    local method, params = line["method"], Json.object_of(line["params"]) or {}
    if line["mcp"] ~= nil then
      Poll.spawn(function() mcp(line["mcp"]!, Json.object_of(line["message"]) or {}) end)
    elseif method == "session/request_permission" then
      -- Only the tools of this page are allowed.
      local name = Json.string_of((Json.object_of(params["toolCall"]) or {})["name"]) or ""
      local wanted = if name:find("^mcp_machine_") ~= nil then "allow_once" else "reject_once" end
      local chosen = ""
      for _, one in ipairs(Json.array_of(params["options"]) or {}) do
        local option = Json.object_of(one) or {}
        if option["kind"] == wanted then chosen = Json.string_of(option["optionId"]) or "" end
      end
      send({ jsonrpc = "2.0", id = line["id"]!, result = { outcome = { outcome = "selected", optionId = chosen } } })
    elseif method == "session/update" then
      local update = Json.object_of(params["update"]) or {}
      if update["sessionUpdate"] == "agent_message_chunk" and prompting then
        local piece = Json.string_of((Json.object_of(update["content"]) or {})["text"]) or ""
        local from = Json.string_of(update["messageId"]) or ""
        if from ~= message and text ~= "" then
          whole()
          piece = "\n\n" .. piece
        end
        message, text = from, text .. piece
        if piece ~= "" then talk.on("delta", piece) end
      elseif update["sessionUpdate"] == "tool_call" then
        whole()
      end
    elseif method ~= nil then
      if line["id"] ~= nil then
        send({ jsonrpc = "2.0", id = line["id"]!, error = { code = -32601, message = "not supported" } })
      end
    else
      local number = math.tointeger(line["id"]) or 0
      local done = answers[number]
      answers[number] = nil
      if done ~= nil then
        local wrong = Json.object_of(line["error"]) or {}
        done(Json.object_of(line["result"]), Json.string_of(wrong["message"]) or "Antigravity reported an error")
      end
    end
  end

  request("initialize", { protocolVersion = 1, clientCapabilities = { fs = { readTextFile = false, writeTextFile = false }, terminal = false },
    clientInfo = { name = "use", version = "1" } }, function(result: Object?, why: string)
      if result == nil then trouble = Failure.new(why) else start() end
    end)
  local since, sent = 0, false
  while not over and trouble == nil do
    local now = Clock.monotonic_ns()
    if talk.stopping() and not stopped then
      stopped, since = true, now
      if prompting and answered == nil then
        send({ jsonrpc = "2.0", method = "session/cancel", params = { sessionId = talk.session } })
      else
        over = true
      end
    elseif stopped and now - since > Clock.seconds(5) then
      over = true
    elseif ready ~= nil and not stopped and (listed or now - ready! > Clock.seconds(10)) then
      ready = nil
      local all = left .. words
      left = ""
      say(all)
      sent = true
    elseif answered ~= nil and not stopped and now - answered! > Clock.ms(300) then
      answered, prompting = nil, false
      whole()
      -- Words that arrived during the last answer start another turn.
      local more = heard()
      over = #more == 0
      if not over then say(table.concat(more, "\n\n")) end
    end
    local line, late = lines:receive(Clock.ms(100))
    if line == false then
      trouble = trouble or Bridge.ended(id, "Antigravity", unsent)
    elseif line ~= nil then
      take(line)
      if answered ~= nil then answered = Clock.monotonic_ns() end
    elseif late.kind ~= "timeout" then
      trouble = late
    end
  end
  -- A call that still runs takes no more words: they are for the next turn.
  over = true
  whole()
  if stopped and not sent then left = left .. words .. "\n\n" end
  lines:close()
  local _, _ = Bridge.ask("DELETE", "/" .. id)
  local why = trouble
  if why ~= nil then return nil, why end
  return true
end

return Antigravity
