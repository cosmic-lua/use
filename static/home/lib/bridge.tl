--- Speaks with the bridge, a small server on the person's computer that gives this page and runs other agents there, such as Claude Code
--- (cmd/bridge/README.md in the repository of this page, and /guides/bridge). lib/claude_code.tl and lib/antigravity.tl use it.

local Channel = require("cosmic.channel")
local Clock = require("cosmic.clock")
local Cookies = require("cosmic.web.cookies")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Http = require("cosmic.http")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Speed = require("lib.speed")
local Tools = require("cosmic.agent.tools")

local type Object = {string: Json.Value}

local record Bridge
  --- One conversation, which a program makes and changes.
  record Talk
    --- The id that the agent on the computer gave the conversation, or "" before the first turn.
    mut session: string
    --- Receives a new `session`, so that the program can store it.
    begun: function(session: string)
    --- Receives each message of the conversation, in the form of the Messages API, and the whole name of the model that wrote it.
    mut said: function(role: string, content: Json.Value, model?: string)
    --- Receives what the agent said about a turn at its end, with its cost in USD, or why it failed.
    mut turned: function(line: Json.Value, cost?: number, error?: string)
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
  NEW: string
end

--- The address of the bridge that an app names, or that which the page sends to its own bridge (bridge.js).
local BRIDGE <const> = Env.get("BRIDGE") or "https://bridge.internal"
--- The secret of an app that starts its bridge beside the machine. The bridge can then answer later than the first program asks.
local SECRET <const> = Env.get("BRIDGE_SESSION")
local COMES <const> = SECRET ~= nil
--- Whether the person starts the bridge, and an app without a page connects to it. The person signs in there as in a page.
local JOINS <const> = Env.get("BRIDGE") ~= nil and not COMES
--- The file with the cookie of that sign-in. It is valid until the bridge ends.
local COOKIE <const> = Own.HOME .. "/.bridge"

--- Returns the headers that let a request in: the secret of the app, or what a browser sends for a page.
local function headers(): {string: string}
  if COMES then return { authorization = "Bearer " .. SECRET! } end
  if not JOINS then return {} end
  local cookie, _ = Fs.read(COOKIE)
  return { cookie = cookie or "", ["sec-fetch-site"] = "same-origin" }
end

--- The link at which an app asks the person for its key, a passkey (mac/Sources/Desk/Page.swift).
local SIGN_IN <const> = "[Sign in to the bridge](" .. BRIDGE .. "/sign-in)"
--- The address at which the app also asks for the code that the bridge printed, and can make a new passkey.
Bridge.NEW = BRIDGE .. "/sign-in#new"
local GONE <const> = ". If the passkey of this app is gone, [make a new one](" .. Bridge.NEW .. ")."

--- Signs in for all programs of this machine with `given`: the key of the app, a space, and the code that the bridge printed, or nothing for a key that the
--- bridge knows. Returns false if the bridge does not know the key, and it came without a code.
function Bridge.sign_in(given: string): (boolean) | (nil, Failure)
  local key, code = given:match("^%S*") or "", given:match("^%S* (.*)$") or ""
  local reply, why = Http.request("POST", BRIDGE .. "/sign-in", { timeout_ns = Clock.seconds(20), body = assert(Json.encode({ key = key, code = code })) })
  if reply == nil then return nil, why end
  local cookie = Cookies.parse_set_cookie(reply.headers["set-cookie"] or "")
  if reply.status == 403 then
    if code == "" then return false end
    return nil, Failure.new("this is not the code that it printed last")
  end
  if reply.status ~= 204 or cookie == nil then
    return nil, Failure.new("the bridge answered " .. tostring(reply.status))
  end
  return Fs.save(COOKIE, cookie.name .. "=" .. cookie.value, 0x180)
end

--- Sends a request to the bridge and returns the body of its answer. While the page loads again, no request succeeds, so this tries for 10 seconds.
--- If only the answer was lost, the bridge gets the request twice.
local function sent(method: string, path: string, body?: string): (string) | (nil, Failure)
  local trouble: Failure? = nil
  for _ = 1, 20 do
    -- An agent can be quiet for longer than a request can by default.
    local reply, why = Http.request(method, BRIDGE .. "/agents" .. path, { timeout_ns = Http.FOREVER, low_speed_bytes = 0, headers = headers(), body = body, max_bytes = 1 << 30 })
    if reply ~= nil then
      if reply.status < 300 then return reply.body end
      if JOINS and reply.status == 401 then return nil, Failure.new(SIGN_IN .. " again" .. GONE) end
      return nil, Failure.new(if reply.body ~= "" then reply.body else "the bridge answered " .. tostring(reply.status) end)
    end
    trouble = why
    assert(Clock.sleep(Clock.ms(500)))
  end
  return nil, Failure.new("the bridge does not answer: " .. tostring(trouble))
