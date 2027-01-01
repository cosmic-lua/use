--- The record of faults and ideas as files (lib/bugs.tl).

local Bugs = require("lib.bugs")
local Conversations = require("cosmic.service.conversations")
local Directory = require("cosmic.directory")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Offers = require("cosmic.tailscale.offers")
local Poll = require("cosmic.poll")
local sys = require("cosmic.sys")
local type Tailscale = require("cosmic.tailscale")
local Test = require("cosmic.test")

Test.policy{ loopback = { "127.0.0.1" } }

--- Runs `body` with a folder that has the text `plan.md`, and the folder `b` with the bugs. The bugs of an earlier call for `tmp` are there.
local function served(tmp: string, body: function(string, string))
  Poll.run(function()
    assert(Fs.write(tmp .. "/plan.md", "# Plan\n\nBring two cups.\n"))
    local bugs = assert(Bugs.open(tmp .. "/kept/bugs.db", function(path: string): (string) | (nil, Failure)
      return "/n/dump/2026/1231" .. path
    end))
    local files <close> = assert(Directory.serve(tmp .. "/b", bugs.at))
    body(tmp .. "/b", tmp .. "/plan.md")
    files:close()
    assert(bugs.close())
  end)
end

--- Records the bug `draft`, and returns its id.
local function made(at: string, draft: {string: Json.Value}): string
  local fd = assert(sys.open(at .. "/new", sys.O_RDWR))
  assert(sys.write(fd, assert(Json.encode(draft))))
  local id, why = sys.read(fd, 100)
  assert(sys.close(fd))
  return assert(id, why):match("^(%l%w+)\n$")!
end

local function names(path: string): string
  local all = { table.unpack(assert(Fs.list(path))) }
  table.sort(all)
  return table.concat(all, " ")
end

--- Returns the object in the first line of the file `path`.
local function first(path: string): {string: Json.Value}
  return assert(Json.decode_object(assert(Fs.read(path)):match("^[^\n]*")!))
end

local function refused(path: string, text: string, words: string)
  local ok, why = Fs.append(path, text)
  assert(ok == nil and tostring(why):find(words, 1, true) ~= nil, tostring(why))
end

local function test_a_program_for_other_conversations_works_with_bugs(tmp: string)
  served(tmp, function(at: string) Conversations.check(at, '{"text":"The table is cut off"}') end)
end

