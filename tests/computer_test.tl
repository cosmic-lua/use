local Child = require("cosmic.child")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local type Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Net = require("cosmic.net")
local Page = require("tests.page")
local Service = require("cosmic.service")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 240, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" } }, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- A `cosmic machine --page` in a home folder of its own.
local class Computer
  home: string
  port: integer
  --- The site that it gives.
  site: string
  --- The services that the person names, as paths of sockets.
  mut services: {string}
  mut process?: Child.Handle

  --- Starts it, and returns the first address that it prints, or with `anew` the one for a new passkey.
  function start(self, anew?: boolean): string
    local words: mut {string} = { "machine", "--page", tostring(self.port), "--site", self.site }
    for _, path in ipairs(self.services) do
      words[#words + 1] = "--service"
      words[#words + 1] = path
    end
    local started = Test.cosmic(words, {
      cwd = self.home, stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER,
      env = { HOME = self.home, PATH = Env.get("PATH") or "" },
    })
    local process = assert(Child.start(started.argv, started.options))
    self.process = process
    for line in Stream.lines(assert(process.stdout_stream)):each() do
      if not (anew == true) then return line end
      local address = line:match("^For a new passkey: (.*)$")
      if address ~= nil then return address end
    end
    error("cosmic machine --page ended")
  end

  function stop(self)
    assert(self.process!:stop())
    assert(self.process!:wait())
  end
end

--- Returns a computer with a free port and the site of `it`.
local function computer_of(it: Page): Computer
  local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
  local port = assert(free.address.port)
  assert(free:close())
  return { home = assert(Fs.mkdtemp("computer-")), port = port, site = it.url:sub(1, -2), services = {}, process = nil }
end

--- Goes to the address `at` of the sign-in, uses the passkey there, and waits for the page.
local function sign_in(it: Page, at: string)
  assert(it.page:go(at))
  it:click("button")
  it:is("the page after the sign-in", "location.pathname", "/")
  it:ready()
end

--- The page of a computer: the sign-in with a passkey, and the services of that computer as files. What the windows do with an agent there is in
--- static/home/tests/agent_computer_test.tl, and what the computer gives to a page is in cmd/cosmic/machine_page_tool_test.tl of cosmic.
local function test_the_page_of_a_computer()
  Page.run({}, function(it: Page)
    it:passkeys()
    local computer = computer_of(it)
    local home <const> = computer.home
    -- A service that never answers.
    local still = assert(Net.listen(Net.unix(home .. "/still.sock")))
    local day = "a sunny day\n"
    local notes = assert(Directory.listen(Net.unix(home .. "/notes.sock"), Service.folder({ today = Service.file({
      read = function(): string return day end,
      write = function(text: string): (true) | (nil, Failure)
        day = text
        return true
      end,
    }) })))
    computer.services = { home .. "/still.sock", home .. "/notes.sock" }
    local first = computer:start()
    it.url = "http://localhost:" .. tostring(computer.port) .. "/"
    assert(first:find("^http://localhost:%d+/sign%-in#" .. ("."):rep(16)) ~= nil, first)
    sign_in(it, first)
    -- The list of the services asks none of them: the program of the windows would wait for one that never answers.
    it:line("home.md", "/n/")
    it:text("/n/", "still/")
    it:command("/n/", "Del")
    it:line("home.md", "ls /n; cat /n/notes/today; echo rain > /n/notes/today; cat /n/notes/today")
    it:text("+ls", "notes")
    it:text("+ls", "a sunny day\nrain")
    -- A page that loads again has the service too.
    it:reload()
    it:line("home.md", "cat /n/notes/today")
    it:text("+cat", "rain")
    -- A program of the page has a service with the name of one of the computer. Each has its own place.
    it:put("mine.tl", [[
local Service = require("cosmic.service")
assert(Service.run("mine", function(): Service.At
  return Service.folder({ today = Service.file({ read = function(): string return "from the page\n" end }) })
end))
]])
    it:line("home.md", "cosmic mine.tl")
    it:line("home.md", "until test -e /srv/mine; do sleep 0.1; done; mount /srv/mine /mnt/mine; cat /mnt/mine/today; ls /n/mine || echo none of the computer")
    it:text("+until", "from the page\nls: /n/mine")
    it:text("+until", "none of the computer")
    -- The person signs in again with the same passkey.
    computer:stop()
    local mine = assert(Directory.listen(Net.unix(home .. "/mine.sock"), Service.folder({ today = Service.file({ read = function(): string
      return "from the computer\n"
    end }) })))
    computer.services = { home .. "/still.sock", home .. "/notes.sock", home .. "/mine.sock" }
    local again = computer:start()
    assert(again == it.url .. "sign-in", again)
    sign_in(it, again)
    it:is("the service with that name", "await (await fetch('/services')).json()", { services = { "mine", "notes", "still" } })
    -- The program ended with the page before.
    it:line("home.md", "cosmic mine.tl")
    it:line("home.md", "until test -e /srv/mine; do sleep 0.1; done; mount /srv/mine /mnt/mine; cat /mnt/mine/today /n/mine/today")
    it:text("+until", "from the page\nfrom the computer")
    computer:stop()
    mine:close()
    notes:close()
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
    local computer = computer_of(it)
    local first = computer:start()
    it.url = "http://localhost:" .. tostring(computer.port) .. "/"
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
