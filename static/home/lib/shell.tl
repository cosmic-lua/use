--- A command that runs in a window, with the window as its terminal, as `win` in Acme: the command reads what the person types below its output, and what
--- other programs add to `body` (guide/acme.md). Without a command it is a shell, `cosmic sh`, which runs until `exit`, so folders and variables last.
---
--- Enter in a line above runs that line again at the end. `Stop` ends the command that runs, and not the shell. The name of the window follows the folder
--- of the shell.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Own = require("lib.own")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Signal = require("cosmic.signal")
local String = require("cosmic.string")
local Win = require("lib.win")
local sys = require("cosmic.sys")

local record Shell
  --- Runs `line` in this window, or a shell if it is empty. It returns when that has ended, with its status.
  run: function(line: string): integer
end

local PROMPT <const>, MORE <const> = "$ ", "> "
--- The shell prints this in place of a prompt, with its folder.
local MARK <const>, FOLDER <const> = "\27]7;\\w\7", "\27%]7;([^\7]*)\7"

--- Returns one line for the shell that defines a command for each app. An app whose name begins with a capital letter draws its own window, so it
--- gets one. A word, such as `Map`, needs none, and does the same as in the tag of this window.
local function commands(): string
  local out: mut {string} = { (Env.get("COMMANDS") or ""):gsub("\n", "; ") .. ":" }
  for _, name in ipairs(Own.apps()) do
    if name:find("^%u") ~= nil and not Own.word(name) then
      out[#out + 1] = name .. "() { printf 'from %s\\nrun %s\\n' $winid \"$(printf '%q ' " .. name .. " \"$@\")\" > /mnt/acme/new/ctl; }"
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

--- The folder of the shell, and the one that the name of the window shows. They differ if a name in a tag, which is one word, cannot show it.
local class Place
  mut at: string
  mut shown: string

  --- Gives the window the name of the folder `folder`, such as `proj/+win`.
  function goes(self, folder: string)
    if folder == self.at or folder:find("%c") ~= nil then return end
    if folder:find("[%s|]") ~= nil then
      Win.does(Win.own, "folder " .. folder .. "/")
      self.at = folder
      return
    end
    local old = ""
    local names: mut {string: boolean} = {}
    for _, one in ipairs(assert(Win.all())) do
      if one.id == Win.own then
        old = one.name
      elseif one.name ~= "" then
        names[Win.path(one.name, Own.HOME)] = true
      end
    end
    if old == "" then return end
    local base, into = Fs.basename(old), folder:gsub("/$", "")
    local bare, free, count = base:gsub("%d+$", ""), base, 1
    while names[into .. "/" .. free] == true do
      count = count + 1
      free = bare .. tostring(count)
    end
    local path = into .. "/" .. free
    if String.starts_with(path, Own.HOME .. "/") then path = path:sub(#Own.HOME + 2) end
    Win.does(Win.own, "name " .. path .. "\nfolder")
    self.at, self.shown = folder, folder
  end
end

function Shell.run(line: string): integer
  local own, asks = Win.own, line == ""
  local env = Env.all()
  -- On a Mac, cosmic starts by way of `/bin/sh`, which drops PS1.
  env["MARK"], env["PS1"], env["PS2"], env["TERM"] = MARK, nil, MORE, "dumb"
  env["PWD"], env["FROMID"], env["FROM"] = assert(sys.getcwd()), own, nil
  local place: Place = { at = env["PWD"] or "", shown = env["PWD"] or "" }
  --- Whether the last text on the page ends its line. A window that shows an earlier shell already has the line that starts this one.
  local before = assert(Win.read(own .. "/body"))
  local fresh, resumes = before == "" or String.ends_with(before, "\n"), before ~= ""
  local status = 1

  --- Writes to the window.
  local function says(text: string)
    if text == "" then return end
    fresh = String.ends_with(text, "\n") or String.ends_with(text, "\27[2J")
    assert(Fs.stdout:write(text))
  end

  Poll.run(function()
    local guard = assert(Signal.guard())
    -- The next line that the person types starts the shell again if it has ended.
    if asks then assert(Win.write(own .. "/consctl", "keepon")) end
    assert(Win.write(own .. "/ctl", "stops\ncursor"))
    -- The person can type ahead from now on.
    local typed, events = assert(Fs.open_read(Win.AT .. "/" .. own .. "/cons")), Win.events()
    local argv = if asks then { assert(Proc.executable()), "sh", "-i" } else { assert(Proc.executable()), "sh", "-c", (env["COMMANDS"] or "") .. line } end
    local shell = assert(Child.start(argv, { env = env, stdin = "stream", stdout = "stream", stderr = "stdout", timeout_ns = Child.FOREVER }))
    local input, output = assert(shell.stdin_stream), assert(shell.stdout_stream)
    --- The time of the last line for the shell, and the number of its prompts.
    local sent, prompts = 0, 0
    -- The shell can end while a line goes there.
    local function send(text: string)
      sent = Clock.monotonic_ns()
      local _, _ = input:write(text)
    end
    --- Ends the command that runs, as Ctrl+C in a terminal.
    local function stops()
      local _, _ = sys.kill(-shell.pid, sys.SIGINT)
      if not asks or Clock.monotonic_ns() - sent > Clock.seconds(1) then return end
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
        elseif event["kind"] == "press" then
          -- The window does what a press does without a program: it can be a line for this shell.
          local _, _ = Win.write(own .. "/event", assert(Json.encode(event)) .. "\n")
        end
      end
      ends()
    end)
    if asks then
      send("PS1=$MARK; unset MARK\n")
      send(commands() .. "\n")
    end
    local reads = Poll.spawn(function()
      while true do
        local text = typed:read(65536)
        if text == nil then return end
        -- The end after a whole text is not the end of the file, and a pipe cannot pass it on.
        if text == false then continue end
        fresh = true
        -- A line from the text above can start with a prompt.
        if asks and (String.starts_with(text, PROMPT) or String.starts_with(text, MORE)) then
          text = text:sub(#PROMPT + 1)
        end
        send(text)
      end
    end)
    --- The number of prompts that do not show: the first one, before the definitions of the commands. What comes before it is the shell's own prompt.
    local quiet = 1
    local rest = ""
    while true do
      local data = output:read(65536)
      if data == nil or data == false then break end
      rest = rest .. data
      while asks do
        local from, past, folder = rest:find(FOLDER)
        if from == nil or past == nil or folder == nil then break end
        if prompts > 0 then says(plain(rest:sub(1, from - 1))) end
        prompts = prompts + 1
        rest = rest:sub(past + 1)
        if quiet > 0 then
          quiet = quiet - 1
          continue
        end
        place:goes((folder:gsub("^~", Own.HOME)))
        if resumes then
          resumes = false
        else
          says((if fresh then "" else "\n" end) .. PROMPT)
        end
      end
      if asks and prompts == 0 then continue end
      local cut = whole(rest)
      says(plain(rest:sub(1, cut - 1)))
      rest = rest:sub(cut)
    end
    -- The output can end inside a letter.
    if not asks then says(plain(rest)) end
    local ended = shell:wait()
    status = if ended ~= nil then Child.shell_status(ended) else 1 end
    reads:cancel()
    -- `exit` closes the window.
    if asks then Win.does(own, "del") end
    Proc.exit(status)
  end)
  return status
end

return Shell
