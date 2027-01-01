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
local PAGE <const>, HOST <const> = "8192", "8102"

--- An agent service without a model, to try the files: it says the text again, a piece each tenth of a second. For a text that begins with `run ` it
--- first shows a call and asks for a yes, but it runs nothing.
local ECHO <const> = [=[
local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Service = require("cosmic.agent.service")
assert(Service.run("echo", { answers = function(turn: Service.Turn): (true) | (nil, Failure)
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

--- A few files of this computer over a WebSocket, which the page has at /n/laptop: `date`, and `note`, which both sides can write. `note` is
--- also the file o/note.txt here. Only the page of this program can connect from a browser, but any program of the computer can.
local LAPTOP <const> = [=[
local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local Server = require("cosmic.http.server")
local Time = require("cosmic.time")
local NOTE <const> = "o/note.txt"
if Fs.stat(NOTE) == nil then assert(Fs.write(NOTE, "written on the computer\n")) end
local files: {string: Directory.File} = {
  [""] = { names = function(): {string} return { "date", "note" } end },
  date = { read = function(): string return Time.format_rfc3339(Clock.now_ns()) .. "\n" end },
  note = { read = function(): (string) | (nil, Failure) return Fs.read(NOTE) end, write = function(text: string): (true) | (nil, Failure) return Fs.write(NOTE, text) end },
}
assert(Server.serve({ listeners = { Net.tcp("127.0.0.1", 8193) }, handle = function(request: Server.Request): Server.Reply
  return Directory.accept(request, function(path: string): Directory.File? return files[path] end, { origins = { "http://localhost:8102" } })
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
    local laptop <close> = start({ "-e", LAPTOP })
    -- The commands of this computer, which the page has at /n/cmd.
    local commands <close> = start({ "-e", 'assert(require("cosmic.service.commands").run("cmd"))' })
    -- The first start makes the parts of the page.
    while Http.get("http://localhost:" .. PAGE .. "/", { timeout_ns = Clock.seconds(5) }) == nil do
      assert(Clock.sleep(Clock.ms(200)))
    end
    local host <close> = start({ "machine", "--page", HOST, "--site", "http://localhost:" .. PAGE, "--socket", Fs.dirname(socket) })
    local _, _ = Fs.stdout:write("\nOpen the first address below, and sign in with a passkey. If this browser has none for it yet, open the last address.\n")
    local _, _ = host:wait()
    local _, _ = commands:stop()
    local _, _ = laptop:stop()
    local _, _ = echo:stop()
    local _, _ = claude:stop()
    local _, _ = page:stop()
  end)
  return 0
end
