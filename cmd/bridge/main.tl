--- Joins the page https://use.cosmic.as to the Claude Code and the Antigravity of this computer. README.md describes the protocol.
---
---     bin/cosmic cmd/bridge [PORT] [SITE]
---
--- It gives the page at http://localhost:PORT, and starts a process of one of them for each agent that the page asks for. It passes the lines of
--- the process on, and gives it only the lines of the page that cannot give it a tool of this computer.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Cookies = require("cosmic.web.cookies")
local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Hash = require("cosmic.hash")
local Http = require("cosmic.http")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Oauth = require("cosmic.oauth")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Server = require("cosmic.http.server")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")

local PORT <const> = math.tointeger(tonumber(arg[1] or "8100")) or 8100
local SITE <const> = arg[2] or "https://use.cosmic.as"
local ORIGIN <const> = "http://localhost:" .. tostring(PORT)
local COOKIE <const> = "bridge-" .. tostring(PORT)
--- The folder with the hashes of the keys that can sign in, one on each line of `key`, and the empty folder that Claude Code runs in.
local FOLDER <const> = (Env.get("HOME") or ".") .. "/.use-bridge"
local KEY <const>, WORK <const> = FOLDER .. "/key", FOLDER .. "/work"
--- The folder that Antigravity runs in. It holds only the files that describe its agents.
local AGENTS <const> = FOLDER .. "/antigravity"

--- The secret of the app that started this bridge for itself (README.md), or nil. The app then needs no sign-in, and the bridge ends with it.
local APP <const> = Env.get("BRIDGE_SESSION")
-- The agents do not need it.
assert(Env.set("BRIDGE_SESSION", nil))

--- The code with which a new key can sign in. After that, the key needs no code.
local CODE <const> = assert(Oauth.random(16))

--- Claude Code without its own tools and commands. Such a command, for example `/config`, can change the settings of this computer. It would still read a file that a message names as `@/path`, so `Read` is denied too. The server `machine` of MCP is the page: its messages are lines like all others.
local CLAUDE <const>: {string} = { "-p", "--input-format=stream-json", "--output-format=stream-json", "--verbose", "--include-partial-messages",
  "--setting-sources=user", "--tools=", "--disable-slash-commands", "--strict-mcp-config", '--settings={"permissions":{"deny":["Read"]}}', "--allowedTools=mcp__machine__*",
  '--mcp-config={"mcpServers":{"machine":{"type":"sdk","name":"machine"}}}' }
--- The fields of a request for an agent, and the options that they become.
local OPTIONS <const>: {string: string} = { model = "model", effort = "effort", resume = "resume", system = "system-prompt" }

--- The first line for Claude Code: the tools of the server `machine` are at the other end of this pipe.
local INITIALIZE <const> = '{"type":"control_request","request_id":"start","request":{"subtype":"initialize","sdkMcpServers":["machine"]}}'
local INTERRUPT <const> = '{"type":"control_request","request_id":"stop","request":{"subtype":"interrupt"}}'

--- A request of Antigravity for the tools of the page, and what the page answered.
local record Call
  mut answer: string?
end

--- One process of Claude Code or Antigravity.
local record Agent
  process: Child.Handle
  --- The lines that it wrote and the page has not seen, and the number of lines before them.
  lines: mut {string}
  mut before: integer
  mut ended: boolean
  --- The last lines that it wrote to its standard error.
  mut why: string
  --- When the page last asked for its lines.
  mut asked: integer
  --- The secret in the address where Antigravity asks for the tools, or "" for Claude Code.
  secret: string
  --- The requests that wait for the page.
  calls: mut {string: Call}
end

local agents: mut {string: Agent} = {}
local count = 0
local sessions: mut {string: boolean} = {}
--- Tells the requests that wait that an agent wrote a line or ended.
local news: Poll.Notifier? = nil

local function reply(status: integer, body?: string): Server.Reply
  return { status = status, body = body, headers = { ["Content-Type"] = "text/plain; charset=utf-8" } }
end
local function json(value: Json.Value): Server.Reply
  return { status = 200, body = assert(Json.encode(value)), headers = { ["Content-Type"] = "application/json" } }
end

