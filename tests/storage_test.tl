local Browser = require("cosmic.browser")
local Json = require("cosmic.json")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

local HEADERS <const>: {string: string} = { ["access-control-allow-origin"] = "*", ["access-control-allow-headers"] = "*", ["content-type"] = "text/plain" }

--- The names of what the browser stores for the page.
local NAMES <const> = "(await (async () => { const all = []; for await (const [name] of (await navigator.storage.getDirectory()).entries()) all.push(name); return all.sort(); })())"

--- The program that asks `host` for `path` with the header `name`, and prints the status.
local function asks(host: string, path: string, name: string, value: string): string
  return "local Http = require(\"cosmic.http\")\nlocal got, why = Http.request(\"GET\", \"https://" .. host .. path .. "\", { headers = { [\"" .. name .. "\"] = \"" .. value .. "\" }, timeout_ns = 9000000000 })\nprint(if got ~= nil then \"answered\" else tostring(why) end)\n"
end

--- A key stays outside the files that programs see, and goes to its own host alone.
local function test_keys_go_to_their_host_alone()
  local KEY <const>, OLD <const>, HOST <const> = "AIzaSyA0123456789abcdefghijk", "sk-ant-old0123456789", "generativelanguage.googleapis.com"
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
    it:put("keys.json", '{"anthropic":"' .. OLD .. '"}')
    it:restart()
    it:line("home.md", "Gemini")
    local SECRET <const> = "its.window('+Gemini')?.querySelector('input.secret')"
    it:is("the field of the key", "!!" .. SECRET, true)
    it:click(it:part("+Gemini", "input.secret"))
    it:type(KEY)
    it:press("Enter")
    it:text("+Gemini", "answers here")
    it:line("home.md", "cat keys.json; echo; grep -rlE 'AIza[S]yA0|sk-ant-ol[d]' /home /tmp /use 2>/dev/null; echo searched")
    it:text("+cat", "searched")
    it:is("the names of the keys, and no file with one", "(text => [text.includes('key:" .. HOST .. "'), text.includes('key:api.anthropic.com'), /}\\s+searched/.test(text)])(its.field('+cat').value)", { true, true, true })
    local count = 0
    local function ask(host: string, path: string, name: string, value: string): string
      got = {}
      count = count + 1
      it:put("a.tl", asks(host, path, name, value))
      it:line("home.md", "cosmic a.tl; echo asked " .. tostring(count))
      it:text("+cosmic", "asked " .. tostring(count))
      it:over("+cosmic")
      return table.concat(got, ", ")
    end
    local function is(wanted: string, came: string) assert(came == wanted, came) end
    is(HOST .. " " .. KEY, ask(HOST, "/v1/x", "x-goog-api-key", "key:" .. HOST))
    is("api.anthropic.com " .. OLD, ask("api.anthropic.com", "/v1/x", "x-api-key", "key:api.anthropic.com"))
    is("evil.example Bearer key:" .. HOST, ask("evil.example", "/", "authorization", "Bearer key:" .. HOST))
    is(HOST .. " key:" .. HOST, ask(HOST, "/v1/x", "x-title", "key:" .. HOST))
    assert(ask(HOST, "/away", "x-goog-api-key", "key:" .. HOST):find("evil", 1, true) == nil, table.concat(got, ", "))
    it:reload()
    is(HOST .. " " .. KEY, ask(HOST, "/v1/x", "x-goog-api-key", "key:" .. HOST))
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
    it:js("async () => { const file = await (await navigator.storage.getDirectory()).getFileHandle('keys.json', {create: true}), to = await file.createWritable(); await to.write('{\"api.anthropic.com\":\"sk-ant-REAL\"}'); await to.close(); }")
    it:reload()
    it:put("ask.tl", asks("api.anthropic.com", "/v1/x", "x-api-key", "key:api.anthropic.com"))
    local said = it:sh("cosmic ask.tl")
    assert(#signed == 1 and signed[1] == "sk-ant-REAL", said .. table.concat(signed, " "))
    it:sh("echo mine > kept; cosmic -e 'assert(require(\"cosmic.fs\").write(\"big\", string.rep(\"\\0\\1\\255x\", 5000000)))'")
    local sum = it:sh("sha256sum big kept")
    assert(sum:find("kept", 1, true) ~= nil, sum)
    -- The first time only creates the passkey, which a password manager may still have to store.
    it:line("page", "Lock")
    it:is("it says what comes next", "/The passkey is created/.test(document.body.innerText)", true)
    it:is("it did not ask yet, and nothing changed", "[localStorage.asks, ..." .. NAMES .. "]", { "create ", "keys.json", "machine" })
    -- The ask fails: the passkey is not stored yet, or the person ends it.
    it:js("() => { localStorage.refuses = 'yes'; }")
    it:line("page", "Lock")
    it:is("not locked", "/Not locked/.test(document.body.innerText)", true)
    it:is("nothing changed", NAMES, { "keys.json", "machine" })
    it:is("it made no other passkey", "localStorage.asks", "create get ")
    -- The page is left while it copies.
    it:js("() => { delete localStorage.refuses; }")
    it:line("page", "Lock")
    it:is("a copy begins", NAMES .. ".includes('locked')", true)
    assert(it.page:reload())
    it:ready()
    it:is("a cut lock is taken back", NAMES, { "keys.json", "machine" })
    assert(it:sh("sha256sum big kept") == sum)
    it:js("() => { delete localStorage.asks; globalThis.same = true; }")
    it:line("page", "Lock")
    it:is("Locking", "its.tag('page').textContent.trim()", "Locking")
    it:ready()
    -- The lock that was cut short has made the passkey.
    it:is("it asked for the same passkey and did not load again", "[localStorage.asks, globalThis.same]", { "get ", true })
    it:is("only the locked store", NAMES, { "keys.json", "locked", "locked.json" })
    it:line("page", "Lock new")
    it:is("no other passkey for locked files", "[/locked already/.test(document.body.innerText), localStorage.asks]", { true, "get " })
    assert(it:sh("sha256sum big kept") == sum)
    -- Two tabs must not use one store.
    it:js("() => { globalThis.second = open(location.href, 'second'); }")
    it:is("a second tab says why", "/open in another tab/.test(second.document.body?.innerText ?? '')", true)
    it:js("() => { second.close(); }")
    it:is("the keys are sealed", "await (async () => { const text = await (await (await (await navigator.storage.getDirectory()).getFileHandle('keys.json')).getFile()).text(); return [text.startsWith('cosmic keys 1'), text.includes('REAL')]; })()", { true, false })
    it:sh("cosmic ask.tl")
    assert(#signed == 2 and signed[2] == "sk-ant-REAL", table.concat(signed, " "))
    it:js("() => { delete localStorage.asks; }")
    it:reload()
    it:is("a load asks once", "localStorage.asks", "get ")
    -- An old store that is left is removed, and the page says that it is locked.
    it:js("async () => { await (await navigator.storage.getDirectory()).getDirectoryHandle('machine', {create: true}); localStorage.refuses = 'yes'; }")
    it:line("page", "Lock")
    it:is("it says", "document.body.innerText.split('\\n').filter(Boolean).slice(0, 2)", { "Locked", "Unlock" })
    it:is("what was left is gone", NAMES, { "keys.json", "locked", "locked.json" })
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

--- An app on a home screen: its manifest, and a start without a network. Its cache takes the place of those of the earlier desktop.
local function test_the_app_starts_without_a_network()
  Page.run({}, function(it: Page)
    local manifest = assert(it.page:send("Page.getAppManifest"))
    assert(assert(Json.decode_object(assert(Json.string_of(manifest["data"]))))["start_url"] == "/?app")
    it:line("home.md", "echo one")
    it:text("+echo", "one")
    -- What the earlier service workers kept goes.
    it:js("async () => { for (const name of ['desk-0123456789', 'use-0123456789', 'voice']) await (await caches.open(name)).put('/', new Response('an earlier page')); }")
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
