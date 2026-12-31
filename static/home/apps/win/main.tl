--- `win` runs a shell in a window, in the folder of the window where the line runs, and `win LINE` runs a line of the shell there (lib/shell.tl). The
--- command reads what the person types below its output.
---
--- `win` with one of these words reads and changes the windows. apps/windows/main.tl lists the paths.
---
---     win ls                    lists the windows: id, name and state, such as `working`
---     win cat PATH              prints a file, such as k3f9a2xq/body, +ls/tag or page/tag
---     win take PATH             prints a file and empties it
---     win write PATH [WORDS]    writes the words, or the standard input if there are none
---     win write -i PATH WORDS   does the same and prints the id of the window that it opened, such as `win write -i ctl 'open plan.md'`, or of the new column
---     win type NAME WORDS       shows the words after the bar of the tag of a window, as if the person typed them; they do not run
---     win type --slowly NAME WORDS   does the same, letter by letter
---     win plumb ADDRESS         shows home.md, home.md:5 or +ls:2,4
---     win run LINE              runs a line of the shell in its own window, and does not wait
---     win run -i LINE           does the same and prints the id of the window
---     win run --column 3 LINE   does the same, and the window appears in column 3, a number or an id; also with -i
---     win say NAME WORDS        sends words to the program of a window, such as an agent
---     win wait NAME             waits until the program ends or does not work any more, and prints its state
---     win state STATE [N%] [WORDS]   reports the state of this program, such as `win state working 40% Pushing image`
---     win todo STEP...          shows a list of steps in this window, such as `win todo '[x] Read' '[~] Write' '[ ] Test'`, in the place of the last one
---     win follow [ID]           prints each event of a window as a line of JSON; `page` means all windows
---
--- A path without an id, such as `body`, is a file of the window that shows this program.

local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("lib.link")
local Proc = require("cosmic.proc")
local Shell = require("lib.shell")
local State = require("lib.state")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local Todo = require("lib.todo")

local function fail(why: string)
  local _, _ = Fs.stderr:write("win: " .. why .. "\n")
  Proc.exit(1)
end

local STATES <const>: {string: boolean} = { working = true, blocked = true, done = true, error = true, idle = true, clear = true }

local VERBS <const>: {string: boolean} = { ls = true, cat = true, take = true, write = true, type = true, plumb = true, run = true, say = true, wait = true, state = true, todo = true, follow = true }

local verb, path = arg[1] or "", arg[2] or ""
--- Returns the path of a file. A path without an id is a file of the window of this program.
local function file(name: string): string
  return if name:find("/", 1, true) ~= nil then name else Link.own .. "/" .. name end
end

if verb == "ls" or ((verb == "cat" or verb == "take") and path ~= "") then
  local from = if verb == "take" then Link.take else Link.read end
  local data, why = from(if verb == "ls" then "" else file(path) end)
  if data == nil then fail(tostring(why)) else assert(Fs.stdout:write(data)) end
elseif verb == "write" and path ~= "" and (path ~= "-i" or arg[3] ~= nil) then
  local says = path == "-i"
  local at = if says then 3 else 2 end
  local id, why = Link.write(file(arg[at] or ""), if arg[at + 1] ~= nil then table.concat(arg, " ", at + 1) else assert(Stream.read_all(Stream.from_fd(0))) end)
  if id == nil then
    fail(tostring(why))
  elseif says then
    assert(Fs.stdout:write(id .. "\n"))
  end
elseif verb == "type" and path ~= "" and (path ~= "--slowly" or arg[3] ~= nil) then
  local slowly = path == "--slowly"
  local ok, why = Link.type(if slowly then arg[3] or "" else path end, table.concat(arg, " ", if slowly then 4 else 3 end), slowly)
  if ok == nil then fail(tostring(why)) end
elseif verb == "plumb" and path ~= "" then
  local ok, why = Link.write(Link.own .. "/ctl", "plumb " .. path)
  if ok == nil then fail(tostring(why)) end
elseif verb == "run" and path ~= "" then
  local at, says = 2, false
  local column: string? = nil
  while arg[at] == "-i" or arg[at] == "--column" do
    if arg[at] == "-i" then
      says = true
      at = at + 1
    else
      column = arg[at + 1] or ""
      at = at + 2
    end
  end
  local id, why = Link.run(table.concat(arg, " ", at), column)
  if id == nil then
    fail(tostring(why))
  elseif says then
    assert(Fs.stdout:write(id .. "\n"))
  end
elseif verb == "say" and path ~= "" then
  local ok, why = Link.say(path, if arg[3] ~= nil then table.concat(arg, " ", 3) else assert(Stream.read_all(Stream.from_fd(0))) end)
  if ok == nil then fail(tostring(why)) end
elseif verb == "wait" and path ~= "" then
  local status, why = Link.wait(path)
  if status == nil then fail(tostring(why)) else assert(Fs.stdout:write(status .. "\n")) end
elseif verb == "state" and STATES[path] == true then
  local percent = (arg[3] or ""):match("^(%d+)%%$")
  local words = table.concat(arg, " ", if percent ~= nil then 4 else 3 end)
  local more: State.Told = { msg = words, progress = if percent ~= nil then math.tointeger(tonumber(percent)) else nil end }
  if Env.get("REPORTS") == "print" then
    State.tell(path, more)
  else
    -- This works in a pipe too, where a report in the output would not reach the window.
    local ok, why = Link.write(Link.own .. "/state", State.report(path, more))
    if ok == nil then fail(tostring(why)) end
  end
elseif verb == "todo" then
  local block = Todo.block(if arg[2] ~= nil then table.concat(arg, "\n", 2) else assert(Stream.read_all(Stream.from_fd(0))) end)
  if Env.get("REPORTS") == "print" then
    -- An agent runs this line, and reads its output.
    assert(Fs.stdout:write(block .. "\n"))
  else
    local body, _ = Link.read(Link.own .. "/body")
    local change = Todo.change(body or "", block)
    local ok, why = Link.write(Link.own .. "/ctl", if change ~= nil then "view\n" .. change else "view" end)
    if ok ~= nil and change == nil then
      local before = if (body or "") == "" or String.ends_with(body or "", "\n") then "" else "\n" end
      ok, why = Link.write(Link.own .. "/add", before .. "```todo\n" .. block .. "\n```\n")
    end
    if ok == nil then fail(tostring(why)) end
  end
elseif verb == "follow" then
  local events, why = Link.follow(if path == "" then Link.own else path end)
  if events == nil then
    fail(tostring(why))
  else
    for event in events do
      assert(Fs.stdout:write(assert(Json.encode(event)) .. "\n"))
    end
  end
elseif verb == "" or not (VERBS[verb] == true) then
  -- One word is a line, such as `win 'ls | wc'`, and several are the words of one command.
  local words: mut {string} = {}
  for i, word in ipairs(arg) do
    words[i] = "'" .. word:gsub("'", "'\\''") .. "'"
  end
  Proc.exit(Shell.run(if #arg > 1 then table.concat(words, " ") else verb end))
else
  fail("usage: win ls, win cat PATH, win take PATH, win write [-i] PATH [WORDS], win type [--slowly] NAME WORDS, win plumb ADDRESS, win run [-i] [--column N] LINE, win say NAME WORDS, win wait NAME, win state working|blocked|done|error|idle|clear [N%] [WORDS], win todo STEP..., win follow [ID]")
end
