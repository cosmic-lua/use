--- In the trial branch, the page itself has /mnt/agent, so this test serves its files at /mnt/talks.
--- The conversations of the machine as files (cosmic.agent.files), in a page that loads again in the middle of an answer. The agent is a service at a
--- socket of the computer. Without a page, cosmic/agent/files_test.tl has the rest.

local AgentService = require("cosmic.agent.service")
local Channel = require("cosmic.channel")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Child = require("cosmic.child")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local Page = require("tests.page")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 240, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER", "COSMIC_TOOL", "XDG_CACHE_HOME" }, requires = { "env:COSMIC_BROWSER" } }

--- The program in the page that has the conversations at /mnt/talks. It begins one, if there is none yet, and prints each piece of the answer and then
--- the transcript.
local AGENTS <const> = [=[
local Clock = require("cosmic.clock")
local Directory = require("cosmic.directory")
local Files = require("cosmic.agent.files")
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Sessions = require("cosmic.agent.sessions")
local sys = require("cosmic.sys")

Poll.run(function()
  local mount <close> = assert(Directory.mount("/n/echo", Net.unix("/run/agent.sock")))
  local agents <close> = assert(Files.open({ db = assert(Sessions.open("/home/agents.db")), cwd = "/home", service = function(name: string): string return "/n/" .. name end }))
  local served <close> = assert(Directory.serve("/mnt/talks", agents.at))
  assert(not mount.closed and not served.closed)
  local id = assert(Fs.read("/mnt/talks/index")):match('"id":"(%w+)"')
  if id == nil then
    local ctl = assert(sys.open("/mnt/talks/new/ctl", sys.O_RDWR))
    assert(sys.write(ctl, "model echo\n"))
    id = assert(assert(sys.read(ctl, 100)):match("^id (%w+)"))
    assert(sys.close(ctl))
    assert(Fs.write("/mnt/talks/" .. id .. "/cons", "tell me"))
  end
  local cons <close> = assert(Fs.open_read("/mnt/talks/" .. id .. "/cons"))
  while true do
    local piece, _ = cons:read(100)
    if not (piece is string) then break end
    print("got " .. piece)
    assert(Fs.stdout:sync())
  end
  print(assert(Fs.read("/mnt/talks/" .. id .. "/body")) .. "whole.")
end)
]=]

local function test_a_page_that_loads_again_has_the_whole_answer()
  Page.run({}, function(it: Page)
    it:passkeys()
    local home <const> = assert(Fs.mkdtemp("agents-"))
    local goes_on: Channel.Queue<boolean> = Channel.new({ capacity = 1 })
    local talks = assert(AgentService.new({ answers = function(turn: AgentService.Turn): (true) | (nil, Failure)
      assert(turn:reply("before"))
      assert(goes_on:receive() == true)
      return turn:reply(" and after")
    end }, home .. "/kept.db"))
    local service <close> = assert(Directory.listen(Net.unix(home .. "/agent.sock"), talks.at))
    local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
    local port = assert(free.address.port)
    assert(free:close())
    local cosmic = assert(Fs.absolute("bin/cosmic"))
    local computer <close> = assert(Child.start({ cosmic, "machine", "--page", tostring(port), "--site", it.url:sub(1, -2), "--socket", home .. "/agent.sock" }, {
      cwd = home, stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER,
      env = { HOME = home, XDG_CACHE_HOME = Env.get("XDG_CACHE_HOME") or ((Env.get("HOME") or "") .. "/.cache"), COSMIC = cosmic, COSMIC_TOOL = Env.get("COSMIC_TOOL") or "", PATH = Env.get("PATH") or "" },
    }))
    local sign_in = Stream.lines(assert(computer.stdout_stream)):next()
    assert(sign_in is string)
    it.url = "http://localhost:" .. tostring(port) .. "/"
    assert(it.page:go(sign_in))
    it:click("button")
    it:is("the page after the sign-in", "location.pathname", "/")
    it:ready()
    it:put("agents.tl", AGENTS)
    it:line("home.md", "cosmic agents.tl")
    it:text("+cosmic", "got before")
    -- The page goes, and the agent works on without it. The next page runs the program again.
    it:reload()
    assert(goes_on:send(true))
    it:text("+cosmic", "> tell me\n\nbefore and after\nwhole.")
    service:close()
    talks.close()
    assert(computer:stop())
  end, true)
end
