local Clock = require("cosmic.clock")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The text of the shell, and whether the cursor is at its end and the end is in view.
local ENDS <const> = "(it => [document.activeElement === it, it.selectionStart === it.value.length, it.scrollHeight - it.scrollTop - it.clientHeight < 3])(its.field('+win'))"

local function shell(it: Page)
  -- The first start takes longer than the 5 s in which a new window may take the focus, if the machine has too much work.
  it:line("home.md", "win")
  it:text("+win", "$ ")
  it:command("+win", "Del")
  it:is("closed", "!!its.window('+win')", false)
  it:line("home.md", "win")
  it:text("+win", "$ ")
  it:is("the cursor is in the new shell", "document.activeElement === its.field('+win')", true)
end

--- Waits until the text of the shell ends with `text`.
local function ends(it: Page, text: string)
  it:is("the end of the shell", "its.field('+win').value.slice(-" .. tostring(#text) .. ")", text)
end

--- A person types in a shell while it prints.
local function test_type_in_a_shell()
  Page.run({}, function(it: Page)
    shell(it)
    it:type("for n in $(seq 40); do echo line $n; sleep 0.05; done")
    it:press("Enter")
    it:text("+win", "line 3\n")
    for letter in ("echo typed"):gmatch(".") do
      it:type(letter)
      assert(Clock.sleep(Clock.ms(60)))
    end
    ends(it, "line 40\n$ echo typed")
    it:is("the window follows its end, with the cursor", ENDS, { true, true, true })
    it:press("Enter")
    ends(it, "$ echo typed\ntyped\n$ ")
    -- Enter in a line above runs it at the end.
    it:js("(it => { const at = it.value.indexOf('$ echo typed') + 4; it.setSelectionRange(at, at); })(its.field('+win'))")
    it:press("Enter")
    ends(it, "$ echo typed\ntyped\n$ echo typed\ntyped\n$ ")
    it:is("the cursor goes there", ENDS, { true, true, true })
    it:type("echo runs; sleep 100")
    it:press("Enter")
    ends(it, "$ echo runs; sleep 100\nruns\n")
    it:hit("Stop")
    it:is("Stop gives a prompt", "/\\nruns\\n[^]*\\$ $/.test(its.field('+win').value)", true)
    -- Output does not break the word of an input method.
    it:click(it:part("+win", "textarea"))
    it:js("(it => it.setSelectionRange(it.value.length, it.value.length))(its.field('+win'))")
    it:type("sleep 1; echo came")
    it:press("Enter")
    it:is("the line runs", "its.field('+win').value.endsWith('echo came\\n')", true)
    assert(it.page:send("Input.imeSetComposition", { text = "にほ", selectionStart = 2, selectionEnd = 2 }))
    -- The output waits for the end of the word.
    assert(Clock.sleep(Clock.ms(1500)))
    it:is("the word stays", "its.field('+win').value.split('echo came\\n')[1]", "にほ")
    assert(it.page:send("Input.imeSetComposition", { text = "にほん", selectionStart = 3, selectionEnd = 3 }))
    assert(it.page:send("Input.insertText", { text = "日本" }))
    it:is("the word is there once", "its.field('+win').value.split('echo came\\n')[1]", "came\n$ 日本")
  end)
end

--- Tab completes a word in a tag, and the cursor is then at its end.
local function test_tab_in_a_tag()
  Page.run({}, function(it: Page)
    it:sh("mkdir d; touch d/plan.md d/plane.md")
    local AT <const> = "(() => { const {focusNode, focusOffset} = getSelection(); return its.tag('home.md').contains(focusNode) && its.tag('home.md').textContent.split('| ')[1] + (focusOffset === focusNode.length ? '' : ` ${focusOffset}`); })()"
    it:js("its.put('home.md', 'cat d/p')")
    it:press("Tab")
    it:is("what both have", AT, "cat d/plan")
    it:press("Tab")
    it:is("the first", AT, "cat d/plan.md")
    it:press("Escape")
    it:is("Escape brings back the word", AT, "cat d/p")
    it:press("Tab")
    it:is("again", AT, "cat d/plan")
    it:click(it:part("home.md", ".status a", "plane.md"))
    it:is("a press on a match", AT, "cat d/plane.md ")
    it:is("the list is gone", "!!its.window('home.md').querySelector('.status a[href^=\"!Complete\"]')", false)
    it:press("Shift+Tab")
    it:is("without a completion, Shift+Tab leaves the tag", "document.activeElement === its.tag('home.md')", false)
  end)
end

--- With `?new`, the machine ends with the page: nothing stays in the browser, and the other machine is as before.
local function test_a_new_machine()
  local STORED <const> = "(await (async () => { const files = []; const walk = async (at, name) => { for await (const [one, it] of at.entries()) if (it.kind === 'directory') await walk(it, name + one + '/'); else files.push(name + one + ' ' + (await it.getFile()).size); }; await walk(await navigator.storage.getDirectory(), ''); return [...files, ...Object.keys(localStorage), ...await caches.keys(), ...(await indexedDB.databases()).map(it => it.name)].sort().join(); })())"
  Page.run({}, function(it: Page)
    it:go("?new")
    it:is("nothing is stored", STORED, "")
    it:is("the page says so", "document.querySelector('.page > .line').textContent.includes('New: not saved')", true)
    it:put("a.txt", "new")
    it:pause()
    it:is("still nothing", STORED, "")
    it:line("page", "Lock")
    it:is("Lock", "its.status('page')", "Nothing to lock")
    it:reload()
    it:line("home.md", "cat a.txt; echo looked")
    it:text("+cat", "looked")
    it:is("a reload has no file", "its.text('+cat').includes('new')", false)
    -- The machine that the browser keeps.
    it:go()
    it:put("b.txt", "kept")
    it:go("?new")
    it:put("c.txt", "new")
    assert(it:sh("ls a.txt b.txt c.txt 2>/dev/null") == "c.txt", "a new machine has no file of the other one")
    it:go()
    assert(it:sh("ls a.txt b.txt c.txt 2>/dev/null") == "b.txt", "and the other one is as before")
  end, true)
end

--- `/~NAME` has files, keys and a lock of its own, beside those of `/` in the browser.
local function test_an_environment_of_its_own()
  local STORES <const> = "(await (async () => { const names = []; for await (const name of (await navigator.storage.getDirectory()).keys()) names.push(name); return names.sort(); })())"
  Page.run({}, function(it: Page)
    it:passkeys()
    it:go()
    it:put("a.txt", "first")
    it:go("~work")
    it:is("the address stays", "[location.pathname, document.title]", { "/~work", "work - cosmic" })
    assert(it:sh("ls a.txt 2>/dev/null; echo none") == "none", "it has no file of the other one")
    it:put("b.txt", "work")
    it:go("~My%20place/?a=1")
    it:is("another sign becomes a -", "location.pathname + location.search", "/~my-place?a=1")
    assert(it:sh("ls a.txt b.txt 2>/dev/null; echo none") == "none", "a third one")
    -- `Switch` lists them, and opens one without a new address by hand.
    it:line("page", "Switch")
    it:text("+Switch", "my-place")
    it:is("this one has no link", "[...its.window('+Switch').querySelectorAll('.body a')].map(one => one.textContent)", { "/", "work" })
    it:line("page", "Switch My place")
    it:is("it is open", "its.status('page')", "This environment is open already")
    it:line("page", "Switch work")
    it:is("the address of the other one", "location.pathname", "/~work")
    it:ready()
    -- Two of them can be open at the same time.
    it:js("() => { globalThis.second = open('/', 'second'); }")
    it:is("a second tab", "!!second.document.querySelector('.window .body h1')", true)
    it:js("() => { second.close(); }")
    it:line("page", "Lock")
    it:is("a passkey", "/The passkey is created/.test(document.body.innerText)", true)
    it:line("page", "Lock")
    it:is("Locking", "its.tag('page')?.textContent.trim()", "Locking")
    it:ready()
    it:is("its own stores", STORES, { "keys", "keys-locked~work", "keys~my-place", "locked.json~work", "locked~work", "machine", "machine~my-place" })
    it:reload()
    assert(it:sh("cat b.txt") == "work", "a reload unlocks it")
    local used = it:get("localStorage.passkey")
    it:go()
    assert(it:sh("ls a.txt b.txt 2>/dev/null") == "a.txt", "and the other one is as before")
    it:line("page", "Lock")
    it:is("Locking", "its.tag('page')?.textContent.trim()", "Locking")
    it:ready()
    it:is("one passkey locks both", "[localStorage.passkey, ...await Promise.all(['locked.json', 'locked.json~work'].map(async name => JSON.parse(await (await (await (await navigator.storage.getDirectory()).getFileHandle(name)).getFile()).text()).id))]", { used, used, used })
    -- A power failure can lose the file that names the passkey.
    it:js("async () => { delete localStorage.passkey; await (await navigator.storage.getDirectory()).removeEntry('locked.json~work'); }")
    it:go("~work")
    assert(it:sh("cat b.txt") == "work", "and also without its mark")
  end, true)
end
