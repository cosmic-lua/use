--- The node of this page on a tailnet: the page is then one of its machines. It runs beside the machine of the page and not in it, so the keys of the
--- node are out of reach of every program there, and all programs use the one node. tailnet.js starts it and leads connections to it. In the apps
--- mac/Sources/Host/Tailnet.swift does that, and what is said of the page here is true for an app too.
---
--- It listens at four ports, which only tailnet.js reaches:
---
--- - `WAYS` takes a connection of a program. The first line names where it goes: `ID tcp HOST PORT`, or `ID tls HOST PORT` for one whose TLS is this
---   program's. ` any` at the end means that a rule for all hosts let the program connect, and not one that names HOST. The answer is a line too:
---   `open`, then the bytes of the connection, `browser` if no part of the tailnet leads to HOST, or `failed WHY`.
--- - `FILES` serves the files of `/net/tailnet` over 9P ([`cosmic.tailscale.srv`]), with which programs read and change the state.
--- - `NET` serves the files of [`cosmic.net.srv`], of which boot.tl mounts `/net.alt/tcp`. Once a person binds that to `/net/tcp`, [`Net.dial`] of a program makes its connections by it.
--- - `ASKS` takes the requests that a program sends to the socket of tailscaled: those of `cosmic tailscale status`, `whois` and `ping`.
---
--- The service of the keys (keys.mjs) keeps the state for the next page, and has the auth key of the person. Programs can read neither. Each line of
--- the standard output is a JSON object for the page:
---
--- - `id` and `state`, which is true: the node needs the state of an earlier page. It asks for that first.
--- - `id` and `keep`, the state to keep, with `on`, which tells whether the page is on a tailnet.
--- - `id` and `auth_key`, the URL of the control server whose auth key the node needs.
--- - `whole`, the ID of a connection that came to its end and was not cut.
---
--- A line on the standard input answers the one with the same `id`: `value` is the auth key or the state, if there is one, and `error` tells what failed.

local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Files = require("cosmic.tailscale.srv")
local Fs = require("cosmic.fs")
local HostName = require("cosmic.net.host_name")
local Json = require("cosmic.json")
local type Key = require("cosmic.key")
local Net = require("cosmic.net")
local NetFiles = require("cosmic.net.srv")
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

local WAYS <const>, ASKS <const>, FILES <const>, NET <const> = 1, 2, 3, 4
--- Whether this node can use the network of a computer: an app tells that by the word `computer`. A page has no such network.
local COMPUTER <const> = arg[1] == "computer"
local CONTROL <const> = "https://controlplane.tailscale.com"
--- The time that a connection waits for the node to start, and then for the other machine.
local WAIT <const> = Clock.seconds(20)
--- The time between two tries to join, at first and at most.
local RETRY <const>, RETRY_MOST <const> = Clock.seconds(1), Clock.seconds(60)

--- A question to the page, until what asked has the answer.
local record Question
  --- Wakes what asked.
  bell: Poll.Notifier
  mut answered: boolean
  mut value?: string
  mut error?: string
end

--- The questions without an answer, by `id`.
local questions: mut {integer: Question} = {}
local last = 0

--- Asks the page for `what`, and waits for the value that it gives, or false if there is none.
local function ask(what: mut {string: Json.Value}): (string | false) | (nil, Failure)
  last = last + 1
  local id, mine: integer, Question = last, { bell = Poll.notifier(), answered = false }
  what["id"], questions[id] = id, mine
  local _ <close> = Defer.new(function() questions[id] = nil end)
  assert(Fs.stdout:write(assert(Json.encode(what)) .. "\n"))
  while not mine.answered do
    local woken, why = mine.bell:wait()
    if woken == nil then return nil, why end
  end
  local value, failed = mine.value, mine.error
  if failed ~= nil then return nil, Failure.new(failed) end
  if value == nil then return false end
  return value
end

--- Takes the answers of the page.
local function listen()
  for line in Stream.lines(Stream.from_fd(0, { nonblocking = true }), math.maxinteger):each() do
    local said = assert(Json.decode_object(line))
    local one = questions[Json.integer_of(said["id"]) or 0]
    if one ~= nil then
      one.value, one.error, one.answered = Json.string_of(said["value"]), Json.string_of(said["error"]), true
      one.bell:notify_all()
    end
  end
