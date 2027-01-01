--- Starts all that the integration branch needs, until Ctrl-C, from the root of this repository:
---
---     COSMIC_TOOL=../cosmic-integration/bin/cosmic bin/cosmic cmd/try
---
--- It serves the page of this tree (`cmd/dev`), Claude Code and an echo as agent services, and the host that gives both to the page
--- (`cosmic machine --page`). Open the address that the host prints. The services keep their sockets and conversations in o/state, so they do not touch those
--- of another cosmic on this computer.
---
--- This is for the integration branch alone.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Http = require("cosmic.http")
local Poll = require("cosmic.poll")

local TOOL <const> = "bin/cosmic"
--- Not the usual ports: the browser keeps a disk for each, so this one touches no files that the person has at another.
local PAGE <const>, HOST <const> = "8194", "8104"

--- An agent service without a model, to try the windows: it says the text again, a piece each tenth of a second. For a text that begins with `run ` it
--- first shows a call and asks for a yes, but it runs nothing.
local ECHO <const> = [=[
local AgentService = require("cosmic.agent.service")
local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
assert(AgentService.run("echo", { answers = function(turn: AgentService.Turn): (true) | (nil, Failure)
  local line = turn.text:match("^run ([^\n]+)")
  if line ~= nil then
    local id = "c" .. tostring(Clock.now_ns())
    assert(turn:call(id, "Bash", { command = line }))
    local verdict, unasked = turn:question(id, "Bash", { command = line })
    if verdict == nil then return nil, unasked end
    assert(turn:result(id, if verdict.allowed then "(echo runs nothing)" else "refused" end, not verdict.allowed))
    return turn:reply(if verdict.allowed then "You said **yes**." else "You said **no**." end)
  end
  assert(turn:reply("You said:\n\n"))
  for piece in turn.text:gmatch("%s*%S+") do
    local slept, why = Clock.sleep(Clock.ms(100))
    if slept == nil then return nil, why end
    assert(turn:reply(piece))
  end
  return true
end }))
]=]

return function(_argv: {string}): integer
  local state = assert(Fs.absolute(".")) .. "/o/state"
  assert(Fs.mkdirs(state))
  assert(Env.set("XDG_STATE_HOME", state))
  Poll.run(function()
    local function start(words: {string}): Child.Handle
      return assert(Child.start({ TOOL, table.unpack(words) }, { ends_with_parent = true, timeout_ns = Child.FOREVER }))
    end
    local page <close> = start({ "cmd/dev", PAGE })
    local claude <close> = start({ "-e", 'assert(require("cosmic.agent.claude_code.srv").run())' })
    local echo <close> = start({ "-e", ECHO })
    -- The first start makes the parts of the page.
    while Http.get("http://localhost:" .. PAGE .. "/", { timeout_ns = Clock.seconds(5) }) == nil do
      assert(Clock.sleep(Clock.ms(200)))
    end
    local host <close> = start({ "machine", "--page", HOST, "--site", "http://localhost:" .. PAGE, "--service", "claude", "--service", "echo", "--service", "/cmd" })
    local _, _ = host:wait()
    local _, _ = echo:stop()
    local _, _ = claude:stop()
    local _, _ = page:stop()
  end)
  return 0
end
