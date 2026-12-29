--- The node of this page on a tailnet: the page is then one of its machines. It runs beside the machine of the page and not in it, so the keys of the
--- node are out of reach of every program there, and all programs use the one node. tailnet.js starts it and leads connections to it.
---
--- It listens at two ports, which only tailnet.js reaches:
---
--- - `WAYS` takes a connection of a program. The first line names where it goes: `ID tcp HOST PORT`, or `ID tls HOST PORT` for one whose TLS is this
---   program's. ` any` at the end means that a rule for all hosts let the program connect, and not one that names HOST. The answer is a line too:
---   `open`, then the bytes of the connection, `browser` if no part of the tailnet leads to HOST, or `failed WHY`.
--- - `ASKS` takes the requests that a program sends to the socket of tailscaled: those of `cosmic tailscale status`, `whois` and `ping`, and
---   those of the app Tailnet, under `/page`.
---
--- /kept.json holds the state of an earlier page. A line of JSON on the standard output tells the page the state to keep (`keep`) and whether the page
--- is on a tailnet (`on`), or that the connection ID came to its end and was not cut (`whole`).

local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local HostName = require("cosmic.net.host_name")
local Json = require("cosmic.json")
local type Key = require("cosmic.key")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Router = require("cosmic.net.router")
local Server = require("cosmic.http.server")
local Stream = require("cosmic.stream")
local TailKey = require("cosmic.tailnet.key")
local Tailnet = require("cosmic.tailnet")
local Tailscale = require("cosmic.tailscale")
local Tls = require("cosmic.tls")
local type TsNode = require("cosmic.tailscale.node")
local Url = require("cosmic.url")

local type Object = {string: Json.Value}

local WAYS <const>, ASKS <const> = 1, 2
local CONTROL <const> = "https://controlplane.tailscale.com"
--- The time that a connection waits for the node to start, and then for the other machine.
local WAIT <const> = Clock.seconds(20)
--- The time that a request for a change of the state waits at most.
local HOLD <const> = Clock.seconds(25)
--- The time between two tries to join, at first and at most.
local RETRY <const>, RETRY_MOST <const> = Clock.seconds(1), Clock.seconds(60)

--- The state that outlives the page: the keys of the node, which [`cosmic.tailnet`] names, and under `page.` what the person chose.
local class Kept is Tailnet.State
  mut values: mut {string: string}

  function tell(self)
    local out: mut {string: Json.Value} = {}
    for name, value in pairs(self.values) do
      out[name] = value
    end
    assert(Fs.stdout:write(assert(Json.encode({ keep = out, on = self.values["page.on"] == "yes" })) .. "\n"))
  end

  function read(self, name: string): (string | false) | (nil, Failure)
    local value = self.values[name]
    if value == nil then return false end
    return value
  end

  function write(self, name: string, value: string): (true) | (nil, Failure)
    self.values[name] = value
    self:tell()
    return true
  end

  --- Returns the choice `name`, or "".
  function chosen(self, name: string): string
    return self.values["page." .. name] or ""
  end

  function choose(self, choices: {string: string})
    for name, value in pairs(choices) do
      self.values["page." .. name] = value
    end
    self:tell()
  end
end

local kept: Kept = { values = {} }
for name, value in pairs(assert(Json.decode_object(assert(Fs.read("/kept.json"))))) do
  if value is string then kept.values[name] = value end
end

--- The node, from the start of a join until the page leaves the tailnet.
local node: Tailnet.Node? = nil
--- Whether the node has joined, the address where a person approves it, and why the last try failed.
local joined, login, trouble = false, "", ""

local function noted(line: string)
  local _, _ = Fs.stderr:write("tailnet: " .. line .. "\n")
end

--- The state as the node of one join uses it. After the page left, it refuses: control can still answer that node, which must not bring back the keys
--- that the person deleted, or replace those of the next join.
local class Lent is Tailnet.State
  mut over: boolean

  function read(self, name: string): (string | false) | (nil, Failure)
    if self.over then return nil, Failure.new("the page left the tailnet") end
    return kept:read(name)
  end

  function write(self, name: string, value: string): (true) | (nil, Failure)
    if self.over then return nil, Failure.new("the page left the tailnet") end
    return kept:write(name, value)
  end
end

