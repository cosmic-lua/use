--- The node of the page's tailnet (static/tailnet.tl) without a browser. The test plays the page, which answers the questions of the node.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" } }, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_TEST_SANDBOX" }, requires = { "env:COSMIC_TEST_SANDBOX" } }

local type Object = {string: Json.Value}

--- A control server that refuses each connection.
local UP <const> = "up server=http://127.0.0.1:9 serverkey=mkey:" .. ("9"):rep(64)

--- Returns a port that is free.
local function free(): string
  local listener <close> = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
  return tostring(listener.address.port)
end

--- Runs the node, and `body` with the path of its files. `answer` gets each state to keep, and returns what the page says of it. `earlier` is the state that an
--- earlier page kept. With `computer` the node is that of an app.
local function with_node(tmp: string, answer: function(keep: Object): string?, body: function(at: string, net: string), earlier?: string, computer?: boolean)
  local port, net = free(), free()
  local source = assert(Fs.read("static/tailnet.tl"))
  local function replaces(from: string, to: string)
    local at, last = source:find(from, 1, true)
    assert(at ~= nil and last ~= nil, from)
    source = source:sub(1, at - 1) .. to .. source:sub(last + 1)
  end
  replaces("= 1, 2, 3, 4\n", "= " .. free() .. ", " .. free() .. ", " .. port .. ", " .. net .. "\n")
  -- The tests wait less for a node that cannot join.
  replaces("WAIT <const> = Clock.seconds(20)", "WAIT <const> = Clock.seconds(2)")
  -- No read blocks in a page. Here a pipe does, unless it is told not to.
  replaces("local lent: Lent =", 'assert(require("cosmic.sys").set_nonblocking(0, true))\nlocal lent: Lent =')
  assert(Fs.write(tmp .. "/node.tl", source))
  Poll.run(function()
    local started = Test.cosmic({ tmp .. "/node.tl", if computer == true then "computer" else "page" end }, { stdin = "stream", stdout = "stream", stderr = "null",
      ends_with_parent = true, timeout_ns = Child.FOREVER,
      env = { PATH = Env.get("PATH") or "", HOME = Env.get("HOME") or "" } })
    local node = assert(Child.start(started.argv, started.options))
    local ready = false
    local page = Poll.spawn(function()
      for line in Stream.lines(assert(node.stdout_stream), 1 << 20):each() do
        local said = assert(Json.decode_object(line))
        if said["ready"] == true then ready = true end
        if said["state"] == true then
          assert(node.stdin_stream!:write(assert(Json.encode({ id = said["id"]!, value = earlier or Json.null })) .. "\n"))
        end
        local keep = Json.object_of(said["keep"])
        if keep ~= nil then
          Poll.spawn(function()
            local why = answer(keep)
            assert(node.stdin_stream!:write(assert(Json.encode({ id = if said["id"] ~= nil then said["id"]! else 0 end, error = why or Json.null })) .. "\n"))
          end)
        end
      end
    end)
    while not ready do assert(Clock.sleep(Clock.ms(10))) end
    do
      local _ <close> = assert(Directory.mount(tmp .. "/net", Net.tcp("127.0.0.1", assert(math.tointeger(tonumber(port))))))
      body(tmp .. "/net", net)
    end
    page:kill()
    assert(node:stop())
  end)
end

local function state(at: string): string, string
  local status = assert(Json.decode_object(assert(Fs.read(at .. "/status"))))
  return Json.string_of(status["state"]) or "", Json.string_of((Json.array_of(status["health"]) or {})[1]) or ""
end

