--- The windows of a conversation of /mnt/agent (static/home/apps/Served), in the page of `cosmic machine --page`. The agent is a service at a socket of the
--- computer. This is for the trial branch alone.

local AgentService = require("cosmic.agent.service")
local Child = require("cosmic.child")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local Page = require("tests.page")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local Test = require("cosmic.test")

Test.policy{ timeout = 240, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER", "COSMIC_TOOL", "XDG_CACHE_HOME" }, requires = { "env:COSMIC_BROWSER" } }

local function test_an_idle_window_shows_what_another_program_sends()
  Page.run({}, function(it: Page)
    it:passkeys()
    local home <const> = assert(Fs.mkdtemp("served-"))
    local talks = assert(AgentService.new({ answers = function(turn: AgentService.Turn): (true) | (nil, Failure)
      if turn.text:find("^may") ~= nil then
        local verdict, why = turn:question("c1", "run", { line = "ls" })
        if verdict == nil then return nil, why end
      end
      return turn:reply("heard " .. turn.text:upper())
    end }, home .. "/kept.db"))
    local service <close> = assert(Directory.listen(Net.unix(home .. "/echo.sock"), talks.at))
    local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
    local port = assert(free.address.port)
    assert(free:close())
    local cosmic = assert(Fs.absolute("bin/cosmic"))
    local computer <close> = assert(Child.start({ cosmic, "machine", "--page", tostring(port), "--site", it.url:sub(1, -2), "--socket", home .. "/echo.sock" }, {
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
    it:line("home.md", "Agent echo")
    it:text("+Agent", "echo answers here")
    -- Nobody touches the window, and it shows what a program sends to the agent.
    local id = String.trim(it:sh("ls /mnt/agent | grep '[0-9]'"))
    it:line("home.md", "echo foo > /mnt/agent/" .. id .. "/cons")
    it:text("+Agent", "heard FOO")
    it:is("the times", "its.window('+Agent').querySelectorAll('.body time').length", 2)
    -- A second window of the same conversation.
    it:line("home.md", "Served " .. id)
    it:text("+Served", "heard FOO")
    -- What a program prints in a window is no part of the conversation, and goes with the next line of it.
    local function window(name: string): string
      return assert(it:sh("grep '+" .. name .. "\"' /mnt/acme/index"):match('"id":"(%w+)"'))
    end
    local first, second = window("Agent"), window("Served")
    it:line("home.md", "echo junk > /mnt/acme/" .. first .. "/cons")
    it:text("+Agent", "junk")
    it:line("home.md", "echo may I > /mnt/agent/" .. id .. "/cons")
    it:text("+Agent", "May the agent do this?")
    it:text("+Served", "May the agent do this?")
    it:is("the window without what another program printed", "its.text('+Agent').includes('junk')", false)
    -- A yes in one window takes the question from both.
    it:click(it:part("+Served", "[data-press]", "Allow"))
    it:text("+Agent", "heard MAY I")
    it:text("+Served", "heard MAY I")
    it:is("the questions", "its.text('+Agent').includes('May the agent') || its.text('+Served').includes('May the agent')", false)
    local all = it:sh("cat /mnt/acme/" .. first .. "/body")
    assert(all:find("heard MAY I", 1, true) ~= nil and it:sh("cat /mnt/acme/" .. second .. "/body") == all, all)
    -- `Agent ID` shows it too, and `Claude ID` only one with claude. A word that names nothing begins no conversation.
    it:line("home.md", "Agent " .. id)
    it:text("+Agent2", "heard MAY I")
    assert(it:sh("cat /mnt/acme/" .. window("Agent2") .. "/body") == all)
    it:line("home.md", "Claude " .. id)
    it:text("+Claude", id .. " is a conversation with echo. Use: Agent " .. id)
    it:line("home.md", "Claude zz9zz9zz")
    it:text("+Claude", "no such conversation or model: zz9zz9zz")
    it:line("home.md", "Served zz9zz9zz")
    it:text("+Served2", "no such conversation or agent service: zz9zz9zz")
    -- Many windows leave one no place in its column, and it keeps up all the same.
    it:line("home.md", "echo last > /mnt/agent/" .. id .. "/cons")
    it:text("+Agent", "heard LAST")
    assert(it:sh("sleep 1; cat /mnt/acme/" .. second .. "/body"):find("heard LAST", 1, true) ~= nil)
    assert(String.trim(it:sh("ls /mnt/agent | grep '[0-9]'")) == id, "a word that names nothing began a conversation")
    service:close()
    talks.close()
    assert(computer:stop())
  end, true)
end