local lent: Lent = { over = true }
--- What joins, while the node has not joined.
local joining: Poll.Task? = nil

--- Returns a node with the person's choices, which keeps its keys in `state`. `auth_key` joins without a person.
local function made(state: Lent, auth_key: string): (Tailnet.Node) | (nil, Failure)
  local control = kept:chosen("control")
  local public: Key.Public? = nil
  if kept:chosen("control_key") ~= "" then
    local read, why = TailKey.parse_public("machine", kept:chosen("control_key"))
    if read == nil then return nil, why end
    public = read
  end
  -- The address of the exit node stays with that machine. Another one could take its name.
  local exit = kept:chosen("exit_address")
  return Tailnet.new({
    hostname = kept:chosen("name"),
    state = state,
    control_url = control,
    control_key = public,
    auth_key = auth_key,
    derp_http = control:find("^http://") ~= nil,
    exit_node = if exit ~= "" then exit else nil end,
    log = noted,
    on_login_url = function(url: string)
      if not state.over then login = url end
    end,
  })
end

local function stop()
  local was, task = node, joining
  node, joining, joined, login, trouble = nil, nil, false, "", ""
  lent.over = true
  if was ~= nil then was:close() end
  -- The node closes no connection on which it still waits for the person's approval.
  if task ~= nil then task:kill() end
end

--- Joins the tailnet, and tries again until that succeeds or the page leaves.
local function join(auth_key: string): (true) | (nil, Failure)
  stop()
  local state: Lent = { over = false }
  local first, why = made(state, auth_key)
  if first == nil then return nil, why end
  node, lent = first, state
  joining = Poll.spawn(function()
    local mine, pause = first, RETRY
    while true do
      local up, lost = mine:up()
      if state.over then return end
      login = ""
      if up ~= nil then
        joining, joined, trouble = nil, true, ""
        -- A later page knows the names of the tailnet by this, before its node has joined.
        kept:choose({ suffix = mine:suffix() })
        return
      end
      trouble = lost.message
      mine:close()
      if Clock.sleep(pause) == nil or state.over then return end
      pause = math.min(pause * 2, RETRY_MOST)
      mine = assert(made(state, auth_key))
      node = mine
    end
  end)
  return true
end

--- Returns the tailnet as a network of the page, while the page is on one.
local function router(): Router
  if kept:chosen("on") ~= "yes" then return Router.new({}) end
  local away = Failure.new(if login ~= "" then "this page waits for your approval on its tailnet: run Tailnet" else "this page has not joined its tailnet yet" .. (if trouble ~= "" then ": " .. trouble else "" end) end)
  return Router.new({ Router.tailnet{ node = if joined then node else nil end, suffix = kept:chosen("suffix"), away = away, exit = kept:chosen("exit") ~= "" } })
end

--- Connects to `host` for a program. Returns `false` if the tailnet does not lead there.
local function reach(scheme: string, host: string, port: integer, any: boolean): (Net.Conn | false) | (nil, Failure)
  local function led(): boolean, boolean
    local way = router():way(host)
    return way.network ~= nil, way.own
  end
  local taken, own = led()
  -- The node knows the names of its tailnet only after it has joined, which can take a moment at the start of a page.
  local deadline = Clock.monotonic_ns() + WAIT
  while taken and node ~= nil and not joined and login == "" and Clock.monotonic_ns() < deadline do
    if Clock.sleep(Clock.ms(50)) == nil then break end
  end
  taken, own = led()
  if not taken then
    -- Such a name is meant for the tailnet, and nobody else should hear it.
    if host:find("[.:]") == nil and not HostName.under(host, "localhost") then
      return nil, Failure.new("no machine of the tailnet is named " .. host)
    end
    return false
  end
  if own and any then
    return nil, Failure.new(host .. " is a machine of the tailnet, which a rule for all hosts does not include")
  end
  local name, up = host, node
  -- The certificate of a machine has its whole name.
  if up ~= nil and joined and host:find("[.:]") == nil and up:lookup(host) ~= nil then
    name = host:lower() .. "." .. up:suffix()
  end
  local conn, why = router():dial(name, port, WAIT)
  if conn == nil then return nil, why end
  if scheme == "tls" then
    -- As a browser, this takes a server without a post-quantum key exchange, and trusts all public roots.
    local secured, refused = conn:start_tls(assert(Tls.client({ classical = true, roots = "mozilla" })), name)
    if secured == nil then
      local _, _ = conn:close()
      return nil, refused
    end
  end
  conn:set_timeout(nil)
  return conn
