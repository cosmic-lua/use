--- `win`: reads and changes the windows, for any program (windows.tl has the paths).
---
---     win ls                    each window: its id and its name
---     win cat PATH              what 3/body, 3/tag or 3/ctl holds
---     win write PATH [WORDS]    writes the words, or else the standard input
---     win follow [ID]           each thing that happens in a window, a line of JSON each
---
--- A path with no id, such as `body`, is that of the window that shows this program.

local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("link")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")

local function fail(why: string)
  local _, _ = Fs.stderr:write("win: " .. why .. "\n")
  Proc.exit(1)
end

local verb, path = arg[1] or "", arg[2] or ""
local full = if path:find("/", 1, true) ~= nil then path else Link.own .. "/" .. path end
if verb == "ls" or (verb == "cat" and path ~= "") then
  local data, why = Link.read(if verb == "ls" then "" else full end)
  if data == nil then fail(tostring(why)) else assert(Fs.stdout:write(data)) end
elseif verb == "write" and path ~= "" then
  local ok, why = Link.write(full, if arg[3] ~= nil then table.concat(arg, " ", 3) else assert(Stream.read_all(Stream.from_fd(0))) end)
  if ok == nil then fail(tostring(why)) end
elseif verb == "follow" then
  local events, why = Link.follow(if path == "" then Link.own else path end)
  if events == nil then
    fail(tostring(why))
  else
    for event in events do
      assert(Fs.stdout:write(assert(Json.encode(event)) .. "\n"))
    end
  end
else
  fail("usage: win ls, win cat PATH, win write PATH [WORDS], win follow [ID]")
end
