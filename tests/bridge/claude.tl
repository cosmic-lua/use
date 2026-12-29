--- Stands in for Claude Code in bridge_test.tl. It speaks the lines of its version 2.1.358 with `--output-format=stream-json`, without a model. The
--- words `run LINE` call the tool `run` of the page, `wait` does not answer until the interrupt, and all other words are repeated. It keeps the
--- words of a conversation in a file of its folder, and `recall` answers with them.

local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Oauth = require("cosmic.oauth")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

local type Object = {string: Json.Value}

--- Returns the value of the option `--name=value`, or nil.
local function option(name: string): string?
  local start = "--" .. name .. "="
  for _, word in ipairs(arg) do
    if String.starts_with(word, start) then return word:sub(#start + 1) end
  end
  return nil
end

local resumed = option("resume")
local session = resumed or (assert(Oauth.random(16)):gsub("[^%x]", "0"))
local file = session .. ".json"
--- The first lines of all words of this conversation, and those that came during a turn.
local kept, waiting: mut {string}, mut {string} = {}, {}
--- The results of the requests to the page, by id.
local answers: mut {string: Json.Value} = {}
local count = 0
--- What the turns of this process cost, in USD.
local cost = 0.0
local ready, works, interrupted = false, false, false

local function say(line: mut {string: Json.Value})
  line["session_id"] = session
  assert(Fs.stdout:write(assert(Json.encode(line)) .. "\n"))
end

local function keep(words: string)
  kept[#kept + 1] = words:match("^[^\n]*") or ""
  assert(Fs.write(file, assert(Json.encode(Json.array(kept)))))
end

--- Answers the turn in small pieces, and then with the whole text.
local function speak(text: string)
  for at = 1, #text, 8 do
    say({ type = "stream_event", event = { type = "content_block_delta", delta = { type = "text_delta", text = text:sub(at, at + 7) } } })
    assert(Clock.sleep(Clock.ms(5)))
  end
  say({ type = "assistant", message = { role = "assistant", content = Json.array({ { type = "text", text = text } }) } })
end

-- The program reads its input beside its other tasks only if the pipe does not block.
assert(sys.set_nonblocking(0, true))
Poll.run(function()
  local news = Poll.notifier()
  --- The ids of the calls of tools, by the id of their request.
  local uses: mut {string: string} = {}

  --- Sends a message of MCP to the page, and returns the id of the request.
  local function send(method: string, params: Object): string
    count = count + 1
    local id = "r" .. tostring(count)
    local message: mut {string: Json.Value} = { jsonrpc = "2.0", method = method, params = params }
    if not String.starts_with(method, "notifications/") then message["id"] = count end
    say({ type = "control_request", request_id = id, request = { subtype = "mcp_message", server_name = "machine", message = message } })
    return id
  end
  --- Waits for the result of the request `id`. Returns nil after an interrupt.
  local function result(id: string): Json.Value?
    while answers[id] == nil and not interrupted do
      assert(news:wait())
    end
    local answer = answers[id]
    -- It repeats the result of a tool as the message that the model gets.
    if answer ~= nil and uses[id] ~= nil then
      say({ type = "user", message = { role = "user", content = Json.array({ { type = "tool_result", tool_use_id = uses[id]!, content = assert(Json.object_of(answer))["content"]! } }) } })
    end
    return answer
  end
  --- Returns the text of the result of a tool.
  local function text_of(value: Json.Value?): string?
    if value == nil then return nil end
    local first = Json.object_of(assert(Json.array_of(assert(Json.object_of(value))["content"]))[1])
    return assert(Json.string_of(assert(first)["text"]))
  end
  local function call(tool: string, given: Object): string
    local use = "toolu_" .. tostring(count)
    say({ type = "assistant", message = { role = "assistant", model = "claude-played", content = Json.array({ { type = "tool_use", id = use, name = "mcp__machine__" .. tool, input = given } }) } })
    local id = send("tools/call", { name = tool, arguments = given })
    uses[id] = use
    return id
  end

  local function turn(words: string)
    works, interrupted = true, false
    while not ready do
      assert(news:wait())
    end
    keep(words)
    say({ type = "system", subtype = "init", tools = Json.array({ "mcp__machine__run" }), model = option("model") or "" })
    local first = words:match("^[^\n]*") or ""
    local line, name, what = first:match("^run (.*)$"), first:match("^ask (%S+) (%S*)")
    local failed = false
    if line ~= nil then
      local both = String.split(line, " beside ")
      local one = call("run", { line = both[1]! })
      if #both > 1 then result(call("run", { line = both[2]! })) end
      local text = text_of(result(one))
      -- Words that came meanwhile go to the model with the result.
      local heard = ""
      while #waiting > 0 do
        local more = table.remove(waiting, 1) or ""
        if heard == "" then heard = " Also heard: " .. (more:match("^[^\n]*") or "") .. "." end
        keep(more)
      end
      if text ~= nil then speak("It printed " .. String.trim(text) .. "." .. heard) end
      failed = text == nil
    elseif name ~= nil then
      local text = text_of(result(call("ask", { name = name, words = what or "" })))
      if text ~= nil then speak("It says: " .. text) end
      failed = text == nil
    elseif String.starts_with(first, "wait") then
      result("")
      failed = true
    elseif String.starts_with(first, "recall") then
      speak("I know " .. table.concat(kept, ", ") .. ".")
    elseif String.starts_with(first, "who") then
      speak((option("model") or "") .. " with " .. (option("effort") or "") .. ", told " .. (if #(option("system-prompt") or "") > 1000 then "agent.md" else "nothing" end) .. ".")
    elseif first == "expired" then
      -- Claude Code says a failure of the provider as a message of its own too.
      local why <const> = "Failed to authenticate: OAuth session expired and could not be refreshed"
      say({ type = "assistant", error = "authentication_failed", message = { role = "assistant", model = "<synthetic>", content = Json.array({ { type = "text", text = why } }) } })
      say({ type = "result", subtype = "success", is_error = true, result = why })
      works = false
      return
    else
      speak("You said " .. first .. ".")
    end
    cost = cost + 0.25
    say({ type = "result", subtype = if failed then "error_during_execution" else "success" end, is_error = failed, total_cost_usd = cost })
    works = false
    if #waiting > 0 then turn(table.remove(waiting, 1) or "") end
  end

  local settings = assert(Json.decode_object(option("settings") or "{}"))
  local denied = Json.array_of((Json.object_of(settings["permissions"]) or {})["deny"]) or {}
  assert(option("tools") == "" and table.concat(arg, "\n"):find("--disable-slash-commands", 1, true) ~= nil and denied[1] == "Read", "this Claude Code has tools of the computer")
  if resumed ~= nil then
    assert(resumed:find("/", 1, true) == nil, "this Claude Code reads a file of the computer")
    local text, _ = Fs.read(file)
    if text == nil then
      say({ type = "result", subtype = "error_during_execution", is_error = true, num_turns = 0, errors = Json.array({ "No conversation found with session ID: " .. session }) })
      return
    end
    for _, words in ipairs(assert(Json.decode_array(text))) do
      local one = assert(Json.string_of(words))
      kept[#kept + 1] = one
    end
  end

  for text in Stream.lines(Stream.from_fd(0), 1 << 30):each() do
    local line = assert(Json.decode_object(text))
    if line["type"] == "user" then
      local words = assert(Json.string_of(assert(Json.object_of(line["message"]))["content"]))
      if works then
        waiting[#waiting + 1] = words
      else
        works = true
        Poll.spawn(function() turn(words) end)
      end
    elseif line["type"] == "control_response" then
      local response = assert(Json.object_of(line["response"]))
      local its = Json.object_of((Json.object_of(response["response"]) or {})["mcp_response"]) or {}
      local none: Object = {}
      answers[assert(Json.string_of(response["request_id"]))] = Json.object_of(its["result"]) or none
    elseif (Json.object_of(line["request"]) or {})["subtype"] == "interrupt" then
      interrupted = true
    else
      Poll.spawn(function()
        local none: Object = {}
        result(send("initialize", { protocolVersion = "2025-11-25", capabilities = none }))
        send("notifications/initialized", none)
        local got = Json.object_of(result(send("tools/list", none))) or none
        assert(assert(Json.encode(got)):find('"name":"run"', 1, true) ~= nil, "the page has no tool `run`")
        ready = true
        news:notify_all()
      end)
    end
    news:notify_all()
  end
  -- The bridge is gone, or the page ended this agent.
  Proc.exit(0)
end)
