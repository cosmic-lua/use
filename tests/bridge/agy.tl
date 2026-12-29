--- Stands in for Antigravity in bridge_test.tl. It speaks the lines of `agy acp` 1.6.4, without a model, and asks for the tools by MCP over HTTP. The
--- words are those of the stand-in for Claude Code (claude.tl). It keeps the words of a conversation in a file of its folder.

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Http = require("cosmic.http")
local Json = require("cosmic.json")
local Oauth = require("cosmic.oauth")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

local type Object = {string: Json.Value}

--- The models without their effort, and whether each has the effort `xhigh`.
local MODELS <const>: {string: boolean} = { ["gemini-helium"] = true, ["gemini-4-neon"] = true, ["gemini-4-hydrogen"] = true, ["gemini-4-carbon"] = false, ["claude-opus-5-5"] = false, ["claude-sonnet-5-5"] = false }
local EFFORTS <const>: {string: boolean} = { low = true, medium = true, high = true }

local agent = arg[3] or ""
local told = assert(Fs.read(".agents/agents/" .. agent .. ".md"))
assert(arg[1] == "acp" and arg[2] == "--agent" and String.starts_with(told, "---\nname: " .. agent .. "\n") and told:find("\nexcludeDefaultComponents: true\n", 1, true) ~= nil, "this Antigravity has tools of the computer")

local session, model = "", "gemini-4-neon-high"
local kept: mut {string} = {}
local count, step = 0, 0
local stopped = false
--- The answers of the page to the questions whether a tool can run, by id.
local allowed: mut {string: Json.Value} = {}
--- The last piece of an answer, which comes after the end of the turn.
local late: Object? = nil
--- The address and the name of the server of the tools, and what it has.
local url, server, tools = "", "", ""

local function say(line: mut {string: Json.Value})
  line["jsonrpc"] = "2.0"
  assert(Fs.stdout:write(assert(Json.encode(line)) .. "\n"))
end

local function update(what: Object)
  say({ method = "session/update", params = { sessionId = session, update = what } })
end

--- Asks the server of the tools, and returns its result.
local function mcp(method: string, params: Object): Object
  local message: mut {string: Json.Value} = { jsonrpc = "2.0", method = method, params = params }
  if not String.starts_with(method, "notifications/") then
    count = count + 1
    message["id"] = count
  end
  local got = assert(Http.request("POST", url, { timeout_ns = Http.FOREVER, headers = { ["Content-Type"] = "application/json", ["Accept"] = "application/json, text/event-stream" }, body = assert(Json.encode(message)) }))
  local none: Object = {}
  if got.status == 202 then return none end
  assert(got.status == 200, "the tools answered " .. tostring(got.status))
  local reply = assert(Json.decode_object(got.body))
  assert(reply["error"] == nil or method == "server/discover", got.body)
  return Json.object_of(reply["result"]) or none
end

local function connect(servers: Json.Value?)
  local one = assert(Json.object_of(assert(Json.array_of(servers))[1]))
  Poll.spawn(function()
    assert(Clock.sleep(Clock.ms(50)))
    url, server = assert(Json.string_of(one["url"])), assert(Json.string_of(one["name"]))
    local none: Object = {}
    mcp("server/discover", none)
    mcp("initialize", { protocolVersion = "2025-11-25", capabilities = none, clientInfo = { name = "antigravity-client", version = "v1.0.0" } })
    mcp("notifications/initialized", none)
    for _, tool in ipairs(assert(Json.array_of(mcp("tools/list", none)["tools"]))) do
      local its = assert(Json.object_of(tool))
      if (Json.object_of(its["_meta"]) or {})["antigravity/alwaysLoad"] == true then
        tools = tools .. " " .. assert(Json.string_of(its["name"])) .. " "
      end
    end
  end)
end

