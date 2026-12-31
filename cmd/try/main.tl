--- Starts all that the trial branch needs, until Ctrl-C: `bin/cosmic cmd/try`, from the root of this repository. It serves the page of this tree, Claude Code
--- and an echo as agent services, and the host that joins the two (`cosmic machine --page`). Open the address that the host prints.
---
--- This is for the trial branch alone.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Http = require("cosmic.http")
local Poll = require("cosmic.poll")
local Service = require("cosmic.service")

local TOOL <const> = "bin/cosmic"
--- Not the usual ports: the browser keeps a disk for each, so this one touches no files that the person has at another.
local PAGE <const>, HOST <const> = "8191", "8101"

--- An agent service without a model, to try the files: it says the text again, one word each fifth of a second.
local ECHO <const> = [=[
local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Service = require("cosmic.agent.service")
assert(Service.run("echo", { answers = function(turn: Service.Turn): (true) | (nil, Failure)
  assert(turn:reply("You said:"))
  for word in turn.text:gmatch("%S+") do
    local slept, why = Clock.sleep(Clock.ms(200))
    if slept == nil then return nil, why end
    assert(turn:reply(" " .. word))
  end
  return true
end }))
]=]

return function(_argv: {string}): integer
  Poll.run(function()
    local socket = assert(Service.socket("claude"))
    local function start(words: {string}): Child.Handle
      return assert(Child.start({ TOOL, table.unpack(words) }, { ends_with_parent = true, timeout_ns = Child.FOREVER }))
    end
    local page <close> = start({ "cmd/dev", PAGE })
    local claude <close> = start({ "-e", 'assert(require("cosmic.agent.claude_service").run())' })
    local echo <close> = start({ "-e", ECHO })
    -- The first start makes the parts of the page.
    while Http.get("http://localhost:" .. PAGE .. "/", { timeout_ns = Clock.seconds(5) }) == nil do
      assert(Clock.sleep(Clock.ms(200)))
    end
    local host <close> = start({ "machine", "--page", HOST, "--site", "http://localhost:" .. PAGE, "--socket", Fs.dirname(socket) })
    local _, _ = Fs.stdout:write("\nOpen the first address below, and sign in with a passkey. If this browser has none for it yet, open the last address.\n")
    local _, _ = host:wait()
    local _, _ = echo:stop()
    local _, _ = claude:stop()
    local _, _ = page:stop()
  end)
  return 0
end
