--- Serves the page of a machine, for one in the page and for this one: `cosmic machine/serve.tl [PORT [DISK]]`.
---
--- http://localhost:8099/ runs a machine in the page. http://localhost:8099/?at=/machine is a client of a machine that runs
--- here, `cosmic machine DISK` behind a WebSocket. Each page has one of its own, which ends with it, and all have the files of DISK
--- (machine.db).

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Fs = require("cosmic.fs")
local Mime = require("cosmic.mime")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Server = require("cosmic.http.server")
local Stream = require("cosmic.stream")
local WebSocket = require("cosmic.http.websocket")

--- Between a page and a machine of its own, on the disk `file`: a request is a message of the page, an event a line of the machine.
local function join(socket: WebSocket.Socket, file: string)
  local machine <close> = assert(Child.start({ assert(Proc.executable()), "machine", file }, { stdin = "stream", stdout = "stream", timeout_ns = Child.FOREVER }))
  local requests, events = assert(machine.stdin_stream), Stream.lines(assert(machine.stdout_stream), math.maxinteger)
  local telling = Poll.spawn(function()
    for line in events:each() do
      if socket:send(line) == nil then return end
    end
  end)
  while true do
    local message = socket:receive()
    if message == nil or message.kind == "close" or requests:write(message.data .. "\n") == nil then
      break
    end
  end
  -- The page has gone: the machine ends as its requests do.
  local _, _ = requests:close()
  local _, _ = machine:wait()
  telling:cancel()
end

local HERE <const> = Fs.dirname(arg[0]!)
local made = assert(Fs.mkdtemp("machine-"))
local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(made) end)
local packed = assert(Child.run({ assert(Proc.executable()), "pack", "--page", made }, { stdout = "capture", timeout_ns = Clock.seconds(60) }))
assert(packed.ok, "the page's cosmic was not written")

--- Where each file of the page lies.
local FILES <const>: {string: string} = {
  ["/"] = HERE .. "/index.html", ["/machine.js"] = HERE .. "/machine.js", ["/worker.js"] = HERE .. "/worker.js",
  ["/host.mjs"] = made .. "/host.mjs", ["/worker_http.mjs"] = made .. "/worker_http.mjs",
}

local disk <const> = arg[2] or "machine.db"

local function handle(request: Server.Request): Server.Reply
  if request.path == "/machine" then
    return WebSocket.accept(request, function(socket: WebSocket.Socket) join(socket, disk) end, { max_message_bytes = 16 << 20 })
  end
  -- The parts of cosmic, as `cosmic pack --page` laid them out.
  local part = request.path:match("^/cosmic/([%w/]+%.%w+)$")
  local path = if part ~= nil then made .. "/" .. part else FILES[request.path] end
  if path == nil or not Fs.status(path)!.exists then return { status = 404, body = "" } end
  return { status = 200, headers = { ["Content-Type"] = Mime.of(path), ["Cache-Control"] = "no-store",
    -- They keep the page apart from others, without which it has no memory that workers share: each program runs in one.
    ["Cross-Origin-Opener-Policy"] = "same-origin", ["Cross-Origin-Embedder-Policy"] = "require-corp" }, body = assert(Fs.read(path)) }
end

local port = math.tointeger(tonumber(arg[1] or "8099"))
if port == nil then error("serve.tl [PORT [DISK]]", 0) end
assert(Server.serve({
  listeners = { Net.tcp("127.0.0.1", port) },
  grace_ns = 0,
  handle = handle,
  on_ready = function(addresses: {Net.Address})
    local at = addresses[1]!.port!
    print(("a machine in the page: http://localhost:%d/, this one: http://localhost:%d/?at=/machine"):format(at, at))
  end,
  on_error = print,
}))
