--- A shell in a window, as `win` in Acme: run `Shell` in any tag. It starts in the folder of that window.
---
--- The text of the window is a console (apps/windows/main.tl). Enter at the end sends the line to one shell, `cosmic sh`, which runs until `exit`, so
--- folders and variables last. Enter in a line above runs that line again at the end. `Stop` ends the command that runs, and not the shell.
--- The name of the window follows the folder of the shell.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Link = require("lib.link")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Signal = require("cosmic.signal")
local String = require("cosmic.string")
local sys = require("cosmic.sys")

local own = Link.own
local PROMPT <const>, MORE <const> = "$ ", "> "
--- The shell prints this in place of a prompt, with its folder.
local MARK <const>, FOLDER <const> = "\27]7;\\w\7", "\27%]7;([^\7]*)\7"

--- Returns one line for the shell that defines a command for each app. An app whose name begins with a capital letter draws its own window, so it
--- gets one. A word, such as `Map`, needs none, and does the same as in the tag of this window.
local function commands(): string
  local out: mut {string} = { (Env.get("COMMANDS") or ""):gsub("\n", "; ") .. ":" }
  for _, name in ipairs(Own.apps()) do
    if name:find("^%u") ~= nil and not Own.word(name) then
      out[#out + 1] = name .. "() { win run \"$(printf '%q ' " .. name .. " \"$@\")\"; }"
    end
  end
  return table.concat(out, "; ")
end

--- Returns `text` without its colors and other codes of a terminal. The code that clears the screen stays, because the window knows it.
local function plain(text: string): string
  return (text:gsub("\27%[([%d;?]*)([@-~])", function(what: string, kind: string): string
    return if what == "2" and kind == "J" then "\27[2J" else "" end
  end):gsub("\27c", "\27[2J"):gsub("\r\n", "\n"))
end

--- Returns the position after the last whole code and the last whole character of `text`.
local function whole(text: string): integer
  local code = text:find("\27$") or text:find("\27%[[%d;?]*$") or text:find("\27%][^\7\27]*$")
  if code ~= nil and #text - code < 4096 then return code end
  local at = text:find("[\xC0-\xFF][\x80-\xBF]*$")
  if at == nil then return #text + 1 end
  local first = text:byte(at) or 0
  local size = if first >= 0xF0 then 4 elseif first >= 0xE0 then 3 else 2 end
  return if #text - at + 1 < size then at else #text + 1 end
end

local env = Env.all()
-- On a Mac, cosmic starts by way of `/bin/sh`, which drops PS1.
env["MARK"], env["PS1"], env["PS2"], env["TERM"] = MARK, nil, MORE, "dumb"
env["PWD"], env["FROMID"], env["FROM"] = assert(sys.getcwd()), own, nil
local events = assert(Link.follow(own))
--- Whether the last text on the page ends its line. A window that shows an earlier shell already has the line that starts this one.
local before = assert(Link.read(own .. "/body"))
local fresh, resumes = before == "" or String.ends_with(before, "\n"), before ~= ""
assert(Link.write(own .. "/ctl", "stops\nconsole\ncursor"))

--- Writes to the window.
local function says(text: string)
  if text == "" then return end
  fresh = String.ends_with(text, "\n") or String.ends_with(text, "\27[2J")
  assert(Fs.stdout:write(text))
end

--- The folder of the shell, and the one that the name of the window shows. They differ if a name in a tag, which is one word, cannot show it.
local at = env["PWD"] or ""
local shown = at
--- Gives the window the name of the folder `folder`, such as `proj/+Shell`.
local function named(folder: string)
  if folder == at or folder:find("%c") ~= nil then return end
  if folder:find("[%s|]") ~= nil then
    assert(Link.write(own .. "/ctl", "folder " .. folder .. "/"))
    at = folder
    return
  end
  local tag = assert(Link.read(own .. "/tag"))
  local old, rest = tag:match("^%s*([^%s|]+)(.*)$")
  if old == nil or rest == nil then return end
  local names: mut {string: boolean} = {}
  for line in String.lines(assert(Link.read(""))) do
    local id, name = line:match("^(%S+) (%S+)")
    -- A name here is relative to the folder in the name of this window.
    if id ~= nil and id ~= own and name ~= nil then
      names[if name:sub(1, 1) == "/" then name else shown:gsub("/$", "") .. "/" .. name end] = true
    end
  end
  local base = Fs.basename(old)
  local bare, free, count = base:gsub("%d+$", ""), base, 1
  while names[folder:gsub("/$", "") .. "/" .. free] == true do
    count = count + 1
    free = bare .. tostring(count)
  end
  local path = folder:gsub("/$", "") .. "/" .. free
  if String.starts_with(path, Own.HOME .. "/") then path = path:sub(#Own.HOME + 2) end
  assert(Link.write(own .. "/tag", path .. rest))
  assert(Link.write(own .. "/ctl", "folder"))
  at, shown = folder, folder
end

Poll.run(function()
  local guard = assert(Signal.guard())
  local shell = assert(Child.start({ assert(Proc.executable()), "sh", "-i" }, { env = env, stdin = "stream", stdout = "stream", stderr = "stdout", timeout_ns = Child.FOREVER }))
  local input, output = assert(shell.stdin_stream), assert(shell.stdout_stream)
  --- The time of the last line for the shell, and the number of its prompts.
  local sent, prompts = 0, 0
  -- The shell can end while a line goes there.
  local function send(line: string)
    sent = Clock.monotonic_ns()
    local _, _ = input:write(line .. "\n")
  end
  --- Ends the command that runs, as Ctrl+C in a terminal.
  local function stops()
    local _, _ = sys.kill(-shell.pid, sys.SIGINT)
    if Clock.monotonic_ns() - sent > Clock.seconds(1) then return end
    -- The shell ignores the signal while it has not started a new command yet, so the signal comes again.
    local count = prompts
    Poll.spawn(function()
      if Clock.sleep(Clock.ms(300)) ~= nil and prompts == count then
        local _, _ = sys.kill(-shell.pid, sys.SIGINT)
      end
    end)
  end
  --- Ends the shell and what it runs, after the window has closed.
  local function ends()
    local _, _ = sys.kill(-shell.pid, sys.SIGHUP)
    Proc.exit(130)
  end
  Poll.spawn(function()
    if guard:wait() ~= nil then ends() end
  end)
  Poll.spawn(function()
    for event in events do
      if event["kind"] == "stop" then
        stops()
      elseif event["kind"] == "line" then
        local line = Json.string_of(event["text"]) or ""
        -- A line from the text can start with a prompt.
        if String.starts_with(line, PROMPT) or String.starts_with(line, MORE) then
          line = line:sub(#PROMPT + 1)
        end
        if event["typed"] == true then
          fresh = true
        else
          says(line .. "\n")
        end
        send(line)
      end
    end
    ends()
  end)
  send("PS1=$MARK; unset MARK")
  send(commands())
  --- The number of prompts that do not show: the first one, before the definitions of the commands. What comes before it is the shell's own prompt.
  local quiet = 1
  local rest = ""
  while true do
    local data = output:read(65536)
    if data == nil or data == false then break end
    rest = rest .. data
    while true do
      local from, past, folder = rest:find(FOLDER)
      if from == nil or past == nil or folder == nil then break end
      if prompts > 0 then says(plain(rest:sub(1, from - 1))) end
      prompts = prompts + 1
      rest = rest:sub(past + 1)
      if quiet > 0 then
        quiet = quiet - 1
        continue
      end
      named((folder:gsub("^~", Own.HOME)))
      if resumes then
        resumes = false
      else
        says((if fresh then "" else "\n" end) .. PROMPT)
      end
    end
    if prompts == 0 then continue end
    local cut = whole(rest)
    says(plain(rest:sub(1, cut - 1)))
    rest = rest:sub(cut)
  end
  local _, _ = shell:wait()
  -- `exit` closes the window.
  assert(Link.write(own .. "/ctl", "del"))
end)
