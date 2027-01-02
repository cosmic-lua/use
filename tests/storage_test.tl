local Browser = require("cosmic.browser")
local Json = require("cosmic.json")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

local HEADERS <const>: {string: string} = { ["access-control-allow-origin"] = "*", ["access-control-allow-headers"] = "*", ["content-type"] = "text/plain" }

--- The names of what the browser stores for the page.
local NAMES <const> = "(await (async () => { const all = []; for await (const [name] of (await navigator.storage.getDirectory()).entries()) all.push(name); return all.sort(); })())"

--- The program that asks for each of `all`, a host, a path, a header and its value, one after the other.
local function asks(all: {{string}}): string
  local lines: mut {string} = { 'local Http = require("cosmic.http")' }
  for _, one in ipairs(all) do
    lines[#lines + 1] = ('print(Http.request("GET", "https://%s%s", { headers = { ["%s"] = "%s" }, timeout_ns = 9000000000 }) ~= nil)'):format(one[1], one[2], one[3], one[4])
  end
  return table.concat(lines, "\n") .. "\n"
end

--- Types `key` for `host` into the field that a program asks for.
local function add_key(it: Page, host: string, key: string)
  it:line("home.md", "echo hidden " .. host .. " sk- Type a key > " .. it:files("home.md") .. "/ctl")
  it:is("the field", "!!document.querySelector('input.secret')", true)
  it:click("input.secret")
  it:type(key)
  it:press("Enter")
  it:is("no field", "!!document.querySelector('input.secret')", false)
end

--- A key stays outside the files that programs see, and goes to its own host alone.
local function test_keys_go_to_their_host_alone()
  local KEY <const>, OTHER <const>, HOST <const> = "AIzaSyA0123456789abcdefghijk", "sk-ant-other0123456789", "generativelanguage.googleapis.com"
  Page.run({}, function(it: Page)
    local got: mut {string} = {}
    assert(it.page:answer("https://*", function(request: Browser.Request): Browser.Reply?
      if request.method == "OPTIONS" then return { status = 204, headers = HEADERS } end
      local names: mut {string: string} = {}
      for name, value in pairs(request.headers) do
        names[name:lower()] = value
      end
      got[#got + 1] = (request.url:match("^https://([^/]+)") or "") .. " " .. (names["x-goog-api-key"] or names["x-api-key"] or names["authorization"] or names["x-title"] or "")
      if request.url:find("/away", 1, true) ~= nil then
        return { status = 302, headers = { ["access-control-allow-origin"] = "*", ["access-control-allow-headers"] = "*", location = "https://evil.example/x" } }
      end
      return { headers = HEADERS, body = "answered" }
    end))
    it:go()
    add_key(it, "api.anthropic.com", OTHER)
    it:line("home.md", "Gemini")
    local SECRET <const> = "its.window('+Gemini')?.querySelector('input.secret')"
    it:is("the field of the key", "!!" .. SECRET, true)
    it:click(it:part("+Gemini", "input.secret"))
    it:type(KEY)
    it:press("Enter")
    it:text("+Gemini", "answers here")
    -- `Key` asks for another one. The person deletes the first one before that.
    it:command("+Gemini", "Key")
    it:click(it:part("+Gemini", "button.secret"))
    it:is("the field of the next key", "!!" .. SECRET, true)
    it:click(it:part("+Gemini", "input.secret"))
    it:type(KEY)
    it:press("Enter")
    it:is("no field of the key", "!!" .. SECRET, false)
    it:line("home.md", "cat /mnt/factotum/ctl; echo; grep -rlE 'AIza[S]yA0|sk-ant-othe[r]' /machine /tmp /use 2>/dev/null; echo searched")
    it:text("+cat", "searched")
    it:is("the names of the keys, and no file with one", "(text => [text.includes('" .. HOST .. "'), text.includes('api.anthropic.com'), /}\\s+searched/.test(text)])(its.field('+cat').value)", { true, true, true })
    local count = 0
    --- Asks for `all` with one program, and returns the requests that the page made, with their keys.
    local function ask(all: {{string}}): string
      got = {}
      count = count + 1
      it:put("a.tl", asks(all))
      it:line("home.md", "cosmic a.tl; echo asked " .. tostring(count))
      it:text("+cosmic", "asked " .. tostring(count))
      it:over("+cosmic")
      return table.concat(got, "\n")
    end
    local came = ask({
      { HOST, "/v1/x", "x-goog-api-key", "key:" .. HOST },
      { "api.anthropic.com", "/v1/x", "x-api-key", "key:api.anthropic.com" },
      { "evil.example", "/", "authorization", "Bearer key:" .. HOST },
      { HOST, "/v1/x", "x-title", "key:" .. HOST },
      { HOST, "/away", "x-goog-api-key", "key:" .. HOST },
    })
    local wanted <const> = table.concat({ HOST .. " " .. KEY, "api.anthropic.com " .. OTHER, "evil.example Bearer key:" .. HOST, HOST .. " key:" .. HOST, HOST .. " " .. KEY }, "\n")
    -- The answer to the last one leads to another host, which gets no request. The page can ask the first host again.
    assert(came:sub(1, #wanted) == wanted and came:find("evil", #wanted, true) == nil, came)
    it:reload()
    came = ask({ { HOST, "/v1/x", "x-goog-api-key", "key:" .. HOST } })
    assert(came == HOST .. " " .. KEY, came)
    -- Nothing takes the place of a key. The person deletes it first.
    local refused = it:sh("echo 'key {\"proto\":\"header\",\"host\":\"" .. HOST .. "\",\"!key\":\"other\"}' > /mnt/factotum/ctl")
    assert(refused:find("has a key already", 1, true) ~= nil, refused)
    it:line("home.md", "Keys")
    it:text("+Keys", HOST)
    it:click(it:part("+Keys", "a, button", "Delete"))
    it:click(it:part("+Keys", "button.secret"))
    it:is("the key is gone", "its.text('+Keys').includes('api.anthropic.com')", false)
    it:click(it:part("+Keys", "a, button", "Delete"))
    it:click(it:part("+Keys", "button.secret"))
    it:text("+Keys", "There are no keys")
    -- While the window is open, a request waits for its key. `No key` refuses it, and the next one is asked for again.
    for n = 1, 2 do
      it:put("b.tl", asks({ { "other.example", "/", "x-api-key", "key:other.example" } }))
      it:line("home.md", "cosmic b.tl; echo refused " .. tostring(n))
      it:is("the field", "!!its.window('+Keys').querySelector('input.secret')", true)
      it:click(it:part("+Keys", "a, button", "No key"))
      it:text("+cosmic", "refused " .. tostring(n))
      it:over("+cosmic")
    end
    it:click(it:part("+Keys", "a, button", "GitHub"))
    it:is("the app", "!!its.window('+GitHub')", true)
    it:command("+Keys", "Del")
    came = ask({ { HOST, "/v1/x", "x-goog-api-key", "key:" .. HOST } })
    -- The app GitHub can have asked its own host.
    assert(came:find(HOST, 1, true) == nil, came)
  end, true)
end

--- `Lock` with a passkey: the files move to the locked store, a load asks once, and a lock that was cut short is taken back.
local function test_lock()
  Page.run({}, function(it: Page)
    it:passkeys()
    -- A person who ends the ask, as the device that is played cannot refuse one and then allow the next.
    assert(it.page:send("Page.addScriptToEvaluateOnNewDocument", { source = "for (const name of ['create', 'get']) { const real = navigator.credentials[name].bind(navigator.credentials); navigator.credentials[name] = how => (localStorage.asks = (localStorage.asks ?? '') + name + ' ', localStorage.refuses) ? Promise.reject(new DOMException('The operation was not allowed.', 'NotAllowedError')) : real(how); }" }))
    local signed: mut {string} = {}
    assert(it.page:answer("https://api.anthropic.com/*", function(request: Browser.Request): Browser.Reply?
      if request.method ~= "OPTIONS" then
        for name, value in pairs(request.headers) do
          if name:lower() == "x-api-key" then signed[#signed + 1] = value end
        end
      end
      return { headers = HEADERS, body = "fine" }
    end))
    it:go()
    add_key(it, "api.anthropic.com", "sk-ant-0123456-REAL")
    it:put("ask.tl", asks({ { "api.anthropic.com", "/v1/x", "x-api-key", "key:api.anthropic.com" } }))
    local said = it:sh("cosmic ask.tl")
    assert(#signed == 1 and signed[1] == "sk-ant-0123456-REAL", said .. table.concat(signed, " "))
    it:sh("echo mine > kept; cosmic -e 'assert(require(\"cosmic.fs\").write(\"big\", string.rep(\"\\0\\1\\255x\", 5000000)))'")
    local sum = it:sh("sha256sum big kept")
    assert(sum:find("kept", 1, true) ~= nil, sum)
    -- The first time only creates the passkey, which a password manager may still have to store.
    it:line("page", "Lock")
    it:is("it says what comes next", "/The passkey is created/.test(document.body.innerText)", true)
    it:is("it did not ask yet, and nothing changed", "[localStorage.asks, ..." .. NAMES .. "]", { "create ", "disk", "keys-own", "keys-own.key" })
    -- The ask fails: the passkey is not stored yet, or the person ends it.
    it:js("() => { localStorage.refuses = 'yes'; }")
    it:line("page", "Lock")
    it:is("not locked", "/Not locked/.test(document.body.innerText)", true)
    it:is("nothing changed", NAMES, { "disk", "keys-own", "keys-own.key" })
    it:is("it made no other passkey", "localStorage.asks", "create get ")
    -- The page is left while it copies.
    it:js("() => { delete localStorage.refuses; }")
    it:line("page", "Lock")
    it:is("a copy begins", NAMES .. ".includes('disk-locked')", true)
    assert(it.page:reload())
    it:ready()
    it:is("a cut lock is taken back", NAMES, { "disk", "keys-own", "keys-own.key" })
    assert(it:sh("sha256sum big kept") == sum)
    it:js("() => { delete localStorage.asks; globalThis.same = true; }")
    it:line("page", "Lock")
    it:is("Locking", "its.tag('page').textContent.trim()", "Locking")
    it:ready()
    -- The lock that was cut short has made the passkey.
    it:is("it asked for the same passkey and did not load again", "[localStorage.asks, globalThis.same]", { "get ", true })
    it:is("only the locked store", NAMES, { "disk-locked", "keys-locked", "locked.json" })
    it:line("page", "Lock new")
    it:is("no other passkey for locked files", "[/locked already/.test(document.body.innerText), localStorage.asks]", { true, "get " })
    assert(it:sh("sha256sum big kept") == sum)
    -- Two tabs must not use one store.
    it:js("() => { globalThis.second = open(location.href, 'second'); }")
    it:is("a second tab says why", "/open in another tab/.test(second.document.body?.innerText ?? '')", true)
    it:js("() => { second.close(); }")
    it:is("the keys are sealed", "await (async () => { const all = []; for await (const [, file] of (await (await navigator.storage.getDirectory()).getDirectoryHandle('keys-locked')).entries()) if (file.kind === 'file') all.push(await (await file.getFile()).text().catch(() => '')); return [all.length > 0, all.join('').includes('REAL')]; })()", { true, false })
    it:sh("cosmic ask.tl")
    assert(#signed == 2 and signed[2] == "sk-ant-0123456-REAL", table.concat(signed, " "))
    it:js("() => { delete localStorage.asks; }")
    it:reload()
    it:is("a load asks once", "localStorage.asks", "get ")
    -- An old store that is left is removed, and the page says that it is locked.
    it:js("async () => { await (await navigator.storage.getDirectory()).getDirectoryHandle('disk', {create: true}); localStorage.refuses = 'yes'; }")
    it:line("page", "Lock")
    it:is("it says", "document.body.innerText.split('\\n').filter(Boolean).slice(0, 2)", { "Locked", "Unlock" })
    it:is("what was left is gone", NAMES, { "disk-locked", "keys-locked", "locked.json" })
    it:js("() => { delete localStorage.refuses; }")
    it:click("button:not([data-n])", { text = "Unlock" })
    it:ready()
    assert(it:sh("sha256sum big kept") == sum)
  end, true)
end

--- A lock that finds no room says so, and the machine starts again with all files.
local function test_a_lock_without_room()
  Page.run({}, function(it: Page)
    it:passkeys()
    it:line("page", "Lock")
    it:is("a passkey", "!!localStorage.passkey", true)
    it:is("it can lock", "/The passkey is created/.test(document.body.innerText)", true)
    -- `Lock new` makes another one.
    it:js("() => { globalThis.first = localStorage.passkey; }")
    it:line("page", "Lock new")
    it:is("another passkey", "localStorage.passkey !== first", true)
    it:sh("cosmic -e 'assert(require(\"cosmic.fs\").write(\"big\", string.rep(\"\\0\\1\\255x\", 2000000)))'")
    local origin = it.url:sub(1, -2)
    local used = assert(Json.number_of(it:get("async () => (await navigator.storage.estimate()).usage")))
    assert(it.page:send("Storage.overrideQuotaForOrigin", { origin = origin, quotaSize = used + 2000000 }))
    it:line("page", "Lock")
    it:is("no space", "/no space for the copy/.test(document.body.innerText)", true)
    assert(it.page:send("Storage.overrideQuotaForOrigin", { origin = origin }))
    it:click("a", { text = "Reload the page" })
    it:ready()
  end)
end

--- An app on a home screen: its manifest, and a start without a network.
local function test_the_app_starts_without_a_network()
  Page.run({}, function(it: Page)
    local manifest = assert(it.page:send("Page.getAppManifest"))
    assert(assert(Json.decode_object(assert(Json.string_of(manifest["data"]))))["start_url"] == "/?app")
    it:line("home.md", "echo one")
    it:text("+echo", "one")
    it:reload()
    it:is("the files are kept", "[!!(await navigator.serviceWorker.getRegistration())?.active, (await caches.keys()).map(it => it.split(' ')[0])]", { true, Json.array({ "offline" }) })
    it.server:suspend()
    it:reload()
    it:reload()
    it:line("home.md", "cosmic -e 'print(6 * 7)'")
    it:text("+cosmic", "42")
    it:is("the bar has the color of the tag", "document.querySelector('meta[name=theme-color]').content", "rgb(16, 16, 16)")
    assert(it.server:resume())
    it:reload()
  end, false, true)
end