end

--- The state that outlives the page: the keys of the node, which [`cosmic.tailnet`] names, and under `page.` what the person chose.
local class Kept is Tailnet.State
  mut values: mut {string: string}

  --- Returns true once the page has stored the state.
  function store(self): (true) | (nil, Failure)
    local out: mut {string: Json.Value} = {}
    for name, value in pairs(self.values) do
      out[name] = value
    end
    local stored, why = ask({ keep = out, on = self.values["page.on"] == "yes" })
    if stored == nil then return nil, Failure.within(why, "the state of the node is not stored") end
    return true
  end

  function read(self, name: string): (string | false) | (nil, Failure)
    local value = self.values[name]
    if value == nil then return false end
    return value
  end

  function write(self, name: string, value: string): (true) | (nil, Failure)
    self.values[name] = value
    return self:store()
  end

  --- Returns the choice `name`, or "".
  function chosen(self, name: string): string
    return self.values["page." .. name] or ""
  end

  --- Changes the choices, and leaves it to [`store`] to keep them.
  function set(self, choices: {string: string})
    for name, value in pairs(choices) do
      self.values["page." .. name] = value
    end
  end

  function choose(self, choices: {string: string}): (true) | (nil, Failure)
    self:set(choices)
    return self:store()
  end
end

local kept: Kept = { values = {} }

--- The node, from the start of a join until the page leaves the tailnet.
local node: Tailnet.Node? = nil
--- Whether the node has joined, the address where a person approves it, and why the last try failed.
local joined, login, trouble = false, "", ""
--- Why the stored auth key did not work, or "".
local unkeyed = ""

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

--- Returns a node with the person's choices, which keeps its keys in `state`. `auth_key` joins without a person. If it is nil, the node uses the one that
--- the service of the keys has for the control server, if it must sign in. With "", it uses none.
local function made(state: Lent, auth_key?: string): (Tailnet.Node) | (nil, Failure)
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
    stored_key = if auth_key == nil then function(server: string): (string | false) | (nil, Failure)
      return ask({ auth_key = server })
    end else nil end,
    derp_http = control:find("^http://") ~= nil,
    exit_node = if exit ~= "" then exit else nil end,
    log = function(line: string)
      noted(line)
      if line:find("^the stored auth key ") ~= nil and not state.over then unkeyed = line end
    end,
    on_login_url = function(url: string)
      if not state.over then login = url end
    end,
  })
end

local function stop()
  local was, task = node, joining
  node, joining, joined, login, trouble, unkeyed = nil, nil, false, "", "", ""
  lent.over = true
  if was ~= nil then was:close() end
  -- The node closes no connection on which it still waits for the person's approval.
  if task ~= nil then task:kill() end
end

--- Joins the tailnet, and tries again until that succeeds or the page leaves.
local function join(auth_key?: string): (true) | (nil, Failure)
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
        joining, joined, trouble, unkeyed = nil, true, "", ""
        -- A later page knows the names of the tailnet by this, before its node has joined.
        local stored, unstored = kept:choose({ suffix = mine:suffix() })
        if stored == nil then noted(unstored.message) end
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

--- Waits while the node joins, for a moment, if `host` can be in the tailnet. The node knows the names of its tailnet only after that.
local function joins(host: string)
  if router():way(host).network == nil then return end
  local deadline = Clock.monotonic_ns() + WAIT
  while node ~= nil and not joined and login == "" and Clock.monotonic_ns() < deadline do
    if Clock.sleep(Clock.ms(50)) == nil then break end
  end
end

--- Connects to `host` for a program. Returns `false` if the tailnet does not lead there.
local function reach(scheme: string, host: string, port: integer, any: boolean): (Net.Conn | false) | (nil, Failure)
  local function led(): boolean, boolean
    local way = router():way(host)
    return way.network ~= nil, way.own
  end
  local taken, own = led()
  joins(host)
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

