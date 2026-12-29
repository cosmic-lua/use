local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The search of the documentation, and a name without a page, which leads to its place, or the page says that there is none. The pages themselves are
--- in site_test.tl.
local function test_the_search_of_the_documentation()
  Page.run({}, function(it: Page)
    local function go(path: string) assert(it.page:go(it.url .. path)) end
    go("docs/cosmic.csv")
    it:pause()
    it:is("a page asks for its own files alone", "performance.getEntriesByType('resource').some(it => /\\.wasm$|\\/app\\.js$|names\\.json$/.test(it.name))", false)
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
    go("docs/cosmic.html")
    at("a module that ends as a file", "/docs/cosmic.html")
    go("docs/cosmic.csv.html")
    at("the name of a file", "/docs/cosmic.csv")
  end, true)
end