end

--- Returns what a request does, for `Measure`.
local function named(method: string, path: string): string
  if method == "DELETE" then return "bridge stop" end
  return if path == "" then "bridge start" elseif path:find("^/[^/]+/") ~= nil then "bridge answer" else "bridge send" end
end

--- Sends a request as [`sent`] does, and records how long it takes. Only a `GET` waits for the agent, which says nothing about speed.
function Bridge.ask(method: string, path: string, body?: string): (string) | (nil, Failure)
  if method == "GET" then return sent(method, path, body) end
  local span <close> = Speed.span(named(method, path))
  local answer, why = sent(method, path, body)
  span.failed = answer == nil
  if answer == nil then return nil, why end
  return answer
end

--- How often to ask a bridge that does not answer. Only the first question waits for a bridge that starts.
local patience = if COMES then 40 else 1 end
--- Whether the bridge answered once.
local answered = false
--- Whether the bridge of the person waits for their sign-in.
local shut = false

--- Returns which programs the bridge can start, `claude` and `antigravity`, or nil if no bridge answers or an app has not signed in to it. It asks each time, because a program can come
--- later. With `once`, it asks only one time and waits for 2 seconds at most, also for a bridge that starts.
function Bridge.programs(once?: boolean): {string: boolean}?
  local reply: Http.Reply? = nil
  if once == true then
    reply = Http.request("GET", BRIDGE .. "/agents", { timeout_ns = Clock.seconds(2), headers = headers() })
  end
  if once == true and reply == nil then return nil end
  while reply == nil and patience > 0 do
    reply = Http.request("GET", BRIDGE .. "/agents", { timeout_ns = Clock.seconds(10), headers = headers() })
    patience = patience - 1
    if reply == nil and patience > 0 then assert(Clock.sleep(Clock.ms(500))) end
  end
  patience = 1
  shut = JOINS and reply ~= nil and reply.status == 401
  if shut then return nil end
  if reply == nil or (reply.status ~= 200 and reply.status ~= 401) then return nil end
  answered = true
  -- A bridge that waits for the sign-in answers with 401. The first turn then says where to sign in.
  if reply.status == 401 then return { claude = true, antigravity = true } end
  local said, _ = Json.decode_object(reply.body)
  local programs = if said ~= nil then Json.object_of(said["programs"]) else nil end
  -- Another bridge than cmd/bridge can leave this out, and then has only Claude Code.
  if programs == nil then return { claude = true } end
  return { claude = programs["claude"] == true, antigravity = programs["antigravity"] == true }
end

--- Returns why no bridge can start `program`, whose command is `command`, and what the person can do.
function Bridge.missing(program: string, command: string): string
  local programs = Bridge.programs()
  if programs == nil then
    if shut then
      return SIGN_IN .. ". The first time, this app asks for the code that the bridge printed" .. GONE
    end
    if JOINS then
      return "No bridge answers at " .. BRIDGE .. ". It is a small server that you start in a terminal: `bin/cosmic cmd/bridge` in a copy of cosmic-lua/use, or `python3 bridge.py` from [the guide](https://use.cosmic.as/guides/bridge)."
    end
    if COMES then
      return "The part of this app that starts it does not answer. Start the app again."
    end
    if answered then return "The bridge does not answer any more. Start it again." end
    return "The app for the Mac can start it, and so can a page that comes from a bridge, a small server on your computer. This page cannot."
  end
  if programs[program] == nil then
    return "This bridge cannot start it. Use a newer version of cmd/bridge."
  end
  return "This computer has no program `" .. command .. "` in its PATH. Install it" .. (if COMES then ", and start this app again if that does not help." else "." end)
end

--- The last words of the agents that ended with an error, by id.
local whys: mut {string: string} = {}
--- Returns the failure of the agent `id`, whose program is called `name`, after its process has ended. `unsent` is why a line did not reach it: it
--- says less than the last words of the agent.
function Bridge.ended(id: string, name: string, unsent: Failure?): Failure
  local why = whys[id] or ""
  if why == "" and unsent ~= nil then return unsent end
  return Failure.new(name .. " ended" .. (if why ~= "" then ": " .. why else ". The terminal of the bridge shows why" end))
end

--- Queues the lines of the agent `id` in `lines` until its process ends. One request always waits, so that the page notices if this program ends.
function Bridge.follow(id: string, lines: Channel.Queue<Object>)
  -- A bridge that started again counts from 1 again.
  whys[id] = nil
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
    if came["ended"] == true then
      whys[id] = Json.string_of(came["why"]) or ""
      break
    end
  end
  lines:close()
end

return Bridge