--- The page takes its time to keep the state, and the person leaves meanwhile. No node then goes on to join, and no key comes back.
local function test_to_leave_ends_a_join_that_waits_for_the_page(tmp: string)
  for _, leave in ipairs({ "down", "logout" }) do
    local root = tmp .. "/" .. leave
    assert(Fs.mkdirs(root))
    local kept: mut {Object} = {}
    local slow = true
    with_node(root, function(keep: Object): string?
      kept[#kept + 1] = keep
      if slow then assert(Clock.sleep(Clock.ms(400))) end
      return nil
    end, function(at: string)
      local failed = ""
      local up = Poll.spawn(function()
        local done, why = Fs.write(at .. "/ctl", UP)
        failed = if done == nil then why.message else "" end
      end)
      while #kept == 0 do assert(Clock.sleep(Clock.ms(10))) end
      assert(Fs.write(at .. "/ctl", leave))
      assert(up:join())
      assert(failed:find("another command ended this join", 1, true) ~= nil, failed)
      slow = false
      local count = #kept
      -- A node that still joined would keep its new keys, or tell of its trouble.
      assert(Clock.sleep(Clock.ms(500)))
      assert(#kept == count, tostring(#kept - count) .. " more states")
      assert(state(at) == "Stopped", state(at))
      local last = kept[#kept]!
      assert(if leave == "logout" then next(last) == nil else last["page.on"] == "" end, assert(Json.encode(last)))
    end)
  end
end

--- A state that is not stored is no silent loss: the command fails, and the status tells why.
local function test_a_state_that_is_not_stored(tmp: string)
  with_node(tmp, function(_: Object): string?
    return "the storage is full"
  end, function(at: string)
    local done, why = Fs.write(at .. "/ctl", UP)
    assert(done == nil and why.message:find("the storage is full", 1, true) ~= nil, tostring(why))
    local now, health = state(at)
    while health == "" do
      assert(Clock.sleep(Clock.ms(20)))
      now, health = state(at)
    end
    assert(now == "Starting" and health:find("^the last try to join failed") ~= nil, health)
  end)
end

--- `authkey=` with no key asks for the approval of a person. The next page must know that, until an `up` without it.
local function test_the_choice_of_no_key_is_kept(tmp: string)
  local kept: mut {Object} = {}
  with_node(tmp, function(keep: Object): string?
    kept[#kept + 1] = keep
    return nil
  end, function(at: string)
    for _, case in ipairs({ { " authkey=", "yes" }, { "", "" } }) do
      local first = #kept + 1
      local _, _ = Fs.write(at .. "/ctl", UP .. case[1]!)
      assert(kept[first]!["page.keyless"] == case[2], assert(Json.encode(kept[first]!)))
      assert(Fs.write(at .. "/ctl", "down"))
    end
  end)
end

--- [`Net.dial`] goes to the node by /net, and hears why there is no connection.
local function test_a_dial_by_the_files_of_net(tmp: string)
  with_node(tmp, function(_: Object): string? return nil end, function(at: string, net: string)
    local _ <close> = assert(Directory.mount("/net", Net.tcp("127.0.0.1", assert(math.tointeger(tonumber(net))))))
    --- Returns the failure of a dial, and its time in seconds.
    local function why(host: string): string, number
      local began = Clock.monotonic_ns()
      local conn, lost = Net.dial(host, 80)
      assert(conn == nil, host)
      return lost.message, (Clock.monotonic_ns() - began) / 1e9
    end
    for _, host in ipairs({ "mack", "mack.example.ts.net", "10.1.2.3", "example.com" }) do
      local said = why(host)
      assert(said == host .. ":80: a page reaches such an address only by a tailnet: run Tailnet", said)
    end
    assert(assert(Fs.read("/net/iproute")) == "0.0.0.0/0 the tailnet\n")
    local _, _ = Fs.write(at .. "/ctl", UP)
    -- The node cannot join. Only what can be in the tailnet waits for it, and only once.
    for host, wait in pairs({ ["mack"] = 2, ["100.64.0.9"] = 2, ["10.1.2.3"] = 0, ["example.com"] = 0 }) do
      local said, took = why(host)
      assert(took > wait - 0.5 and took < wait + 1.8, host .. ": " .. tostring(took) .. " s")
      assert(said:find(if wait > 0 then "has not joined its tailnet yet" else "public internet only by https" end, 1, true) ~= nil, said)
    end
    assert(Fs.write(at .. "/ctl", "logout"))
  end)
end

--- In an app, what is not in the tailnet goes by the network of the computer, also while the app is on a tailnet.
local function test_a_dial_by_the_files_of_net_in_an_app(tmp: string)
  with_node(tmp, function(_: Object): string? return nil end, function(at: string, net: string)
    local _ <close> = assert(Directory.mount("/net", Net.tcp("127.0.0.1", assert(math.tointeger(tonumber(net))))))
    --- Returns why a dial failed. The tests have no network, so each does.
    local function why(host: string): string
      local conn, lost = Net.dial(host, 80)
      assert(conn == nil, host)
      return lost.message
    end
    local function outside(host: string)
      local said = why(host)
      assert(said:find("tailnet", 1, true) == nil and said:find("a page", 1, true) == nil, said)
    end
    for _, host in ipairs({ "mack", "no.such.invalid" }) do
      outside(host)
    end
    assert(assert(Fs.read("/net/iproute")) == "0.0.0.0/0 the system's network\n")
    local _, _ = Fs.write(at .. "/ctl", UP)
    outside("no.such.invalid")
    for _, host in ipairs({ "mack", "mack.example.ts.net", "100.64.0.9" }) do
      local began = Clock.monotonic_ns()
      local said = why(host)
      assert(said:find("has not joined its tailnet yet", 1, true) ~= nil, said)
      assert(Clock.monotonic_ns() - began < Clock.ms(3800), host .. " waits twice")
    end
    assert(Fs.write(at .. "/ctl", "logout"))
    outside("mack")
  end, nil, true)
end

--- The node goes on with the state of an earlier page: it tries to join again, by the name that the person chose.
local function test_a_later_page_joins_again(tmp: string)
  local earlier = assert(Json.encode({ ["page.on"] = "yes", ["page.name"] = "desk", ["page.control"] = "http://127.0.0.1:9", ["page.control_key"] = "mkey:" .. ("9"):rep(64) }))
  with_node(tmp, function(_: Object): string? return nil end, function(at: string)
    assert(state(at) == "Starting", state(at))
    local status = assert(Json.decode_object(assert(Fs.read(at .. "/status"))))
    assert(status["name"] == "desk", assert(Json.encode(status)))
  end, earlier)
end