--- The tailnet of the page as the one network of /net. The page can join and leave while programs use the files, so each question goes to the network
--- that is there at that time. In an app, [`NetFiles.tree`] leads what this does not claim to the network of the computer.
local class Present is Router.Network
  --- Returns the network that is there now.
  function now(self): Router.Network?
    return router().networks[1]
  end

  --- In a page it takes each host, because there is no other network, and `dial` tells why a host is not reached.
  function claims(self, host: string): boolean
    if not COMPUTER then return true end
    if self:now() == nil then return false end
    -- A name without a dot is meant for the tailnet, and nobody else should hear it.
    return router():way(host).network ~= nil or host:find("[.:]") == nil
  end

  function lookup(self, host: string): string?
    joins(host)
    -- An address that the node does not reach is none, so that `claims` is asked for the name.
    if COMPUTER and router():way(host).network == nil then return nil end
    local network = self:now()
    return if network ~= nil then network:lookup(host) else nil end
  end

  function carries_rest(self): boolean
    local network = self:now()
    return not COMPUTER or (network ~= nil and network:carries_rest())
  end

  function ranges(self): {string}
    local network = self:now()
    return if network ~= nil then network:ranges() else {} end
  end

  function dial(self, host: string, port: integer, timeout_ns: integer): (Net.Conn) | (nil, Failure)
    if self:now() == nil then
      return nil, Failure.new("a page reaches such an address only by a tailnet: run Tailnet")
    end
    -- The lookup of a name has waited for that, but an address has no lookup.
    if host:find("^[%d.]+$") ~= nil or host:find(":", 1, true) ~= nil then joins(host) end
    if router():way(host).network == nil then
      return nil, Failure.new(if host:find("[.:]") == nil then "no machine of the tailnet is named " .. host
        else "a page reaches the public internet only by https, unless its tailnet has an exit node" end)
    end
    return router():dial(host, port, timeout_ns)
  end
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

--- Returns the state of the page on its tailnet, also while no node has joined.
local function present(): TsNode.Status
  local up, on = node, kept:chosen("on") == "yes"
  local now: TsNode.Status? = nil
  if up ~= nil then now = assert(up:status()) end
  if now ~= nil and joined then return now end
  -- `self` has the name that the person chose, which the next join asks for again.
  local name = kept:chosen("name")
  local me: TsNode.Peer? = if name ~= "" then { id = "", host_name = name, dns_name = "", os = "", user_id = 0, addresses = {}, tags = {}, online = false,
    active = false, exit_node = false, exit_node_option = false, relay = "", direct = "" } else nil end
  return { version = if now ~= nil then now.version else "" end, backend_state = if login ~= "" then "NeedsLogin" elseif on then "Starting" else "Stopped" end,
    auth_url = if login ~= "" then login else nil end, self = me, addresses = {}, tailnet = "", magic_dns_suffix = "", magic_dns = false, cert_domains = {}, peers = {}, users = {},
    health = if not on then { "this page is not on a tailnet: run Tailnet" } elseif trouble ~= "" then { "the last try to join failed, and the page tries again: " .. trouble } elseif unkeyed ~= "" then { unkeyed } else {} end }
end