local function test_a_bug_keeps_its_texts_and_its_files(tmp: string)
  local id = ""
  local image <const> = "\x89PNG\r\n\0\xff"
  served(tmp, function(at: string, plan: string)
    id = made(at, { text = "Too few cups", by = "+Claude", about = { { path = plan, on = { quote = "two cups" } }, { path = tmp } } })
    assert(names(at .. "/" .. id) == "as bug ctl files said", names(at .. "/" .. id))
    assert(Fs.write(at .. "/" .. id .. "/files/shot.png", "old"))
    assert(Fs.write(at .. "/" .. id .. "/files/shot.png", image))
    assert(Fs.write(at .. "/" .. id .. "/files/wrong.log", "x"))
    assert(Fs.remove(at .. "/" .. id .. "/files/wrong.log"))
    assert(Fs.append(at .. "/" .. id .. "/said", "Three are better.\n"))
    assert(Fs.write(plan, "# Plan\n"))
  end)
  -- The service was started again.
  served(tmp, function(at: string, plan: string)
    local bug = first(at .. "/index")
    assert(bug["id"] == id and bug["state"] == "open" and bug["by"] == "+Claude")
    local about = assert(Json.array_of(bug["about"]))
    local text, folder = assert(Json.object_of(about[1])), assert(Json.object_of(about[2]))
    local on = assert(Json.object_of(text["on"]))
    assert(text["path"] == plan and text["dump"] == "/n/dump/2026/1231" .. plan and on["quote"] == "two cups" and on["line"] == 3)
    assert(#about == 2 and folder["path"] == tmp and folder["on"] == nil)
    local file = assert(Json.object_of(assert(Json.array_of(bug["files"]))[1]))
    assert(file["name"] == "shot.png" and file["size"] == 8)
    assert(Fs.read(at .. "/" .. id .. "/files/shot.png") == image)
    assert(#assert(Json.array_of(bug["said"])) == 2)
    assert(names(at .. "/" .. id .. "/as") == "+Claude")
  end)
end

local function test_a_bug_is_closed_opened_and_deleted(tmp: string)
  served(tmp, function(at: string)
    local id, other = made(at, { text = "one" }), made(at, { text = "two" })
    assert(Fs.write(at .. "/" .. id .. "/files/a.txt", "a"))
    assert(Fs.append(at .. "/" .. id .. "/ctl", "state closed\n"))
    assert(first(at .. "/index")["id"] == other and first(at .. "/archive/index")["id"] == id)
    assert(names(at .. "/archive") == id .. " index" or names(at .. "/archive") == "index " .. id)
    assert(Fs.append(at .. "/" .. id .. "/as/+Claude", "not fixed"))
    assert(Fs.read(at .. "/" .. id .. "/ctl") == "state open\n" and Fs.read(at .. "/archive/index") == "")
    assert(Fs.remove_tree(at .. "/" .. id))
    assert(Fs.stat(at .. "/" .. id) == nil and first(at .. "/index")["id"] == other)
    assert(Fs.remove(at .. "/index") == nil)
  end)
end

local function test_a_wrong_bug_is_refused(tmp: string)
  served(tmp, function(at: string, plan: string)
    refused(at .. "/new", '{"text": " "}', "write what is wrong")
    refused(at .. "/new", '{"text": "a", "colour": "red"}', "colour")
    refused(at .. "/new", '{"text": "a", "about": [{"path": "plan.md"}]}', "the whole path")
    refused(at .. "/new", '{"text": "a", "about": [{"path": "' .. plan .. '", "on": {"quote": "ten cups"}}]}', "ten cups")
    assert(Fs.read(at .. "/index") == "")
    refused(at .. "/" .. made(at, { text = "a" }) .. "/ctl", "closed\n", "state closed")
  end)
end

local function test_event_has_each_change(tmp: string)
  served(tmp, function(at: string)
    local fd = assert(sys.open(at .. "/event", sys.O_RDONLY))
    local id = made(at, { text = "one" })
    assert(Fs.append(at .. "/" .. id .. "/ctl", "state closed\n"))
    assert(Fs.append(at .. "/" .. id .. "/as/+Claude", "no"))
    assert(Fs.write(at .. "/" .. id .. "/files/a.txt", "a"))
    assert(Fs.remove_tree(at .. "/" .. id))
    local ops: mut {string} = {}
    repeat
      local event = assert(Json.decode_object(assert(sys.read(fd, 4096))))
      assert(event["id"] == id)
      ops[#ops + 1] = assert(Json.string_of(event["op"]))
    until ops[#ops] == "del"
    assert(sys.close(fd))
    assert(table.concat(ops, " "):find("^new closed open said file .*del$") ~= nil, table.concat(ops, " "))
  end)
end

--- Another machine of the tailnet mounts the folder at a port, and records a bug about a file that is only there.
local function test_another_machine_records_a_bug(tmp: string)
  Poll.run(function()
    local bugs = assert(Bugs.open(tmp .. "/kept/bugs.db"))
    assert(Fs.mkdirs(tmp .. "/srv"))
    local service <close> = assert(Directory.listen(Net.unix(tmp .. "/srv/bugs"), bugs.at))
    local port = 0
    local offers <close> = Offers.new({
      listen = function(_: integer): ({Net.Acceptor}) | (nil, Failure)
        local one, why = Net.listen(Net.tcp("127.0.0.1", 0))
        if one == nil then return nil, why end
        port = one.address.port or 0
        return { one }
      end,
      whois = function(address: string): (Tailscale.WhoIs | false) | (nil, Failure)
        return { node = { id = 1, stable_id = "nDESK", name = "desk", host_name = "desk", os = "linux", user_id = 1, addresses = { address }, tags = {} },
          user = { id = 1, login_name = "ann@example.com", display_name = "Ann" }, tagged = false, caps = {}, own = false }
      end,
    }, tmp .. "/srv")
    assert(offers:serve("bugs", 5642))
    local at = tmp .. "/far"
    local mount <close> = assert(Directory.mount(at, "tcp://127.0.0.1:" .. tostring(port)))
    local id = made(at, { text = "Too few cups", about = { { path = "/only/there.md", on = { quote = "two cups" } } } })
    assert(Fs.write(at .. "/" .. id .. "/files/shot.png", "image"))
    assert(Fs.append(at .. "/" .. id .. "/said", "still"))
    local bug = first(at .. "/index")
    assert(bug["by"] == "ann@example.com", tostring(bug["by"]))
    local about = assert(Json.object_of(assert(Json.array_of(bug["about"]))[1]))
    local on = assert(Json.object_of(about["on"]))
    assert(on["quote"] == "two cups" and on["offset"] == nil and about["from"] == "ann@example.com")
    for _, one in ipairs(assert(Json.array_of(bug["said"]))) do
      assert(assert(Json.object_of(one))["by"] == "ann@example.com")
    end
    assert(Fs.read(at .. "/" .. id .. "/files/shot.png") == "image")
    mount:close()
    offers:close()
    service:close()
    assert(bugs.close())
  end)
end
