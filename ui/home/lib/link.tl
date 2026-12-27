--- Reads and changes the windows from a program, by the port of windows.tl that `WINDOWS` names.

local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Stream = require("cosmic.stream")
local sys = require("cosmic.sys")

local record Link
  --- The window that shows this program, or "".
  own: string
  read: function(path: string): (string) | (nil, Failure)
  --- Reads a file and leaves it empty, in one step.
  take: function(path: string): (string) | (nil, Failure)
  write: function(path: string, data: string): (true) | (nil, Failure)
  --- Each thing that happens in the window `id`.
  follow: function(id: string): (function(): {string: Json.Value}?) | (nil, Failure)
end

Link.own = Env.get("WINDOWID") or ""

-- An app starts in its own folder, where its modules are, and works in the folder where the person ran it.
local from = Env.get("FROM") or ""
if arg[0] == "main.tl" and from ~= "" then assert(sys.chdir(from)) end

--- Sends one call: what it gave, and the lines that come after.
local function call(what: {string: Json.Value}): (string, Net.Conn, Stream.Lines) | (nil, Failure)
  local port = math.tointeger(tonumber(Env.get("WINDOWS") or ""))
  if port == nil then return nil, Failure.new("no windows here") end
  local conn, why = Net.connect(Net.tcp("127.0.0.1", port))
  if conn == nil then return nil, why end
  local whole: mut {string: Json.Value} = { from = Link.own }
  for name, value in pairs(what) do
    whole[name] = value
  end
  local sent, unsent = conn:write(assert(Json.encode(whole)) .. "\n")
  if sent == nil then return nil, unsent end
  local lines = Stream.lines(conn, 64 << 20)
  local got, bad = Json.decode_object(lines:each()() or "")
  if got == nil then return nil, bad end
  local refused = Json.string_of(got["error"])
  if refused ~= nil then return nil, Failure.new(refused) end
  return Json.string_of(got["data"]) or "", conn, lines
end

function Link.read(path: string): (string) | (nil, Failure)
  local data, conn = call({ read = path })
  if data == nil then return nil, conn end
  local _, _ = conn:close()
  return data
end

function Link.take(path: string): (string) | (nil, Failure)
  local data, conn = call({ read = path, take = true })
  if data == nil then return nil, conn end
  local _, _ = conn:close()
  return data
end

function Link.write(path: string, data: string): (true) | (nil, Failure)
  local done, conn = call({ write = path, data = data })
  if done == nil then return nil, conn end
  local _, _ = conn:close()
  return true
end

function Link.follow(id: string): (function(): {string: Json.Value}?) | (nil, Failure)
  local done, why, lines = call({ follow = id })
  if done == nil then return nil, why end
  local each = lines:each()
  return function(): {string: Json.Value}?
    local line = each()
    if line == nil then return nil end
    local event, _ = Json.decode_object(line)
    return event or {}
  end
end

return Link