--- Returns the state as tailscaled gives it.
local function status(peers: boolean): Object
  local now = present()
  local all: mut {string: Json.Value} = {}
  local users: mut {string: Json.Value} = {}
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
local function services(from: Tailnet.Node): {Files.Service}
  local map = from:netmap()
  local dns = if map ~= nil then map.dns else nil end
  local out: mut {Files.Service} = {}
  local seen: mut {string: boolean} = {}
  for _, one in ipairs((if dns ~= nil then Json.array_of(dns["ExtraRecords"]) else nil end) or {}) do
    local name = (Json.string_of((Json.object_of(one) or {})["Name"]) or ""):lower():gsub("%.$", "")
    if name ~= "" and seen[name] ~= true then
      seen[name] = true
      -- As for the machines, a name outside of the suffix is shown whole.
      local first, rest = name:match("^([^.]+)%.(.*)$")
      out[#out + 1] = { name = if first ~= nil and rest == from:suffix() then first else name end, address = from:lookup(name) or "" }
    end
  end
  return out
end

--- Sets the machine that carries all that is not in the tailnet, or none for "".
local function use_exit(name: string): (true) | (nil, Failure)
  local up = node
  local address = ""
  if name ~= "" then
    if up == nil or not joined then
      return nil, Failure.new("this page is not on a tailnet: run Tailnet")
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
  return kept:choose({ exit = name, exit_address = address })
end

--- What the files of /net/tailnet control.
local class Page is Files.Control
  function status(self): (TsNode.Status) | (nil, Failure)
    return present()
  end

  --- Joins a tailnet. What `how` leaves out stays as it was.
  function up(self, how: Files.Up): (true) | (nil, Failure)
    local before = kept:chosen("control")
    local control = how.server or (if before ~= "" then before else CONTROL end)
    if before ~= "" and control ~= before and kept.values["node"] ~= nil then
      return nil, Failure.new("this page is a machine of " .. before .. ": run `Tailnet logout` first")
    end
    local name = how.name or kept:chosen("name")
    local key = how.serverkey or (if control == before then kept:chosen("control_key") else "" end)
    if key ~= "" then
      local fine, why = TailKey.parse_public("machine", key)
      if fine == nil then return nil, why end
    end
    kept:set({ on = "yes", control = control, control_key = key, name = if name ~= "" then name else "cosmic" end,
      keyless = if how.authkey == "" then "yes" else "" end })
    -- No wait comes before the join starts: another command in between could leave, and this would join again.
    local begun, why = join(how.authkey)
    if begun == nil then return nil, why end
    local mine = lent
    local stored, unstored = kept:store()
    if stored == nil then return nil, unstored end
    -- Another command can end this join.
    while not mine.over and not joined and login == "" and trouble == "" do
      local slept, cancelled = Clock.sleep(Clock.ms(50))
      if slept == nil then return nil, cancelled end
    end
    if mine.over then return nil, Failure.new("another command ended this join") end
    if trouble ~= "" then
      return nil, Failure.new("the last try to join failed, and the page tries again: " .. trouble)
    end
    return true
  end

  --- Leaves the tailnet. The next join is the same machine again.
  function down(self): (true) | (nil, Failure)
    stop()
    return kept:choose({ on = "" })
  end

  --- Leaves the tailnet and deletes the keys of this machine.
  function logout(self): (true) | (nil, Failure)
    stop()
    kept.values = {}
    return kept:store()
  end

  function exit(self, name: string): (true) | (nil, Failure)
    return use_exit(name)
  end

  function chosen(self, _: TsNode.Status): string
    return kept:chosen("exit")
  end

  function services(self): {Files.Service}
    local up = node
    return if up ~= nil and joined then services(up) else {} end
  end
end

local function text(code: integer, words: string): Server.Reply
  return { status = code, headers = { ["Content-Type"] = "text/plain; charset=utf-8" }, body = words }
end

local function json(value: Json.Value): Server.Reply
  return { status = 200, headers = { ["Content-Type"] = "application/json" }, body = assert(Json.encode(value)) }
end

local function answer(asked: Server.Request): Server.Reply
  local what = asked.method .. " " .. asked.path
  local query, unread = Url.decode_query(asked.query)
  if query == nil then return text(400, unread.message) end
  if what == "GET /localapi/v0/status" then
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
  Poll.spawn(listen)
  local earlier, unread = ask({ state = true })
  if earlier == nil then error(unread.message) end
  if earlier ~= false then
    for name, value in pairs(assert(Json.decode_object(earlier))) do
      if value is string then kept.values[name] = value end
    end
  end
  if kept:chosen("on") == "yes" then
    assert(join(if kept:chosen("keyless") == "yes" then "" else nil end))
  end
  local listener = assert(Net.listen(Net.tcp("127.0.0.1", WAYS), { backlog = 1024 }))
  Poll.spawn(function()
    while true do
      local conn = assert(listener:accept())
      Poll.spawn(function() serve(conn) end)
    end
  end)
  local page: Page = {}
  local _ = assert(Directory.listen(Net.tcp("127.0.0.1", FILES), Files.tree(page)))
  local tailnet: Present = { name = "the tailnet", asks = false }
  local _ = assert(Directory.listen(Net.tcp("127.0.0.1", NET), NetFiles.tree(Router.new({ tailnet }))))
  assert(Fs.stdout:write('{"ready":true}\n'))
end

assert(Server.serve{ listeners = { Net.tcp("127.0.0.1", ASKS) }, handle = answer, on_ready = function()
  begin()
end })
