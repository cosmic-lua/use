--- Runs a command in a window, with the file `cons` of the window (lib/acme.tl) as its input and its output: `Cons` alone runs the shell, and
--- `Cons LINE` runs a line of it. The command reads what the person types below its output, and what other programs append to `body`.
---
--- `Stop` in the tag ends the command.

local Child = require("cosmic.child")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")

local cons = "/mnt/acme/" .. (Env.get("winid") or "") .. "/cons"
local env = Env.all()
env["PS1"], env["TERM"] = "$ ", "dumb"

Poll.run(function()
  local line = table.concat(arg, " ")
  -- The person can type ahead from now on.
  local typed = assert(Fs.open_read(cons))
  local says = assert(Fs.open_write(cons))
  local child = assert(Child.start(if line == "" then { assert(Proc.executable()), "sh", "-i" } else { assert(Proc.executable()), "sh", "-c", line } end, { env = env, stdin = "stream", stdout = "stream", stderr = "stdout", timeout_ns = Child.FOREVER }))
  local reads = Poll.spawn(function()
    while true do
      local text = typed:read(65536)
      if text == nil then return end
      -- The end after a whole text is not the end of the file, and a pipe cannot pass it on.
      if text == false then continue end
      -- The command can end while a line goes there.
      if assert(child.stdin_stream):write(text) == nil then return end
    end
  end)
  while true do
    local out = assert(child.stdout_stream):read(65536)
    if out == nil or out == false then break end
    local ok, _ = says:write(out)
    if ok == nil then break end
  end
  reads:cancel()
  local ended = child:wait()
  Proc.exit(if ended ~= nil then Child.shell_status(ended) else 1 end)
end)
