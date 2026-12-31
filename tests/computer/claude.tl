--- Stands in for Claude Code. It speaks the lines of its version 2.1.358 with `--output-format=stream-json`, without a model. The words `run LINE` call
--- the tool `run` of the machine, `run teal CODE` gives it CODE, `wait` never answers, `recall` tells the words of the conversation, and all other words are repeated. It keeps a
--- conversation in a file of its folder.

local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Oauth = require("cosmic.oauth")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")

local type Object = {string: Json.Value}
local NONE <const>: Object = {}

--- Returns the value of the option `--name=value`, or nil.
local function option(name: string): string?
  local start = "--" .. name .. "="
  for _, word in ipairs(arg) do
    if String.starts_with(word, start) then return word:sub(#start + 1) end
  end
  return nil
end

local function object(value: Json.Value?): Object return Json.object_of(value) or NONE end

local resumed = option("resume")
local session = resumed or (assert(Oauth.random(16)):gsub("[^%x]", "0"))
local file = session .. ".json"
--- The first line of each word of the person, and the id of the last line that the conversation had with it.
local kept: mut {string} = {}
local count = 0
local prompt = ""

local function say(line: mut {string: Json.Value})
  line["session_id"] = session
  assert(Fs.stdout:write(assert(Json.encode(line)) .. "\n"))
end

local function event(what: Object) say({ type = "stream_event", event = what }) end

--- Returns the next line of the input. The program ends with it.
local lines = Stream.lines(Stream.from_fd(0), 1 << 30)
local function heard(): Object
  local text, why = lines:next()
  if text == nil then error(tostring(why)) end
  if text == false then return Proc.exit(0) end
  return assert(Json.decode_object(text))
end

--- Returns the last text of a message of the person. The ones before are words that got no answer, or a conversation with another program.
local function words_of(line: Object): string
  local all = assert(Json.array_of(object(line["message"])["content"]))
  for _, block in ipairs(all) do
    local text = Json.string_of(object(block)["text"]) or ""
    -- The result of a call of the process before this one.
    if object(block)["type"] == "tool_result" then
      local content = object(block)["content"]
      return "result " .. (Json.string_of(content) or Json.string_of(object((Json.array_of(content) or {})[1])["text"]) or "")
    end
    if String.starts_with(text, "<conversation_until_now>") then
      return "told " .. text:gsub("\n", " ")
    end
  end
  local last = object(all[#all])
  if last["type"] == "image" then
    local before = if #all > 1 then Json.string_of(object(all[#all - 1])["text"]) or "" else "" end
    local source = object(last["source"])
    return before .. " with " .. (Json.string_of(source["media_type"]) or "?") .. " of " .. tostring(#(Json.string_of(source["data"]) or "")) .. " base64 signs"
  end
  return Json.string_of(last["text"]) or ""
end

--- The words that came during a call.
local meanwhile: mut {string} = {}

--- Sends a message of MCP to the machine, and returns its result.
local function mcp(method: string, params: Object): Object
  count = count + 1
  local id = "r" .. tostring(count)
  say({ type = "control_request", request_id = id, request = { subtype = "mcp_message", server_name = "machine", message = { jsonrpc = "2.0", id = count, method = method, params = params } } })
  while true do
    local line = heard()
    if line["type"] == "user" then
      local words = words_of(line)
      meanwhile[#meanwhile + 1] = words
    elseif line["type"] == "control_response" and object(line["response"])["request_id"] == id then
      return object(object(object(object(line["response"])["response"])["mcp_response"])["result"])
    end
  end
end

--- Says one message with `block`, whose text or input comes in pieces.
local function message(block: Object, whole: string, stop: string)
  event({ type = "message_start", message = { role = "assistant", model = "claude-played", content = Json.array({}), usage = { input_tokens = 3 } } })
  local calls = block["type"] == "tool_use"
  event({ type = "content_block_start", index = 0, content_block = block })
  for at = 1, #whole, 8 do
    local piece = whole:sub(at, at + 7)
    event({ type = "content_block_delta", index = 0, delta = if calls then { type = "input_json_delta", partial_json = piece } else { type = "text_delta", text = piece } end })
    assert(Clock.sleep(Clock.ms(5)))
  end
  count = count + 1
  say({ type = "assistant", uuid = "u" .. tostring(#kept) .. "." .. tostring(count), message = { role = "assistant", content = Json.array({ if calls then { type = "tool_use", id = block["id"]!, name = block["name"]!, input = Json.decode_object(whole)! } else { type = "text", text = whole } end }) } })
  event({ type = "content_block_stop", index = 0 })
  event({ type = "message_delta", delta = { stop_reason = stop }, usage = { output_tokens = 5 } })
  event({ type = "message_stop" })
end

local function speak(text: string) message({ type = "text", text = "" }, text, "end_turn") end

--- Runs `line` in the machine, and returns what it printed.
local function run(line: string): string
  local own = line:match("^teal (.*)$")
  local id, input = "toolu_" .. tostring(count) .. "_" .. session:sub(1, 6), { code = own or ('print(require("lib.window").sh(' .. Json.quote(line) .. "))") }
  message({ type = "tool_use", id = id, name = "mcp__machine__run", input = NONE }, assert(Json.encode(input)), "tool_use")
  local got = mcp("tools/call", { name = "run", arguments = input, _meta = { ["claudecode/toolUseId"] = id } })
  return Json.string_of(object(assert(Json.array_of(got["content"]))[1])["text"]) or ""
end

--- Answers `words`, and returns why the turn failed, or nil.
local function answer(words: string): string?
  local first = words:match("^[^\n]*") or ""
  if String.starts_with(first, "result ") then
    speak("It printed " .. first:sub(8) .. ".")
    return nil
  end
  kept[#kept + 1] = first
  assert(Fs.write(file, assert(Json.encode(Json.array(kept)))))
  local line = first:match("^run (.*)$")
  if line ~= nil then
    local text = String.trim(run(line))
    local also = ""
    for _, more in ipairs(meanwhile) do
      also = also .. " Also heard: " .. (more:match("^[^\n]*") or "") .. "."
    end
    meanwhile = {}
    speak("It printed " .. text .. "." .. also)
  elseif first == "wait" then
    while true do heard() end
  elseif first == "expired" then
    return "Failed to authenticate: OAuth session expired and could not be refreshed"
  elseif String.starts_with(first, "recall") then
    speak("I know " .. table.concat(kept, ", ") .. ".")
  elseif String.starts_with(first, "who") then
    speak((option("model") or "") .. " with " .. (option("effort") or "") .. ", told " .. (if #prompt > 1000 then "agent.md" else "nothing" end) .. ".")
  elseif String.starts_with(first, "told") then
    speak("I was told: " .. (if first:find("I heard one", 1, true) ~= nil then "all of it" else first end) .. ".")
  else
    speak("You said " .. first .. ".")
  end
  return nil
end

assert(option("tools") == "" and table.concat(arg, "\n"):find("--disable-slash-commands", 1, true) ~= nil, "this Claude Code has tools of the computer")
if resumed ~= nil then
  local text, _ = Fs.read(file)
  if text == nil then
    say({ type = "result", subtype = "error_during_execution", is_error = true, errors = Json.array({ "No conversation found with session ID: " .. session }) })
    Proc.exit(1)
  end
  for _, words in ipairs(assert(Json.decode_array(assert(text)))) do
    local one = assert(Json.string_of(words))
    kept[#kept + 1] = one
  end
end
-- The service of cosmic sends no system prompt.
prompt = Json.string_of(object(heard()["request"])["systemPrompt"]) or ""
mcp("initialize", { protocolVersion = "2025-11-25", capabilities = NONE })
assert(assert(Json.encode(mcp("tools/list", NONE))):find('"name":"run"', 1, true) ~= nil, "the machine has no tool `run`")
while true do
  local words = table.remove(meanwhile, 1) or words_of(heard())
  local why = answer(words)
  if why ~= nil then
    say({ type = "result", subtype = "success", is_error = true, result = why })
  else
    say({ type = "result", subtype = "success", is_error = false, total_cost_usd = 0.25 })
  end
end
