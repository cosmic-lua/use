--- Lets the Claude Code of the person's computer work with the tools of a program here. The person starts a bridge, a small server
--- on that computer. The page comes from it, or an app such as the one for the Mac connects to it (cmd/bridge/README.md in the repository of this page, and /guides/bridge).
---
--- Each turn is one process of Claude Code. It continues the conversation of the last turn (`--resume`) and has no other tools than those
--- given here. It speaks JSON lines: https://code.claude.com/docs/en/headless describes most of them. The lines `mcp_message` carry MCP, by which it lists and
--- calls the tools.

local Bridge = require("lib.bridge")
local Channel = require("cosmic.channel")
local Choice = require("cosmic.agent.choice")
local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local String = require("cosmic.string")
local Tools = require("cosmic.agent.tools")

local type Object = {string: Json.Value}
local NONE <const>: Object = {}
--- Claude Code tells the model about the computer that it runs on, and has no option to leave that out.
local HERE <const> = "\n\nOther messages can name the folder, the shell and the operating system of another computer. Your tools do not reach it. They work in the machine of this page."

local record ClaudeCode
  COMPANY: string
end

--- The company of the models that Claude Code runs, in names such as `claude/opus`. The name `opus` alone is that of the API of Anthropic.
ClaudeCode.COMPANY = "claude"

--- Returns the name in Claude Code of the model `name`, such as `opus` for `claude/opus`, or nil if Claude Code has no such model.
function ClaudeCode.model(name: string): string?
  local short = name:match("^claude/(.+)$")
  return if short ~= nil and Choice.provider(short) == "anthropic" then short else nil end
end

--- Returns whether the failure `why` of a turn says that Claude Code has no valid sign-in.
function ClaudeCode.signed_out(why: string): boolean
  local words = why:lower()
  return words:find("authenticat", 1, true) ~= nil or words:find("/login", 1, true) ~= nil or words:find("not logged in", 1, true) ~= nil
end

--- Runs one turn of `talk` with `words`, and with the words that `steering` returns meanwhile.
--- If `again` is true, the conversation already has `words`.
function ClaudeCode.prompt(talk: Bridge.Talk, words: string, again?: boolean): (true) | (nil, Failure)
  local made, unmade = Bridge.ask("POST", "", assert(Json.encode({ model = ClaudeCode.model(talk.model) or "", effort = talk.effort, resume = talk.session, system = talk.system .. HERE })))
  if made == nil then return nil, unmade end
  local id = Json.string_of(assert(Json.decode_object(made))["id"]) or ""
  local lines: Channel.Queue<Object> = Channel.new({ capacity = 1 << 20 })
  Poll.spawn(function() Bridge.follow(id, lines) end)

  --- Why the turn failed. If a line was not sent, the last lines of the process can still give a better reason.
  local trouble: Failure? = nil
  local unsent: Failure? = nil
  local function send(line: Object)
    local ok, why = Bridge.ask("POST", "/" .. id, assert(Json.encode(line)))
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
  --- Words of Claude Code itself, which stand in the place of an answer. If they say why the turn failed, they are only in its failure.
  local own: mut {string} = {}
  --- The text that came in pieces and not yet as a whole.
  local pieces = ""
  --- The cost of the turns of this process until now, in USD.
  local spent = 0.0
  local function cut()
    if pieces ~= "" then talk.said("assistant", pieces) end
    pieces = ""
  end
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
            talk.said("user", more)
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
        local piece = Json.string_of(delta["text"]) or ""
        pieces = pieces .. piece
        talk.on("delta", piece)
      end
    elseif kind == "user" or kind == "assistant" then
      local message = Json.object_of(line["message"]) or {}
      local content = message["content"]
      local its = kind == "assistant" and (line["error"] ~= nil or message["model"] == "<synthetic>")
      if content ~= nil and not its then
        talk.said(if kind == "user" then "user" else "assistant" end, content, Json.string_of(message["model"]))
      end
      if kind == "user" then return nil end
      for _, part in ipairs(Json.array_of(content) or {}) do
        local text = Json.string_of((Json.object_of(part) or {})["text"])
        if text ~= nil and its then
          own[#own + 1] = text
        elseif text ~= nil then
          pieces = ""
          talk.on("text", text)
        end
      end
    elseif kind == "result" then
      local errors = Json.array_of(line["errors"]) or {}
      local why = Json.string_of(line["result"]) or Json.string_of(errors[1]) or "Claude Code reported an error"
      lost = why:find("No conversation found", 1, true) ~= nil
      cut()
      local cost = Json.number_of(line["total_cost_usd"])
      talk.turned(line, if cost ~= nil then cost - spent else nil end, if line["is_error"] == true then why else nil end)
      spent = cost or spent
      if not stopped and line["is_error"] == true then return Failure.new(why) end
      for _, text in ipairs(own) do
        talk.said("assistant", text)
        talk.on("text", text)
      end
      own = {}
      -- Words that arrived during the last answer start another turn.
      local more = heard()
      over, stopped = #more == 0, false
      if not over then
        talk.said("user", table.concat(more, "\n\n"))
        say(table.concat(more, "\n\n"))
      end
    end
    return nil
  end

  if again ~= true then talk.said("user", words) end
  say(words)
  while not over and trouble == nil do
    if talk.stopping() and not stopped then
      stopped = true
      send({ type = "control_request", request_id = "stop", request = { subtype = "interrupt" } })
    end
    local line, late = lines:receive(Clock.ms(100))
    if line == false then
      trouble = Bridge.ended(id, "Claude Code", unsent)
    elseif line ~= nil then
      trouble = take(line)
    elseif late.kind ~= "timeout" then
      trouble = late
    end
  end
  -- A call that still runs takes no more words: they are for the next turn.
  over = true
  cut()
  lines:close()
  local _, _ = Bridge.ask("DELETE", "/" .. id)
  local why = trouble
  if why == nil then return true end
  if lost and talk.session ~= "" then
    talk.session = ""
    talk.on("delta", "*Claude Code no longer has the earlier conversation, so this is a new one.*\n\n")
    return ClaudeCode.prompt(talk, words, true)
  end
  return nil, why
end

return ClaudeCode
