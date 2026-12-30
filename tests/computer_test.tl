local Child = require("cosmic.child")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local Page = require("tests.page")
local Poll = require("cosmic.poll")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 240, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER", "COSMIC_TOOL", "XDG_CACHE_HOME" }, requires = { "env:COSMIC_BROWSER" } }

--- A `cosmic machine --page` in a home folder of its own, whose Claude Code is the stand-in of the folder `computer`.
local class Computer
  home: string
  port: integer
  --- The site that it gives.
  site: string
  mut process?: Child.Handle

  --- Starts it, and returns the first address that it prints.
  function start(self): string
    local here = assert(Fs.absolute("."))
    local cosmic = here .. "/bin/cosmic"
    local process = assert(Child.start({ cosmic, "machine", "--page", tostring(self.port), "--site", self.site, "--socket", self.home .. "/echo.sock" }, {
      cwd = self.home, stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER,
      env = { HOME = self.home, XDG_CACHE_HOME = Env.get("XDG_CACHE_HOME") or ((Env.get("HOME") or "") .. "/.cache"), COSMIC = cosmic, COSMIC_TOOL = Env.get("COSMIC_TOOL") or "",
        PATH = here .. "/tests/computer:" .. (Env.get("PATH") or "") },
    }))
    self.process = process
    for line in Stream.lines(assert(process.stdout_stream)):each() do
      return line
    end
    error("cosmic machine --page ended")
  end
end

--- Goes to the address `at` of the sign-in, uses the passkey there, and waits for the page.
local function sign_in(it: Page, at: string)
  assert(it.page:go(at))
  it:click("button")
  it:is("the page after the sign-in", "location.pathname", "/")
  it:ready()
end

--- The page of a computer: the sign-in with a passkey, Claude Code of that computer, a socket of it as a file, and a page that loads again in the middle of
--- a turn. What the agent does is in static/home/tests/computer_test.tl, without a page.
local function test_the_page_of_a_computer()
  Page.run({}, function(it: Page)
    it:passkeys()
    local home <const> = assert(Fs.mkdtemp("computer-"))
    local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
    local port = assert(free.address.port)
    assert(free:close())
    local computer: Computer = { home = home, port = port, site = it.url:sub(1, -2), process = nil }
    -- A server that answers what it gets.
    local echo = assert(Net.listen(Net.unix(home .. "/echo.sock")))
    local serving = Poll.spawn(function()
      while true do
        local conn, _ = echo:accept()
        if conn == nil then return end
        Poll.spawn(function()
          local _, _ = Stream.copy(conn, conn)
          local _, _ = conn:close()
        end)
      end
    end)
    local first = computer:start()
    it.url = "http://localhost:" .. tostring(port) .. "/"
    assert(first:find("^http://localhost:%d+/sign%-in#" .. ("."):rep(16)) ~= nil, first)
    -- A window of Claude says where to sign in, and does not ask for a key.
    it:go()
    it:line("home.md", "Claude sonnet low")
    it:text("+Claude", "Sign in to your computer")
    sign_in(it, first)
    it:line("+Claude", "claude/sonnet")
    it:text("+Claude", "claude/sonnet answers here by Claude Code, with low effort")
    it:line("+Claude", "who are you")
    it:text("+Claude", "sonnet with low, told agent.md.")
    it:line("home.md", "ls /run")
    it:text("+ls", "echo.sock")
    it:line("+Claude", "run while [ ! -e later ]; do sleep 0.1; done; echo later")
    it:text("+Claude", "ran while [ ! -e later ]")
    it:reload()
    it:line("home.md", "echo > later")
    it:text("+Claude", "It printed later.")
    -- The person signs in again with the same passkey, and the conversation is there.
    assert(computer.process!:stop())
    assert(computer.process!:wait())
    it:line("+Claude", "are you there")
    it:text("+Claude", "ended, start it again there, sign in, and then send your message again")
    local again = computer:start()
    assert(again == it.url .. "sign-in", again)
    sign_in(it, again)
    it:line("+Claude", "recall")
    it:text("+Claude", "I know who are you, run while")
    assert(computer.process!:stop())
    serving:cancel()
    assert(echo:close())
  end, true)
end
