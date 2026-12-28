--- Joins the page https://use.cosmic.as to the Claude Code of this computer. README.md describes the protocol.
---
---     bin/cosmic cmd/bridge/main.tl [PORT] [SITE]
---
--- It gives the page at http://localhost:PORT, and starts a process of Claude Code for each agent that the page asks for. It passes the lines of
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

local PORT <const> = math.tointeger(tonumber(arg[1] or "8100")) or 8100
local SITE <const> = arg[2] or "https://use.cosmic.as"
local ORIGIN <const> = "http://localhost:" .. tostring(PORT)
local COOKIE <const> = "bridge-" .. tostring(PORT)
--- The folder with the hash of the key of the passkey, and the empty folder that Claude Code runs in.
local FOLDER <const> = (Env.get("HOME") or ".") .. "/.use-bridge"
local KEY <const>, WORK <const> = FOLDER .. "/key", FOLDER .. "/work"

--- The code that lets the first sign-in choose the passkey.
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

--- One process of Claude Code.
local record Agent
  process: Child.Handle
  --- The lines that it wrote and the page has not seen, and the number of lines before them.
  lines: mut {string}
  mut before: integer
  mut ended: boolean
  --- When the page last asked for its lines.
  mut asked: integer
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

--- Returns the line for Claude Code that a program of the page sent as `text`, or nil if it is of another kind. Other lines can start a program on
--- this computer (`mcp_set_servers`) or change the settings.
local function allowed(text: string): string?
  local line = Json.decode_object(text)
  if line == nil then return nil end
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

--- Starts an agent. `options` can hold only the fields of `OPTIONS`, so the page cannot give Claude Code a tool of this computer.
local function start(options: {string: Json.Value}): (string) | (nil, Failure)
  for id, agent in pairs(agents) do
    -- The page of this agent has been closed for a long time.
    if Clock.monotonic_ns() - agent.asked > Clock.hours(1) then
      agents[id] = nil
      local _, _ = agent.process:stop()
    end
  end
  local claude, missing = Proc.find("claude")
  if claude == nil then return nil, missing end
  local words: mut {string} = { claude, table.unpack(CLAUDE) }
  for field, option in pairs(OPTIONS) do
    local value = Json.string_of(options[field]) or ""
    -- It would also take the path of a file with a conversation.
    if field == "resume" and value:find("^[%x-]+$") == nil then value = "" end
    if value ~= "" then words[#words + 1] = "--" .. option .. "=" .. value end
  end
  assert(Fs.mkdirs(WORK))
  local process, why = Child.start(words, { cwd = WORK, stdin = "stream", stdout = "stream", timeout_ns = Child.FOREVER, ends_with_parent = true })
  if process == nil then return nil, why end
  -- If it has ended, the page learns it with the last lines.
  local _, _ = assert(process.stdin_stream):write(INITIALIZE .. "\n")
  count = count + 1
  local agent: Agent = { process = process, lines = {}, before = 0, ended = false, asked = Clock.monotonic_ns() }
  agents[tostring(count)] = agent
  Poll.spawn(function()
    for line in Stream.lines(assert(process.stdout_stream), 1 << 30):each() do
      agent.lines[#agent.lines + 1] = line
      assert(news):notify_all()
    end
    local _, _ = process:wait()
    agent.ended = true
    assert(news):notify_all()
  end)
  return tostring(count)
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
    local some = next(seen) == nil
    for id in pairs(seen) do
      local agent = agents[id]
      local lines: {string} = if agent ~= nil then agent.lines else {} end
      local ended = agent == nil or agent.ended
      some = some or #lines > 0 or ended
      out[id] = { lines = Json.array(table.move(lines, 1, #lines, 1, {})), ended = ended }
    end
    local left = until_ns - Clock.monotonic_ns()
    if some or left <= 0 then return out end
    local _, _ = assert(news):wait(left)
  end
end

--- Signs the page in with `key`, which comes from the passkey (static/sign-in.js). The first key needs `CODE`, and is then the only one.
local function sign_in(key: string, code: string): Server.Reply
  local hash = Hash.hex_sha256(key)
  if Fs.stat(KEY) == nil and Hash.equal(code, CODE) then
    assert(Fs.mkdirs(FOLDER))
    assert(Fs.write(KEY, hash))
  end
  local known, _ = Fs.read(KEY)
  if known == nil or not Hash.equal(known, hash) then return reply(403) end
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

local function handle(request: Server.Request): Server.Reply
  local method, path = request.method, request.path
  if request.headers["host"] ~= "localhost:" .. tostring(PORT) then
    return { status = 302, headers = { ["Location"] = ORIGIN .. "/" } }
  end
  local id = path:match("^/agents/(%d+)$")
  if method == "GET" and path ~= "/agents" then return site(request.target) end
  if path ~= "/sign-in" and path ~= "/agents" and id == nil then return reply(404) end
  local body, unread = Stream.read_all(request.body)
  if body == nil then return reply(400, tostring(unread)) end
  local given = Json.decode_object(if body ~= "" and id == nil then body else "{}" end)
  if given == nil then return reply(400, "the body is not a JSON object") end
  if method == "POST" and path == "/sign-in" then
    return sign_in(Json.string_of(given["key"]) or "", Json.string_of(given["code"]) or "")
  end
  -- The browser also sends the cookie for a page of another port of localhost, and says so in this header.
  if request.headers["sec-fetch-site"] ~= "same-origin" or sessions[Cookies.parse(request.headers["cookie"])[COOKIE] or ""] ~= true then
    return reply(401, "Sign in at " .. ORIGIN .. "/sign-in")
  end
  if method == "GET" then
    local seen: mut {string: integer} = {}
    for name, number in request.query:gmatch("(%d+)=(%d+)") do
      seen[name] = math.tointeger(tonumber(number)) or 0
    end
    return json(wait(seen))
  elseif method == "POST" and id == nil then
    local made, why = start(given)
    if made == nil then return reply(500, tostring(why)) end
    return json({ id = made })
  end
  local agent = agents[id or ""]
  if agent == nil then
    return reply(404, "Claude Code ended. The terminal of the bridge shows why")
  end
  if method == "DELETE" then
    agents[id or ""] = nil
    local _, _ = agent.process:stop()
  else
    local line = allowed(body)
    if line == nil then return reply(400, "the bridge does not pass on such a line") end
    local ok, _ = assert(agent.process.stdin_stream):write(line .. "\n")
    if ok == nil then
      return reply(404, "Claude Code ended. The terminal of the bridge shows why")
    end
  end
  return reply(204)
end

return function(_: {string}): integer
  assert(Server.serve({
    listeners = { Net.tcp("127.0.0.1", PORT) },
    limits = { body_bytes = 1 << 30 },
    grace_ns = Clock.seconds(1),
    on_start = function(): (true) | (nil, Failure)
      news = Poll.notifier()
      return true
    end,
    on_ready = function(_: {Net.Address}, _: Net.Server)
      print(ORIGIN .. "/sign-in" .. (if Fs.stat(KEY) == nil then "#" .. CODE else "" end))
    end,
    handle = handle,
  }))
  return 0
end
