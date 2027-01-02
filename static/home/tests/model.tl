--- Plays the model of an agent for a test: an HTTP server on the loopback that speaks as OpenRouter does. Everything else of the agent is real.
---
---     Model.run(function(said) return "I heard " .. said end, function(desk, model)
---       desk:line("+OpenRouter", "hello")
---       desk:text("+OpenRouter", "I heard hello")
---     end)

local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Server = require("cosmic.http.server")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")

--- The model that the agents name.
local NAME <const> = "maker/played"

local record Model
  --- A call of a tool of the agent.
  record Call
    name: string
    input: {string: Json.Value}
    --- Calls that the model makes at the same time.
    beside?: {Call}
  end
  --- What the model received last in each request: the words of the person, or the result of a tool.
  told: mut {string}
  --- The number of messages in the last request, with the system prompt.
  mut messages: integer
  --- The tools of the last request, as JSON.
  mut tools: string
  --- The system prompt of the last request, as JSON.
  mut system: string
  --- The URLs of the images in the last request.
  mut images: {string}
  --- The requests that the model has not answered yet.
  mut open: integer
end

--- Returns the text of a message without the time that the agent adds.
local function text_of(message: {string: Json.Value}): string
  local content = message["content"]
  local out = Json.string_of(content)
  if out == nil then
    local all: mut {string} = {}
    for _, one in ipairs(Json.array_of(content) or {}) do
      all[#all + 1] = Json.string_of((Json.object_of(one) or {})["text"]) or ""
    end
    out = table.concat(all, "\n")
  end
  return String.trim((out:gsub("\n\n%(The time.*$", "")))
end

--- Returns the URLs of the images in `messages`.
local function images_of(messages: {Json.Value}): {string}
  local out: mut {string} = {}
  for _, message in ipairs(messages) do
    for _, part in ipairs(Json.array_of((Json.object_of(message) or {})["content"]) or {}) do
      local image = Json.object_of((Json.object_of(part) or {})["image_url"])
      if image ~= nil then out[#out + 1] = assert(Json.string_of(image["url"])) end
    end
  end
  return out
end

--- Returns the events of the stream for `answer`.
local function streamed(answer: string | Model.Call): string
  local delta: mut {string: Json.Value} = { role = "assistant" }
  local reason = "stop"
  if answer is string then
    delta["content"] = answer
  else
    reason = "tool_calls"
    local calls: mut {Json.Value} = {}
    local function add(call: Model.Call)
      local one: Json.Value = { index = #calls, id = "c" .. tostring(Clock.monotonic_ns()) .. "." .. tostring(#calls), type = "function", ["function"] = { name = call.name, arguments = assert(Json.encode(call.input)) } }
      calls[#calls + 1] = one
    end
    add(answer)
    for _, call in ipairs(answer.beside or {}) do
      add(call)
    end
    delta["tool_calls"] = Json.array(calls)
  end
  local first = assert(Json.encode({ id = "g", model = NAME, choices = Json.array({ { index = 0, delta = delta } }) }))
  local none: {string: Json.Value} = {}
  local last = assert(Json.encode({ id = "g", model = NAME, choices = Json.array({ { index = 0, delta = none, finish_reason = reason } }), usage = { prompt_tokens = 10, completion_tokens = 5, total_tokens = 15 } }))
  return "data: " .. first .. "\n\ndata: " .. last .. "\n\ndata: [DONE]\n\n"
end

--- Returns a call of the tool `run` with a program that has lib/window.tl as `Window`.
function Model.runs(code: string): Model.Call
  return { name = "run", input = { code = code, title = "a test" } }
end

--- Returns a call of the tool `run` that runs a line of the shell and prints what it printed.
function Model.sh(line: string): Model.Call
  return Model.runs("print(Window.sh(" .. ("%q"):format(line) .. "))")
end

--- Runs `does` with the variables that make an agent of OpenRouter use the model of the test. `answers` returns what the model says or calls after `said`,
--- the words of the person or the result of a tool, and `role` says which. It can wait, as a slow model does.
--- The answer `fail this request` is an error of the service.
function Model.serves(answers: function(said: string, role: string): string | Model.Call, does: function(env: {string: string}, model: Model))
  local model: Model = { told = {}, messages = 0, tools = "", system = "", images = {}, open = 0 }
  local troubles = assert(Server.serving({ handle = function(request: Server.Request): Server.Reply
    if request.method == "GET" then
      return { status = 200, headers = { ["content-type"] = "application/json" }, body = '{"data":{"endpoints":[{"context_length":200000}]}}' }
    end
    local asked = assert(Json.decode_object(assert(Stream.read_all(request.body))))
    local messages = assert(Json.array_of(asked["messages"]))
    local last = assert(Json.object_of(messages[#messages]))
    local said, role = text_of(last), Json.string_of(last["role"]) or ""
    -- The results of calls at the same time are a message each.
    for at = #messages - 1, 1, -1 do
      local one = assert(Json.object_of(messages[at]))
      if role ~= "tool" or one["role"] ~= "tool" then break end
      said = text_of(one) .. "\n" .. said
    end
    model.told[#model.told + 1], model.messages = said, #messages
    model.tools = assert(Json.encode(asked["tools"]!))
    model.system = assert(Json.encode(messages[1]!))
    model.images = images_of(messages)
    model.open = model.open + 1
    local answer = answers(said, role)
    model.open = model.open - 1
    if answer == "fail this request" then
      return { status = 400, headers = { ["content-type"] = "application/json" }, body = '{"error":{"message":"no"}}' }
    end
    return { status = 200, headers = { ["content-type"] = "text/event-stream" }, body = streamed(answer) }
  end }, function(address: Net.Address)
    does({ OPENROUTER_BASE_URL = "http://127.0.0.1:" .. tostring(address.port) }, model)
  end))
  assert(#troubles == 0, table.concat(troubles, "\n"))
end

--- Runs `does` with a desk where the agent `OpenRouter` runs in the window `+OpenRouter`, with the model of [`Model.serves`].
function Model.run(answers: function(said: string, role: string): string | Model.Call, does: function(desk: Desk, model: Model), options?: Desk.Options)
  Model.serves(answers, function(env, model)
    local none: Desk.Options = {}
    local its = options or none
    Desk.within(function(desk)
      desk:line("home.md", "OpenRouter " .. NAME)
      desk:text("+OpenRouter", "answers here")
      desk:select("home.md", "")
      does(desk, model)
    end, { files = its.files, keys = { "openrouter.ai" }, width = its.width, height = its.height, env = env })
  end)
end

--- Returns the id of the conversation that the window `name` shows.
function Model.talk_of(desk: Desk, name: string): string
  return assert(desk:text(name, "The conversation is /").body:match("The conversation is /%w+/agent/(%w+)"))
end

return Model