end

--- Copies what `from` sends to `to`, until one of them ends. Returns whether `from` came to its end, and was not cut.
local function carry(from: Net.Conn, to: Net.Conn): boolean
  local copied, _ = Stream.copy(from, to)
  return copied ~= nil
end

--- Leads one connection of a program to its goal, which `line` names.
local function lead(near: Net.Conn, line: string)
  local id, scheme, host, port, any = line:match("^(%d+) (%l+) (.-) (%d+)( ?%l*)$")
  local number = math.tointeger(tonumber(port or ""))
  if id == nil or scheme == nil or host == nil or host == "" or host:find("[%s%c]") ~= nil or number == nil or number < 1 or number > 65535 then
    local _, _ = near:write("failed this is no address\n")
    return
  end
  local far, why = reach(scheme, host:match("^%[(.*)%]$") or host, number, any == " any")
  if far == nil then
    local _, _ = near:write("failed " .. why.message:gsub("%c", " ") .. "\n")
    return
  elseif far == false then
    local _, _ = near:write("browser\n")
    return
  end
  local open <close> = far
  if near:write("open\n") == nil then return end
  local out = Poll.spawn(function()
    local _ = carry(near, open)
    local _, _ = open:close()
  end)
  -- Without this line, tailnet.js tells the program that the connection was cut.
  if carry(open, near) then assert(Fs.stdout:write('{"whole":' .. id .. "}\n")) end
  local _, _ = near:close()
  local _, _ = open:close()
  local _, _ = out:join()
end

--- Serves one connection of a program. A fault in it ends no other one.
local function serve(from: Net.Conn)
  local near <close> = from
  local line = ""
  while line:sub(-1) ~= "\n" do
    local more = near:read()
    if more == nil or more == false then return end
    line = line .. more
  end
  local fine, why = pcall(lead, near, line:sub(1, -2))
  if not fine then noted(tostring(why)) end
end

local function strings(list: {string}): Json.Value
  local out: mut {Json.Value} = {}
  for i, one in ipairs(list) do
    out[i] = one
  end
  return Json.array(out)
end

--- Returns a machine as tailscaled describes it.
local function described(one: TsNode.Peer): Json.Value
  return { ID = one.id, HostName = one.host_name, DNSName = one.dns_name, OS = one.os, UserID = one.user_id,
    TailscaleIPs = strings(one.addresses), Tags = strings(one.tags), Online = one.online, Active = one.active,
    ExitNode = one.exit_node, ExitNodeOption = one.exit_node_option, Relay = one.relay, CurAddr = one.direct,
    LastSeen = one.last_seen or "", KeyExpiry = one.key_expiry or "", LastHandshake = one.last_handshake or "",
    RxBytes = one.rx_bytes or Json.null, TxBytes = one.tx_bytes or Json.null }
end

--- Returns the status as tailscaled gives it.
local function status(peers: boolean): Object
  local all: mut {string: Json.Value} = {}
  local users: mut {string: Json.Value} = {}
  local up = node
  if up == nil then
    return { Version = "", BackendState = "Stopped", AuthURL = "", TailscaleIPs = strings({}), Self = Json.null, Health = strings({ "this page is not on a tailnet: run Tailnet" }),
      MagicDNSSuffix = "", CurrentTailnet = { Name = "", MagicDNSSuffix = "", MagicDNSEnabled = false }, CertDomains = strings({}), Peer = all, User = users }
  end
  local now = assert(up:status())
  if peers then
    for i, one in ipairs(now.peers) do
      -- In tailscaled this name is the public key of the machine, which the client does not read.
      all[tostring(i)] = described(one)
    end
    for id, one in pairs(now.users) do
      users[tostring(id)] = { ID = one.id, LoginName = one.login_name, DisplayName = one.display_name, ProfilePicURL = one.picture_url or "" }
    end
  end
  local me = now.self
  return { Version = now.version, BackendState = now.backend_state, AuthURL = now.auth_url or "", TailscaleIPs = strings(now.addresses),
    Self = if me ~= nil then described(me) else Json.null end, Health = strings(now.health), MagicDNSSuffix = now.magic_dns_suffix,
    CurrentTailnet = { Name = now.tailnet, MagicDNSSuffix = now.magic_dns_suffix, MagicDNSEnabled = now.magic_dns },
    CertDomains = strings(now.cert_domains), Peer = all, User = users }