--- Returns the id of a conversation that the page gave, or "" if it is not one. Claude Code would also take the path of a file.
local function conversation(value: Json.Value?): string
  return (Json.string_of(value) or ""):match("^[%x-]+$") or ""
end

--- Returns the words that start Claude Code.
local function claude(options: {string: Json.Value}): ({string}) | (nil, Failure)
  local program, missing = Proc.find("claude")
  if program == nil then return nil, missing end
  local words: mut {string} = { program, table.unpack(CLAUDE) }
  for field, option in pairs(OPTIONS) do
    local value = if field == "resume" then conversation(options[field]) else Json.string_of(options[field]) or "" end
    if value ~= "" then words[#words + 1] = "--" .. option .. "=" .. value end
  end
  return words
end

--- Returns the words that start Antigravity as an agent named `name`. A file describes this agent: it has the system prompt and none of
--- Antigravity's own tools for files, commands and the web.
local function antigravity(options: {string: Json.Value}, name: string): ({string}) | (nil, Failure)
  local program, missing = Proc.find("agy")
  if program == nil then return nil, missing end
  assert(Fs.mkdirs(AGENTS .. "/.agents/agents"))
  assert(Fs.write(AGENTS .. "/.agents/agents/" .. name .. ".md", "---\nname: " .. name ..
      "\ndescription: Has only the tools of the page.\nexcludeDefaultComponents: true\n---\n" .. (Json.string_of(options["system"]) or "")))
  return { program, "acp", "--agent", name }
end

--- Returns the line for Claude Code that a program of the page sent, or nil if it is of another kind. Other lines can start a program on this
--- computer (`mcp_set_servers`) or change the settings.
local function for_claude(line: {string: Json.Value}): string?
  local kind = line["type"]
  if kind == "user" and line["message"] ~= nil then
    return assert(Json.encode({ type = "user", message = line["message"]! }))
  end
  if kind == "control_response" and line["response"] ~= nil then
    return assert(Json.encode({ type = "control_response", response = line["response"]! }))
  end
  if kind == "control_request" and (Json.object_of(line["request"]) or {})["subtype"] == "interrupt" then
    return INTERRUPT
  end
  return nil
end

--- The requests that a program of the page can send to Antigravity.
local METHODS <const>: {string: boolean} = { initialize = true, ["session/new"] = true, ["session/resume"] = true, ["session/set_model"] = true,
  ["session/prompt"] = true, ["session/cancel"] = true }

--- Returns the line for Antigravity that a program of the page sent, or nil if it is of another kind. The page cannot choose the folder or the
--- servers of a conversation, because a server can be a program on this computer. Its words are only text, because other parts can name a file.
local function for_antigravity(agent: Agent, line: {string: Json.Value}): string?
  local out: mut {string: Json.Value} = { jsonrpc = "2.0" }
  for _, name in ipairs({ "id", "method", "params", "result", "error" }) do
    if line[name] ~= nil then out[name] = line[name]! end
  end
  local method = Json.string_of(line["method"])
  if method == nil then
    return if line["result"] ~= nil or line["error"] ~= nil then assert(Json.encode(out)) else nil end
  end
  if METHODS[method] ~= true then return nil end
  local given = Json.object_of(line["params"]) or {}
  if method == "session/new" or method == "session/resume" then
    local params: mut {string: Json.Value} = { cwd = AGENTS,
      mcpServers = Json.array({ { type = "http", name = "machine", url = ORIGIN .. "/tools/" .. agent.secret, headers = Json.array({}) } }) }
    if method == "session/resume" then
      params["sessionId"] = conversation(given["sessionId"])
    end
    out["params"] = params
  elseif method == "session/prompt" then
    local parts: mut {Json.Value} = {}
    for _, part in ipairs(Json.array_of(given["prompt"]) or {}) do
      parts[#parts + 1] = { type = "text", text = Json.string_of((Json.object_of(part) or {})["text"]) or "" }
    end
    out["params"] = { sessionId = conversation(given["sessionId"]), prompt = Json.array(parts) }
  end
  return assert(Json.encode(out))
end

--- Starts an agent, and returns what the page needs to know of it. `options` can hold only the fields of `OPTIONS`, so the page cannot give Claude Code a tool of this computer.
local function start(options: {string: Json.Value}): ({string: Json.Value}) | (nil, Failure)
  for id, agent in pairs(agents) do
    -- The page of this agent has been closed for a long time.
    if Clock.monotonic_ns() - agent.asked > Clock.hours(1) then
      agents[id] = nil
      local _, _ = agent.process:stop()
    end
  end
  count = count + 1
  local id, other = tostring(count), options["program"] == "antigravity"
  local name = "bridge-" .. tostring(PORT) .. "-" .. id
  local words, missing: {string}?, Failure? = nil, nil
  if other then
    words, missing = antigravity(options, name)
  else
    words, missing = claude(options)
  end
  if words == nil then return nil, missing end
  local folder = if other then AGENTS else WORK end
  assert(Fs.mkdirs(folder))
  local process, why = Child.start(words, { cwd = folder, stdin = "stream", stdout = "stream", stderr = "stream", timeout_ns = Child.FOREVER, ends_with_parent = true })
  if process == nil then
    if other then local _, _ = Fs.remove(AGENTS .. "/.agents/agents/" .. name .. ".md") end
    return nil, why
  end
  -- If it has ended, the page learns it with the last lines.
  if not other then local _, _ = assert(process.stdin_stream):write(INITIALIZE .. "\n") end
  local secret = if other then assert(Oauth.random(32)) else "" end
  local agent: Agent = { process = process, lines = {}, before = 0, ended = false, why = "", asked = Clock.monotonic_ns(), secret = secret, calls = {} }
  agents[id] = agent
  local errors = Poll.spawn(function()
    while true do
      local piece, _ = assert(process.stderr_stream):read(4096)
      if piece == nil or piece == false then break end
      -- An app has no terminal, so the page gets the end of it too.
      local _, _ = Fs.stderr:write(piece)
      agent.why = (agent.why .. piece):sub(-2000)
    end
  end)
  Poll.spawn(function()
    for line in Stream.lines(assert(process.stdout_stream), 1 << 30):each() do
      agent.lines[#agent.lines + 1] = line
      assert(news):notify_all()
    end
    local _, _ = process:wait()
    -- A process that the agent started can hold the other end for longer.
    local _, _ = errors:join(Clock.seconds(1))
    agent.ended = true
    if other then local _, _ = Fs.remove(AGENTS .. "/.agents/agents/" .. name .. ".md") end
    assert(news):notify_all()
  end)
  return { id = id, program = if other then "antigravity" else "claude" end }
end

--- The number of requests for tools.
local called = 0

--- Gives the page the request `body` of Antigravity for its tools, and returns what the page answers.
local function call(secret: string, body: string): Server.Reply
  local id: string? = nil
  for one, agent in pairs(agents) do
    if agent.secret ~= "" and Hash.equal(agent.secret, secret) then id = one end
  end
  local agent = agents[id or ""]
  if agent == nil then return reply(404) end
  called = called + 1
  local number = tostring(called)
  local mine: Call = { answer = nil }
  agent.calls[number] = mine
  agent.lines[#agent.lines + 1] = '{"mcp":' .. number .. ',"message":' .. body .. "}"
  assert(news):notify_all()
  while mine.answer == nil and not agent.ended and agents[id or ""] == agent do
    local _, _ = assert(news):wait(Clock.seconds(20))
  end
  agent.calls[number] = nil
  local answer = mine.answer
  if answer == nil then return reply(404) end
  if answer == "" then return reply(202) end
  return { status = 200, body = answer, headers = { ["Content-Type"] = "application/json" } }
end

--- Returns the lines of each agent in `seen` after the number of lines there. If there are none, waits for them, for 20 seconds at most.
local function wait(seen: {string: integer}): Json.Value
  for id, number in pairs(seen) do
    local agent = agents[id]
    if agent ~= nil then
      agent.asked = Clock.monotonic_ns()
      -- The page has these lines, so nothing needs them now.
      while agent.before < number and #agent.lines > 0 do
        table.remove(agent.lines, 1)
        agent.before = agent.before + 1
      end
    end
  end
  local until_ns = Clock.monotonic_ns() + Clock.seconds(20)
  while true do
    local out: mut {string: Json.Value} = {}
    local some = false
    for id in pairs(seen) do
      local agent = agents[id]
      local lines: {string} = if agent ~= nil then agent.lines else {} end
      local ended = agent == nil or agent.ended
      some = some or #lines > 0 or ended
      out[id] = { lines = Json.array(table.move(lines, 1, #lines, 1, {})), ended = ended, why = if agent ~= nil and ended then String.trim(agent.why) else "" end }
    end
    local left = until_ns - Clock.monotonic_ns()
    if some or left <= 0 then return out end
    local _, _ = assert(news):wait(left)
  end
end

--- The answer of [`wait`]. The headers go before it waits, because `Measure` counts the time until they arrive: that is the time of the bridge, and
--- the rest is that of the agent.
local class Lines is Stream.Reader
  seen: {string: integer}
  mut text?: Stream.Reader

  function read(self, max_bytes?: integer): (string | false) | (nil, Failure)
    local text = self.text or Stream.from_string(assert(Json.encode(wait(self.seen))))
    self.text = text
    return text:read(max_bytes)
  end

  function close(self): (true) | (nil, Failure)
    return true
  end
end

--- Signs a page or an app in with `key`, which comes from a passkey (static/sign-in.js) or from the app. The first time, a key needs `CODE`.
local function sign_in(key: string, code: string): Server.Reply
  local hash = Hash.hex_sha256(key)
  local kept, _ = Fs.read(KEY)
  local known = false
  for one in (kept or ""):gmatch("%x+") do
    known = Hash.equal(one, hash) or known
  end
  if not known then
    if not Hash.equal(code, CODE) then return reply(403) end
    assert(Fs.mkdirs(FOLDER))
    assert(Fs.save(KEY, if kept ~= nil then kept .. "\n" .. hash else hash end))
  end
  local session = assert(Oauth.random(32))
  sessions[session] = true
  return { status = 204, headers = { ["Set-Cookie"] = assert(Cookies.format(COOKIE, session, { same_site = "Strict" })) } }
end

--- Returns the file of the site at `target`.
local function site(target: string): Server.Reply
  local got, why = Http.request("GET", SITE .. target, { timeout_ns = Clock.seconds(60), follow = false, max_bytes = 1 << 28 })
  if got == nil then return reply(502, SITE .. " did not answer: " .. tostring(why)) end
  local headers: mut {string: string | {string}} = {}
  for name, value in pairs(got.headers) do
    if not (name == "connection" or name == "content-length" or name == "date" or name == "server" or name == "transfer-encoding") then
      headers[name] = value
    end
  end
  return { status = got.status, body = got.body, headers = headers }
end

local ENDED <const> = "the agent ended. The terminal of the bridge shows why"

local function handle(request: Server.Request): Server.Reply
  local method, path = request.method, request.path
  if request.headers["host"] ~= "localhost:" .. tostring(PORT) then
    return { status = 302, headers = { ["Location"] = ORIGIN .. "/" } }
  end
  local id, number = path:match("^/agents/(%d+)/?(%d*)$")
  local secret = path:match("^/tools/(.+)$")
  -- Antigravity looks here for a sign-in to the tools. There is none.
  if method == "GET" and (secret ~= nil or path:find("^/%.well%-known/oauth") ~= nil) then
    return reply(404)
  end
  if method == "GET" and path ~= "/agents" then return site(request.target) end
  if path ~= "/sign-in" and path ~= "/agents" and id == nil and secret == nil then
    return reply(404)
  end
  local body, unread = Stream.read_all(request.body)
  if body == nil then return reply(400, tostring(unread)) end
  -- Antigravity has no session of the sign-in. It knows the secret that the bridge made for it.
  if secret ~= nil then
    local message = Json.decode_object(body)
    if method ~= "POST" or message == nil then
      return reply(if method ~= "POST" then 405 else 400 end)
    end
    return call(secret, assert(Json.encode(message)))
  end
  local given = Json.decode_object(if body ~= "" and id == nil then body else "{}" end)
  if given == nil then return reply(400, "the body is not a JSON object") end
  if method == "POST" and path == "/sign-in" then
    return sign_in(Json.string_of(given["key"]) or "", Json.string_of(given["code"]) or "")
  end
  -- The browser also sends the cookie for a page of another port of localhost, and says so in this header.
  local from_page = request.headers["sec-fetch-site"] == "same-origin" and sessions[Cookies.parse(request.headers["cookie"])[COOKIE] or ""] == true
  if not from_page and (APP == nil or not Hash.equal(request.headers["authorization"] or "", "Bearer " .. APP)) then
    return reply(401, "Sign in at " .. ORIGIN .. "/sign-in")
  end
  if method == "GET" then
    local seen: mut {string: integer} = {}
    for name, lines in request.query:gmatch("(%d+)=(%d+)") do
      seen[name] = math.tointeger(tonumber(lines)) or 0
    end
    if next(seen) == nil then
      return json({ programs = { claude = Proc.find("claude") ~= nil, antigravity = Proc.find("agy") ~= nil } })
    end
    local lines: Lines = { seen = seen, text = nil, skip = nil }
    return { status = 200, body = lines, headers = { ["Content-Type"] = "application/json" } }
  elseif method == "POST" and id == nil then
    local made, why = start(given)
    if made == nil then return reply(500, tostring(why)) end
    return json(made)
  end
  local agent = agents[id or ""]
  if agent == nil then
    return reply(404, ENDED)
  end
  if number ~= nil and number ~= "" then
    local waiting = agent.calls[number]
    if waiting == nil then return reply(404) end
    waiting.answer = body
    assert(news):notify_all()
  elseif method == "DELETE" then
    agents[id or ""] = nil
    assert(news):notify_all()
    local _, _ = agent.process:stop()
  else
    local sent, _ = Json.decode_object(body)
    local line: string? = nil
    if sent ~= nil then
      line = if agent.secret ~= "" then for_antigravity(agent, sent) else for_claude(sent) end
    end
    if line == nil then return reply(400, "the bridge does not pass on such a line") end
    local ok, _ = assert(agent.process.stdin_stream):write(line .. "\n")
    if ok == nil then
      return reply(404, ENDED)
    end
  end
  return reply(204)
end

--- Waits until the app ends, and then ends the agents. The app writes nothing to the standard input, and holds its other end until it ends or
--- crashes. An agent that no program has asked about for a minute ends before. A page does this itself (static/bridge.js), and keeps those that a saved page
--- asks for again.
local function attend()
  local over = false
  while not over do
    local began = Clock.monotonic_ns()
    over = Poll.readable(0, Clock.seconds(10)) ~= nil
    local slept = Clock.monotonic_ns() - began > Clock.seconds(20)
    for id, agent in pairs(agents) do
      -- The computer slept, and so did the program that asks.
      if slept then agent.asked = Clock.monotonic_ns() end
      if over or Clock.monotonic_ns() - agent.asked > Clock.seconds(60) then
        agents[id] = nil
        local _, _ = agent.process:stop()
      end
    end
    assert(news):notify_all()
  end
end

return function(_: {string}): integer
  local attending: Poll.Task? = nil
  assert(Server.serve({
    listeners = { Net.tcp("127.0.0.1", PORT) },
    limits = { body_bytes = 1 << 30 },
    grace_ns = Clock.seconds(1),
    on_start = function(): (true) | (nil, Failure)
      news = Poll.notifier()
      return true
    end,
    on_ready = function(_: {Net.Address}, _: Net.Server)
      if APP ~= nil then
        attending = Poll.spawn(function()
          attend()
          -- An agent that has not ended after this time is killed as this process exits (`ends_with_parent`).
          assert(Clock.sleep(Clock.seconds(1)))
          Proc.exit(0)
        end)
      end
      print(ORIGIN .. "/sign-in" .. (if Fs.stat(KEY) == nil then "#" .. CODE else "" end) .. "\nFor a new app: " .. CODE .. "\nFor a new passkey: " .. ORIGIN .. "/sign-in#" .. CODE)
    end,
    on_stop = function(_: Net.Server)
      -- A signal ends the bridge while the app is there.
      if attending ~= nil then attending!:kill() end
    end,
    handle = handle,
  }))
  return 0
end