local function speak(text: string)
  step = step + 1
  local id = "step-" .. tostring(step)
  local function piece(part: string): Object
    return { sessionUpdate = "agent_message_chunk", content = { type = "text", text = part }, messageId = id }
  end
  late = piece(text:sub(-1))
  for at = 1, #text - 1, 8 do
    update(piece(text:sub(at, math.min(at + 7, #text - 1))))
    assert(Clock.sleep(Clock.ms(5)))
  end
end

local function keep()
  assert(Fs.write(session .. ".json", assert(Json.encode(Json.array(kept)))))
end

-- The program reads its input beside its other tasks only if the pipe does not block.
assert(sys.set_nonblocking(0, true))
Poll.run(function()
  local news = Poll.notifier()

  --- Calls a tool of the page, and returns the texts of its result.
  local function call(tool: string, given: Object): {string}
    assert(tools:find(" " .. tool .. " ", 1, true) ~= nil, "there is no tool " .. tool)
    count = count + 1
    local id = tostring(count)
    local function its(status: string, kind?: string): mut {string: Json.Value}
      local out: mut {string: Json.Value} = { toolCallId = "call_" .. id, name = "mcp_" .. server .. "_" .. tool, status = status, kind = "other", rawInput = given }
      if kind ~= nil then out["sessionUpdate"] = kind end
      return out
    end
    update(its("pending", "tool_call"))
    say({ id = id, method = "session/request_permission", params = { sessionId = session, toolCall = its("pending"),
      options = Json.array({ { optionId = "allow", name = "Allow", kind = "allow_once" }, { optionId = "deny", name = "Deny", kind = "reject_once" } }) } })
    while allowed[id] == nil do
      assert(news:wait())
    end
    local outcome = Json.object_of(assert(Json.object_of(allowed[id]))["outcome"]) or {}
    assert(outcome["optionId"] == "allow", "the call was denied")
    local out: mut {string} = {}
    for _, part in ipairs(assert(Json.array_of(mcp("tools/call", { name = tool, arguments = given })["content"]))) do
      out[#out + 1] = Json.string_of(assert(Json.object_of(part))["text"]) or ""
    end
    update(its("completed", "tool_call_update"))
    return out
  end

  --- Does what the words say.
  local function does(first: string)
    local line, name, what = first:match("^run (.*)$"), first:match("^ask (%S+) (.*)$")
    if line ~= nil then
      local both = String.split(line, " beside ")
      local texts: {string}? = nil
      local open = #both
      for i, one in ipairs(both) do
        Poll.spawn(function()
          local got = call("run", { line = one })
          if i == 1 then texts = got end
          open = open - 1
          news:notify_all()
        end)
      end
      while open > 0 do
        assert(news:wait())
      end
      local said = assert(texts)
      local heard: mut {string} = {}
      for i, more in ipairs(said) do
        if i > 1 then heard[#heard + 1] = more:match("\n\n([^\n]*)") or "" end
      end
      speak("It printed " .. String.trim(said[1]!) .. "." .. (if #heard > 0 then " Also heard: " .. table.concat(heard, ", ") .. "." else "" end))
    elseif name ~= nil then
      speak("It says: " .. call("ask", { name = name, words = what or "" })[1]!)
    elseif String.starts_with(first, "recall") then
      speak("I know " .. table.concat(kept, ", ") .. ".")
    elseif String.starts_with(first, "who") then
      speak(model .. ", told " .. (if #told > 1000 then "agent.md" else "nothing" end) .. ".")
    elseif not String.starts_with(first, "wait") then
      speak("You said " .. first .. ".")
    else
      while not stopped do
        assert(news:wait())
      end
    end
  end

  --- Answers a request of the page. An error is for the page.
  local function answer(method: string, params: Object): (Object) | (nil, Failure)
    local given = Json.string_of(params["sessionId"]) or ""
    if method == "initialize" then
      return { protocolVersion = 1, agentCapabilities = { loadSession = true, mcpCapabilities = { http = true } } }
    elseif method == "session/new" then
      session = (assert(Oauth.random(16)):gsub("[^%x]", "0"))
      keep()
      connect(params["mcpServers"])
      return { sessionId = session, models = { currentModelId = model } }
    elseif method == "session/resume" then
      local text, _ = Fs.read(given .. ".json")
      if text == nil then
        return nil, Failure.new("Failed to read session " .. given .. "; retry, or load it with session/load")
      end
      session, kept = given, {}
      for _, words in ipairs(assert(Json.decode_array(text))) do
        local one = assert(Json.string_of(words))
        kept[#kept + 1] = one
      end
      connect(params["mcpServers"])
      return { models = { currentModelId = model } }
    elseif method == "session/set_model" then
      local id = Json.string_of(params["modelId"]) or ""
      local base, effort = id:match("^(.*)%-(%l+)$")
      local more = MODELS[base or ""]
      if more == nil or not (EFFORTS[effort or ""] == true or (effort == "xhigh" and more)) then
        return nil, Failure.new("Unknown model ID: " .. id)
      end
      model = id
      local none: Object = {}
      return none
    elseif method == "session/prompt" then
      late, stopped = nil, false
      local words = Json.string_of(assert(Json.object_of(assert(Json.array_of(params["prompt"]))[1]))["text"]) or ""
      local first = words:match("^[^\n]*") or ""
      kept[#kept + 1] = first
      keep()
      local over = false
      Poll.spawn(function()
        does(first)
        over = true
        news:notify_all()
      end)
      while not over and not stopped do
        assert(news:wait())
      end
      return { stopReason = if stopped then "cancelled" else "end_turn" end }
    end
    return nil, Failure.new("there is no method " .. method)
  end

  for text in Stream.lines(Stream.from_fd(0), 1 << 30):each() do
    local line = assert(Json.decode_object(text))
    local method, id = Json.string_of(line["method"]), if line["id"] ~= nil then line["id"]! else "" end
    if method == "session/cancel" then
      stopped = true
    elseif method == nil then
      allowed[assert(Json.string_of(id))] = assert(Json.object_of(line["result"]))
    else
      Poll.spawn(function()
        local result, why = answer(method, Json.object_of(line["params"]) or {})
        if result == nil then
          say({ id = id, error = { code = -32602, message = tostring(why) } })
        else
          say({ id = id, result = result })
          if method == "session/prompt" and late ~= nil then update(late!) end
        end
      end)
    end
    news:notify_all()
  end
  Proc.exit(0)
end)
