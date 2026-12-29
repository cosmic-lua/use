local Json = require("cosmic.json")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The pages of the documentation (site/pages.tl) need no script and do not load cosmic. A name without a page leads to its place, or the page says
--- that there is none.
local function test_the_documentation()
  Page.run({}, function(it: Page)
    local page = it.page
    local function go(path: string) assert(page:go(it.url .. path)) end
    assert(page:send("Emulation.setScriptExecutionDisabled", { value = true }))
    for _, one in ipairs({
        { "docs", "Library", "cosmic.csv" }, { "docs/cosmic.csv", "cosmic.csv", "Csv.decode" }, { "errors/nil_not_allowed", "Nil is its own type", "How to fix it" },
        { "guides/sql", "SQL", "SQLite" }, { "help/test", "cosmic test", "--bail" },
    }) do
      go(one[1]!)
      it:is(one[1]!, "document.querySelector('h1').textContent", one[2]!)
      it:is(one[1]!, "document.querySelector('main').textContent.includes(" .. assert(Json.encode(one[3]!)) .. ")", true)
      it:is(one[1]! .. ".md", "await fetch(location.pathname + '.md').then(async it => [it.status, (await it.text()).startsWith('# ')])", { 200, true })
    end
    it:is("the source of an example", "await fetch('/try/cosmic.csv.decode.txt').then(async it => [it.status, (await it.text()).startsWith('local Csv')])", { 200, true })
    assert(page:send("Emulation.setScriptExecutionDisabled", { value = false }))
    go("docs/cosmic.csv")
    it:pause()
    it:is("a page asks for its own files alone", "performance.getEntriesByType('resource').some(it => /\\.wasm$|\\/app\\.js$|names\\.json$/.test(it.name))", false)
    -- The search.
    it:click("#search")
    it:type("csv dec")
    it:is("what it finds", "!!document.querySelector('#found a')", true)
    it:press("Enter")
    local function at(what: string, path: string)
      it:is(what, "location.pathname + location.hash", path)
    end
    at("the first result", "/docs/cosmic.csv#Csv.decode")
    -- Names without a page.
    go("docs/Csv.decode")
    at("a name of a module", "/docs/cosmic.csv#Csv.decode")
    go("errors/nil")
    it:is("a part of a name", "[!!document.querySelector('#found.lost a[href=\"/errors/nil_not_allowed\"]'), document.querySelector('#found').textContent.startsWith('Nothing here is called nil.')]", { true, true })
    go("docs/%3Cb%3Ex")
    it:is("a name with signs of HTML", "document.querySelector('#found.lost p')?.textContent", "Nothing here is called <b>x.")
    -- A module's name may end as a file's does.
    for _, name in ipairs({ "cosmic.html", "cosmic.template.html", "cosmic.template" }) do
      go("docs/" .. name)
      it:is(name, "[document.querySelector('h1').textContent, location.pathname]", { name, "/docs/" .. name })
    end
    go("docs/cosmic.csv.html")
    at("the name of a file", "/docs/cosmic.csv")
    go("docs/")
    at("a slash at the end", "/docs")
  end, true)
end
