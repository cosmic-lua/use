--- `win`: reads and changes the windows, for any program (windows.tl has the paths).
---
---     win ls                    each window: its id and its name
---     win cat PATH              what 3/body, 3/tag or 3/ctl holds
---     win write PATH [WORDS]    writes the words, or else the standard input
---     win follow [ID]           each thing that happens in a window, a line of JSON each
---
--- A path with no id, such as `body`, is that of the window that shows this program.

local Fs = require("cosmic.fs")
local Env = require("cosmic.env")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")

local function fail(why: string)
  local _, _ = Fs.stderr:write("win: " .. why .. "\n")
  Proc.exit(1)
end

local own = Env.get("WINDOWID") or ""
local port = math.tointeger(tonumber(Env.get("WINDOWS") or ""))
local verb, path = arg[1] or "", arg[2] or ""
local ask: {string: Json.Value}? = nil
if verb == "ls" then
  ask = { read = "" }
elseif verb == "follow" then
  ask = { follow = if path == "" then own else path end }
elseif (verb == "cat" or verb == "write") and path ~= "" then
  local full = if path:find("/", 1, true) ~= nil then path else own .. "/" .. path end
  ask = if verb == "cat" then { read = full }
    else { write = full, data = if arg[3] ~= nil then table.concat(arg, " ", 3) else assert(Stream.read_all(Stream.from_fd(0))) end } end
end
if ask == nil then
  fail("usage: win ls, win cat PATH, win write PATH [WORDS], win follow [ID]")
elseif port == nil then
  fail("no windows here")
else
  local conn = assert(Net.connect(Net.tcp("127.0.0.1", port)))
  assert(conn:write(assert(Json.encode(ask)) .. "\n"))
  for line in Stream.lines(conn, 64 << 20):each() do
    if ask["follow"] ~= nil and line:find('^{"data"') == nil and line:find('^{"error"') == nil then
      assert(Fs.stdout:write(line .. "\n"))
    else
      local got = assert(Json.decode_object(line))
      local why = Json.string_of(got["error"])
      if why ~= nil then fail(why) end
      assert(Fs.stdout:write(Json.string_of(got["data"]) or ""))
      if ask["follow"] == nil then break end
    end
  end
end
