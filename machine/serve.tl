--- Serves the page of a machine, for one in the page and for this one: `cosmic machine/serve.tl [PORT]`.
---
--- http://localhost:8099/ runs a machine in the page. http://localhost:8099/?at=/machine is a client of a machine that runs
--- here, in the directory where this was started, with what `cosmic machine` runs behind a WebSocket: each page has one of its own,
--- which ends with it.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Machine = require("cosmic.machine")
local Mime = require("cosmic.mime")
local Net = require("cosmic.net")
local Proc = require("cosmic.proc")
local Server = require("cosmic.http.server")
local Stream = require("cosmic.stream")
local WebSocket = require("cosmic.http.websocket")

--- The requests that come by a socket, one in each message.
local class Requests is Stream.Reader
  socket: WebSocket.Socket

  function read(self, _max_bytes?: integer): (string | false) | (nil, Failure)
    local message, why = self.socket:receive()
    if message == nil then return nil, why end
    if message.kind == "close" then return false end
    return message.data .. "\n"
  end

  function close(self): (true) | (nil, Failure) return true end
end

--- The events that go out by it: the machine writes a line at a time.
local class Events is Stream.Writer
  socket: WebSocket.Socket

  function write(self, bytes: string): (true) | (nil, Failure) return self.socket:send(bytes) end

  function close(self): (true) | (nil, Failure) return true end

  function abort(self): (true) | (nil, Failure) return true end
end

local HERE <const> = Fs.dirname(arg[0]!)
local made = assert(Fs.mkdtemp("machine-"))
local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(made) end)
local packed = assert(Child.run({ assert(Proc.executable()), "pack", "--page", made }, { stdout = "capture", timeout_ns = Clock.seconds(60) }))
assert(packed.ok, "the page's cosmic was not written")

--- Where each file of the page lies.
local FILES <const>: {string: string} = {
  ["/"] = HERE .. "/index.html", ["/machine.js"] = HERE .. "/machine.js", ["/worker.js"] = HERE .. "/worker.js",
  ["/host.mjs"] = made .. "/host.mjs", ["/core.wasm"] = made .. "/core.wasm", ["/program.db"] = made .. "/program.db",
}

local function handle(request: Server.Request): Server.Reply
  if request.path == "/machine" then
    return WebSocket.accept(request, function(socket: WebSocket.Socket)
      local requests: Requests = { socket = socket, skip = nil }
      local events: Events = { socket = socket }
      -- It fails where the page has gone.
      local _, _ = Machine.serve(requests, events)
    end, { max_message_bytes = 16 << 20 })
  end
  local path = FILES[request.path]
  if path == nil then return { status = 404, body = "" } end
  return { status = 200, headers = { ["Content-Type"] = Mime.of(path), ["Cache-Control"] = "no-store" }, body = assert(Fs.read(path)) }
end

local port = math.tointeger(tonumber(arg[1] or "8099"))
if port == nil then error("serve.tl [PORT]", 0) end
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
