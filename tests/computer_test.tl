local Child = require("cosmic.child")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local Page = require("tests.page")
local Poll = require("cosmic.poll")
local Service = require("cosmic.service")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 240, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER", "COSMIC_TOOL", "XDG_CACHE_HOME" }, requires = { "env:COSMIC_BROWSER" } }

--- A `cosmic machine --page` in a home folder of its own, with a service of Claude Code, which is the stand-in of the folder `computer`.
local class Computer
  home: string
  port: integer
  --- The site that it gives.
  site: string
  --- More options of the command.
  mut more: {string}
  mut process?: Child.Handle
  mut claude?: Child.Handle

  --- Starts `cosmic` with the words `words`.
  function starts(self, words: {string}): Child.Handle
    local here = assert(Fs.absolute("."))
    local cosmic = here .. "/bin/cosmic"
    return assert(Child.start({ cosmic, table.unpack(words) }, {
      cwd = self.home, stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER,
      env = { HOME = self.home, XDG_CACHE_HOME = Env.get("XDG_CACHE_HOME") or ((Env.get("HOME") or "") .. "/.cache"), COSMIC = cosmic, COSMIC_TOOL = Env.get("COSMIC_TOOL") or "",
        PATH = here .. "/tests/computer:" .. (Env.get("PATH") or "") },
    }))
  end

  --- Starts it, and returns the first address that it prints, or with `anew` the one for a new passkey.
  function start(self, anew?: boolean): string
    self.claude = self:starts({ "-e", 'assert(require("cosmic.agent.claude_service").run())' })
    local words: mut {string} = { "machine", "--page", tostring(self.port), "--site", self.site, "--service", "claude", "--service", self.home .. "/echo.sock", "--service", self.home .. "/still.sock", "--service", self.home .. "/notes.sock", "--service", self.home .. "/agent.sock" }
    for _, word in ipairs(self.more) do
      words[#words + 1] = word
    end
    local process = self:starts(words)
    self.process = process
    for line in Stream.lines(assert(process.stdout_stream)):each() do
      if not (anew == true) then return line end
      local address = line:match("^For a new passkey: (.*)$")
      if address ~= nil then return address end
    end
    error("cosmic machine --page ended")
  end

  --- Ends both programs.
  function stop(self)
    assert(self.process!:stop())
    assert(self.process!:wait())
    local _, _ = self.claude!:stop()
    assert(self.claude!:wait())
  end
end

--- Goes to the address `at` of the sign-in, uses the passkey there, and waits for the page.
local function sign_in(it: Page, at: string)
  assert(it.page:go(at))
  it:click("button")
  it:is("the page after the sign-in", "location.pathname", "/")
  it:ready()
end

--- The page of a computer: the sign-in with a passkey, Claude Code of that computer, and its services.
local function test_the_page_of_a_computer()
  Page.run({}, function(it: Page)
    it:passkeys()
    local home <const> = assert(Fs.mkdtemp("computer-"))
    local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
    local port = assert(free.address.port)
    assert(free:close())
    local computer: Computer = { home = home, port = port, site = it.url:sub(1, -2), more = {}, process = nil, claude = nil }
    -- A server that answers what it gets.
    local echo = assert(Net.listen(Net.unix(home .. "/echo.sock")))
    local still = assert(Net.listen(Net.unix(home .. "/still.sock")))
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
    -- A service, and another one that the person does not name.
    local day = "a sunny day\n"
    local function notes(): Service.At
      return Service.folder({ today = Service.file({
        read = function(): string return day end,
        write = function(text: string): (true) | (nil, Failure)
          day = text
          return true
        end,
      }) })
    end
    local named = assert(Directory.listen(Net.unix(home .. "/notes.sock"), notes()))
    local other = assert(Directory.listen(Net.unix(home .. "/secret.sock"), notes()))
    local first = computer:start()
    it.url = "http://localhost:" .. tostring(port) .. "/"
    assert(first:find("^http://localhost:%d+/sign%-in#" .. ("."):rep(16)) ~= nil, first)
    -- A window of Claude says what to start, and does not ask for a key.
    it:go()
    it:line("home.md", "Claude sonnet low")
    it:text("+Claude", "no way to the agent service")
    sign_in(it, first)
    it:line("+Claude", "who are you")
    it:text("+Claude", "claude/sonnet answers here, with low effort")
    it:text("+Claude", "sonnet with low, told nothing.")
    -- A service that does not serve files is a socket for programs.
    it:put("says.tl", [[
local Net = require("cosmic.net")
local conn <close> = assert(Net.connect(Net.unix("/srv/echo")))
assert(conn:write("as it is"))
local got = conn:read(100)
print("got " .. tostring(got))
]])
    assert(it:sh("cosmic says.tl") == "got as it is")
    -- The list of the services asks none of them: the program of the windows would wait for one that never answers.
    it:line("home.md", "/n/")
    it:text("/n/", "still/")
    it:command("/n/", "Del")
    it:line("home.md", "ls /n; cat /n/notes/today; echo rain > /n/notes/today; cat /n/notes/today")
    it:text("+ls", "notes")
    it:text("+ls", "a sunny day\nrain")
    it:is("no other service", "await (await fetch('/services')).json()", { services = { "agent", "claude", "echo", "notes", "still" } })
    it:line("home.md", "echo /n/secret*; until ls -d /mnt/agent/new 2> /dev/null; do sleep 0.1; done")
    it:text("+echo", "/n/secret*\n/mnt/agent/new")
    it:line("+Claude", "run while [ ! -e later ]; do sleep 0.1; done; echo later")
    it:text("+Claude", "ran run")
    -- A page that loads again ends the command, and the agent hears of that.
    it:reload()
    it:text("+Claude", "It printed the machine with the tools is gone.")
    it:line("+Claude", "run while [ ! -e later ]; do sleep 0.1; done; echo later")
    it:line("home.md", "echo > later")
    it:text("+Claude", "It printed later.")
    -- The machine that goes on has the service too.
    it:line("home.md", "cat /n/notes/today")
    it:text("+cat", "rain")
    -- A program of the page keeps its name when the computer has one that is the same.
    it:put("mine.tl", [[
local Service = require("cosmic.service")
assert(Service.run("mine", function(): Service.At
  return Service.folder({ today = Service.file({ read = function(): string return "from the page\n" end }) })
end))
]])
    it:line("home.md", "cosmic mine.tl")
    it:line("home.md", "until cat /n/mine/today 2> /dev/null; do sleep 0.1; done")
    it:text("+until", "from the page")
    -- The person signs in again with the same passkey, and the conversation is there.
    computer:stop()
    it:line("+Claude", "are you there")
    it:text("+Claude", "Your words wait.")
    computer.more = { "--service", home .. "/mine.sock" }
    local again = computer:start()
    assert(again == it.url .. "sign-in", again)
    sign_in(it, again)
    it:is("the service with that name", "await (await fetch('/services')).json()", { services = { "agent", "claude", "echo", "mine", "notes", "still" } })
    it:line("home.md", "tail -n 1 /n/mine/today")
    it:text("+tail", "from the page")
    it:line("+Claude", "recall")
    it:text("+Claude", "I know who are you, run while")
    computer:stop()
    serving:cancel()
    named:close()
    other:close()
    assert(echo:close())
    assert(still:close())
  end, true)
end

--- A password manager that takes a while to store a new passkey, and gives no key with it. The page makes one passkey, and each later press asks for that one.
--- Only the other button makes another one.
local function test_a_passkey_that_is_stored_late()
  Page.run({}, function(it: Page)
    it:passkeys()
    -- `asks` has what the page did, and an ask fails as long as `late` is there.
    assert(it.page:send("Page.addScriptToEvaluateOnNewDocument", { source = [[
      const {create, get} = navigator.credentials, note = what => { localStorage.asks = (localStorage.asks ?? '') + what + ' '; };
      navigator.credentials.create = async how => { note('create'); const made = await create.call(navigator.credentials, how); made.getClientExtensionResults = () => ({prf: {enabled: true}}); return made; };
      navigator.credentials.get = async how => {
        note(how.publicKey.allowCredentials.length === 1 ? 'get' : 'choose');
        if (localStorage.late) throw new DOMException('The operation either timed out or was not allowed.', 'NotAllowedError');
        return get.call(navigator.credentials, how);
      };
    ]] }))
    local home <const> = assert(Fs.mkdtemp("computer-"))
    local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
    local port = assert(free.address.port)
    assert(free:close())
    local computer: Computer = { home = home, port = port, site = it.url:sub(1, -2), more = {}, process = nil, claude = nil }
    local first = computer:start()
    it.url = "http://localhost:" .. tostring(port) .. "/"
    assert(it.page:go(first))
    local BUTTONS <const> = "[...document.querySelectorAll('button')].filter(one => one.checkVisibility()).map(one => one.textContent)"
    it:is("a new browser", BUTTONS, { "Create a passkey" })
    it:js("() => { localStorage.late = 'yes'; }")
    it:click("#sign-in")
    it:is("it waits for the person", "/passkey is created/.test(document.body.innerText)", true)
    it:is("it did not ask yet", "localStorage.asks", "create ")
    it:is("the next press signs in", BUTTONS, { "Sign in with a passkey", "Create another passkey" })
    local made = it:get("localStorage.passkey")
    it:click("#sign-in")
    it:is("too early", "/may not be saved yet: try again/.test(document.body.innerText)", true)
    -- The page loads again, and still knows the passkey.
    assert(it.page:reload())
    it:is("still the same one", BUTTONS, { "Sign in with a passkey", "Create another passkey" })
    it:js("() => { delete localStorage.late; }")
    it:click("#sign-in")
    it:is("signed in", "location.pathname", "/")
    it:is("with the one passkey", "[localStorage.asks, localStorage.passkey]", { "create get get ", made })
    computer:stop()
    -- Without a code, the person can only choose another one.
    local again = computer:start()
    assert(it.page:go(again))
    it:is("without a code, no new one", BUTTONS, { "Sign in with a passkey", "Choose another passkey" })
    it:js("() => { delete localStorage.asks; }")
    it:click("#other")
    it:is("one that the person chose", "location.pathname", "/")
    it:is("it named none", "localStorage.asks", "choose ")
    computer:stop()
    -- With a code, the person makes another one.
    assert(it.page:go(computer:start(true)))
    it:is("with a code, a new one", BUTTONS, { "Sign in with a passkey", "Create another passkey" })
    it:js("() => { delete localStorage.asks; localStorage.first = localStorage.passkey; }")
    it:click("#other")
    it:is("created", "/passkey is created/.test(document.body.innerText)", true)
    it:is("another passkey", "[localStorage.asks, localStorage.passkey !== localStorage.first]", { "create ", true })
    it:click("#sign-in")
    it:is("signed in with it", "location.pathname", "/")
    computer:stop()
  end, true)
end
