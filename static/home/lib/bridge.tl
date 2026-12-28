--- Speaks with the bridge, a small server on the person's computer that gives this page and runs other agents there, such as Claude Code
--- (cmd/bridge/README.md in the repository of this page, and /guides/bridge). lib/claude_code.tl and lib/antigravity.tl use it.

local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Http = require("cosmic.http")
local Json = require("cosmic.json")
local Tools = require("cosmic.agent.tools")

local type Object = {string: Json.Value}

local record Bridge
  --- One conversation, which a program makes and changes.
  record Talk
    --- The id that the agent on the computer gave the conversation, or "" before the first turn.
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

--- The address of the bridge that the app around this machine started, or that which the page sends to its own bridge (bridge.js).
local BRIDGE <const> = (Env.get("BRIDGE") or "https://bridge.internal") .. "/agents"
--- The secret of the app. A page has a cookie in its place.
local HEADERS <const>: {string: string} = { authorization = "Bearer " .. (Env.get("BRIDGE_SESSION") or "") }

--- Sends a request to the bridge and returns the body of its answer. While the page loads again, no request succeeds, so this tries for 10 seconds.
--- If only the answer was lost, the bridge gets the request twice.
function Bridge.ask(method: string, path: string, body?: string): (string) | (nil, Failure)
  local trouble: Failure? = nil
  for _ = 1, 20 do
    local reply, why = Http.request(method, BRIDGE .. path, { timeout_ns = Http.FOREVER, headers = HEADERS, body = body, max_bytes = 1 << 30 })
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
function Bridge.here(): boolean
  if not found then
    local reply, _ = Http.request("GET", BRIDGE, { timeout_ns = Clock.seconds(10), headers = HEADERS })
    -- A bridge that waits for the sign-in answers with 401.
    found = reply ~= nil and (reply.status == 200 or reply.status == 401)
  end
  return found
end

--- Queues the lines of the agent `id` in `lines` until its process ends. One request always waits, so that the page notices if this program ends.
function Bridge.follow(id: string, lines: Channel.Queue<Object>)
  local seen = 0
  while not lines:closed() do
    local text, _ = Bridge.ask("GET", "?" .. id .. "=" .. tostring(seen))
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

return Bridge