end

--- Returns the names of the Services of the tailnet. A Service has a name in the DNS of the tailnet, and is no machine.
local function services(from: Tailnet.Node): {Json.Value}
  local map = from:netmap()
  local dns = if map ~= nil then map.dns else nil end
  local out: mut {Json.Value} = {}
  local seen: mut {string: boolean} = {}
  for _, one in ipairs((if dns ~= nil then Json.array_of(dns["ExtraRecords"]) else nil end) or {}) do
    local name = (Json.string_of((Json.object_of(one) or {})["Name"]) or ""):lower():gsub("%.$", "")
    if name ~= "" and seen[name] ~= true then
      seen[name] = true
      out[#out + 1] = { name = name:match("^[^.]+") or name, address = from:lookup(name) or "" }
    end
  end
  return out
end

--- Returns the state that the app Tailnet shows.
local function shown(): Object
  local out: mut {string: Json.Value} = { on = kept:chosen("on") == "yes", joined = joined, login = login, trouble = trouble, name = kept:chosen("name"),
    control = kept:chosen("control"), exit = kept:chosen("exit"), address = "", health = strings({}), machines = Json.array({}), services = Json.array({}) }
  local up = node
  if up == nil or not joined then return out end
  local now = assert(up:status())
  local me = now.self
  if me ~= nil then out["name"] = me.dns_name:gsub("%.$", "") end
  out["address"] = now.addresses[1] or ""
  out["login"] = now.auth_url or ""
  out["health"] = strings(now.health)
  local machines: mut {Json.Value} = {}
  for i, one in ipairs(now.peers) do
    local user = now.users[one.user_id]
    machines[i] = { name = one.dns_name:match("^[^.]+") or one.host_name, address = one.addresses[1] or "", os = one.os, online = one.online,
      exit = one.exit_node_option, user = if user ~= nil then user.login_name else "" end }
  end
  out["machines"] = Json.array(machines)
  out["services"] = Json.array(services(up))
  return out
end

--- Sets the machine that carries all that is not in the tailnet, or none for "".
local function use_exit(name: string): (true) | (nil, Failure)
  local up = node
  local address = ""
  if name ~= "" then
    if up == nil or not joined then
      return nil, Failure.new("this page is not on a tailnet: run Tailnet join")
    end
    local ok, why = up:use_exit_node(name)
    if ok == nil then return nil, why end
    address = up:lookup(name) or name
    -- The person can name the machine by its address.
    for _, one in ipairs(assert(up:status()).peers) do
      if one.addresses[1] == address then name = one.dns_name:match("^[^.]+") or name end
    end
  elseif up ~= nil then
    local ok, why = up:use_exit_node(nil)
    if ok == nil then return nil, why end
  end
  kept:choose({ exit = name, exit_address = address })
  return true
end

local PAGE <const>: {string: function(ask: Object): (true) | (nil, Failure)} = {
  --- Joins a tailnet. What the request leaves out stays as it was.
  join = function(ask: Object): (true) | (nil, Failure)
    local before = kept:chosen("control")
    local control = Json.string_of(ask["control"]) or (if before ~= "" then before else CONTROL end)
    if before ~= "" and control ~= before and kept.values["node"] ~= nil then
      return nil, Failure.new("this page is a machine of " .. before .. ": run `Tailnet forget` first")
    end
    local name = Json.string_of(ask["name"]) or kept:chosen("name")
    local key = Json.string_of(ask["control_key"]) or (if control == before then kept:chosen("control_key") else "" end)
    if key ~= "" then
      local fine, why = TailKey.parse_public("machine", key)
      if fine == nil then return nil, why end
    end
    kept:choose({ on = "yes", control = control, control_key = key, name = if name ~= "" then name else "cosmic" end })
    return join(Json.string_of(ask["auth_key"]) or "")
  end,
  --- Leaves the tailnet. The next join is the same machine again.
  leave = function(_: Object): (true) | (nil, Failure)
    stop()
    kept:choose({ on = "" })
    return true
  end,
  --- Leaves the tailnet and deletes the keys of this machine.
  forget = function(_: Object): (true) | (nil, Failure)
    stop()
    kept.values = {}
    kept:tell()
    return true
  end,
  exit = function(ask: Object): (true) | (nil, Failure)
    return use_exit(Json.string_of(ask["name"]) or "")
  end,
}

local function text(code: integer, words: string): Server.Reply
  return { status = code, headers = { ["Content-Type"] = "text/plain; charset=utf-8" }, body = words }
end

local function json(value: Json.Value): Server.Reply
  return { status = 200, headers = { ["Content-Type"] = "application/json" }, body = assert(Json.encode(value)) }
end

--- Returns the state as text. If it is `seen`, waits for another one.
local function look(seen: string): string
  local deadline = Clock.monotonic_ns() + HOLD
  while true do
    -- The order of the names in the text is always the same.
    local now = assert(Json.canonical(assert(Json.encode(shown()))))
    if now ~= seen or Clock.monotonic_ns() >= deadline or Clock.sleep(Clock.ms(500)) == nil then
      return now
    end
  end
end

--- The answer of [`look`]. The headers go before it waits, because `Measure` counts the time until they arrive, and the wait says nothing about speed.
local class Look is Stream.Reader
  seen: string
  mut text?: Stream.Reader

  function read(self, max_bytes?: integer): (string | false) | (nil, Failure)
    local answer = self.text or Stream.from_string(look(self.seen))
    self.text = answer
    return answer:read(max_bytes)
  end

  function close(self): (true) | (nil, Failure)
    return true
  end
end

local function answer(asked: Server.Request): Server.Reply
  local what = asked.method .. " " .. asked.path
  local query, unread = Url.decode_query(asked.query)
  if query == nil then return text(400, unread.message) end
  if what == "POST /page/look" then
    local state: Look = { seen = assert(Stream.read_all(asked.body)), text = nil, skip = nil }
    return { status = 200, headers = { ["Content-Type"] = "application/json" }, body = state }
  end
  local does = PAGE[what:match("^POST /page/(%l+)$") or ""]
  if does ~= nil then
    local ask, bad = Json.decode_object(assert(Stream.read_all(asked.body)))
    if ask == nil then return text(400, bad.message) end
    local ok, why = does(ask)
    return if ok ~= nil then json(shown()) else text(409, why.message) end
  elseif what == "GET /localapi/v0/status" then
    return json(status(Url.query_first(query, "peers") ~= "false"))
  end
  local up = node
  if up == nil or not joined then return text(500, "this page is not on a tailnet: run Tailnet") end
  if what == "GET /localapi/v0/whois" then
    local who, why = up:whois(Url.query_first(query, "addr") or "")
    if who == nil then return text(500, why.message) end
    if who == false then return text(404, "no machine has this address") end
    return { status = 200, headers = { ["Content-Type"] = "application/json" }, body = Tailscale.whois_encode(who) }
  elseif what == "POST /localapi/v0/ping" then
    local pong, why = up:ping(Url.query_first(query, "ip") or "", if Url.query_first(query, "type") == "TSMP" then "TSMP" else "disco" end, Clock.seconds(5))
    if pong == nil then return json({ Err = why.message }) end
    return json({ LatencySeconds = pong.latency_ns / 1e9, Endpoint = pong.endpoint or "", DERPRegionCode = pong.derp_region or "" })
  end
  return text(501, "the node of this page answers only status, whois and ping")
end

--- Joins the tailnet if an earlier page was on it, and leads the connections of the programs.
local function begin()
  if kept:chosen("on") == "yes" then assert(join("")) end
  local listener = assert(Net.listen(Net.tcp("127.0.0.1", WAYS), { backlog = 1024 }))
  Poll.spawn(function()
    while true do
      local conn = assert(listener:accept())
      Poll.spawn(function() serve(conn) end)
    end
  end)
  assert(Fs.stdout:write('{"ready":true}\n'))
end

assert(Server.serve{ listeners = { Net.tcp("127.0.0.1", ASKS) }, handle = answer, on_ready = function()
  begin()
end })
