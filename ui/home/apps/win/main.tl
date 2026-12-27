--- `win`: reads and changes the windows, for any program (apps/windows/main.tl has the paths).
---
---     win ls                    each window: its id, its name and its status, such as `working`
---     win cat PATH              what k3f9a/body, +ls/tag or page/tag holds
---     win take PATH             the same, and leaves it empty
---     win write PATH [WORDS]    writes the words, or else the standard input
---     win plumb ADDRESS         shows home.md, home.md:5 or +ls:2,4
---     win run LINE              runs a line of the shell in a window of its own, and does not wait for it
---     win run -i LINE           the same, and prints the id of that window
---     win say NAME WORDS        says that to the program of a window, such as an agent
---     win ask NAME WORDS        the same, and prints what that answers
---     win wait NAME             waits until the program there ends or does not work any more, and prints its status
---     win follow [ID]           each thing that happens in a window, a line of JSON each, or in every one with `page`
---
--- A path with no id, such as `body`, is that of the window that shows this program.

local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("lib.link")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")

local function fail(why: string)
  local _, _ = Fs.stderr:write("win: " .. why .. "\n")
  Proc.exit(1)
end

local verb, path = arg[1] or "", arg[2] or ""
local full = if path:find("/", 1, true) ~= nil then path else Link.own .. "/" .. path end
if verb == "ls" or ((verb == "cat" or verb == "take") and path ~= "") then
  local from = if verb == "take" then Link.take else Link.read end
  local data, why = from(if verb == "ls" then "" else full end)
  if data == nil then fail(tostring(why)) else assert(Fs.stdout:write(data)) end
elseif verb == "write" and path ~= "" then
  local ok, why = Link.write(full, if arg[3] ~= nil then table.concat(arg, " ", 3) else assert(Stream.read_all(Stream.from_fd(0))) end)
  if ok == nil then fail(tostring(why)) end
elseif verb == "plumb" and path ~= "" then
  local ok, why = Link.write(Link.own .. "/ctl", "plumb " .. path)
  if ok == nil then fail(tostring(why)) end
elseif verb == "run" and path ~= "" then
  local says = path == "-i"
  local id, why = Link.run(table.concat(arg, " ", if says then 3 else 2 end))
  if id == nil then
    fail(tostring(why))
  elseif says then
    assert(Fs.stdout:write(id .. "\n"))
  end
elseif (verb == "say" or verb == "ask") and path ~= "" then
  local words = if arg[3] ~= nil then table.concat(arg, " ", 3) else assert(Stream.read_all(Stream.from_fd(0))) end
  if verb == "say" then
    local ok, why = Link.say(path, words)
    if ok == nil then fail(tostring(why)) end
  else
    local text, why = Link.ask(path, words)
    if text == nil then fail(tostring(why)) else assert(Fs.stdout:write(text .. "\n")) end
  end
elseif verb == "wait" and path ~= "" then
  local status, why = Link.wait(path)
  if status == nil then fail(tostring(why)) else assert(Fs.stdout:write(status .. "\n")) end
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
  fail("usage: win ls, win cat PATH, win take PATH, win write PATH [WORDS], win plumb ADDRESS, win run LINE, win say NAME WORDS, win ask NAME WORDS, win wait NAME, win follow [ID]")
end
