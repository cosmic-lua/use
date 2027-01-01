local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Page = require("tests.page")
local Server = require("cosmic.http.server")
local String = require("cosmic.string")
local Test = require("cosmic.test")
local Browser = require("cosmic.browser")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- A person can leave during the first start, at each step of it.
local function test_a_person_leaves_during_the_first_start()
  for _, step in ipairs({ "true", "!!document.querySelector('.column')", "!!document.querySelector('.window')" }) do
    Page.run({}, function(it: Page)
      assert(it.page:go(it.url))
      it:is("a step of the start", step, true)
      it:reload()
      it:is("no program ended", "/ended with status/.test(document.body.textContent)", false)
    end, true)
  end
end

--- A page without height, and links with unusual names.
local function test_a_low_page_and_odd_links()
  Page.run({}, function(it: Page)
    assert(it.page:resize(1000, 30))
    it:line("home.md", "printf '# links\\n\\n[one](foo%%0Arun%%20touch%%20gone)\\n\\n[two](100%%.md)\\n' > links.md; echo percent > 100%.md; plumb links.md; echo made")
    it:text("+printf", "made")
    assert(it.page:resize(1000, 700))
    it:click(it:part("links.md", "a", "one"))
    it:click(it:part("links.md", "a", "two"))
    it:window("100%.md")
    it:is("a link runs no command", "[!!its.window('+touch'), /ended with status/.test(document.body.textContent)]", { false, false })
  end)
end

--- A reload keeps what runs, and `Restart` ends it.
local function test_a_reload_keeps_what_runs()
  Page.run({}, function(it: Page)
    it:line("home.md", "sh -c 'n=0; while true; do n=$((n+1)); echo n$n; sleep 0.2; done'")
    it:text("+sh", "n3\n")
    local COUNT <const> = "Number(its.text('+sh').match(/n(\\d+)/g)?.at(-1).slice(1) ?? 0)"
    it:reload()
    local some = assert(Json.integer_of(it:get(COUNT)))
    assert(some >= 3, tostring(some))
    it:is("it goes on", COUNT .. " > " .. tostring(some + 2), true)
    it:restart()
    it:is("Restart ends it", "!its.window('+sh') || its.over('+sh')", true)
  end)
end

--- `Restart` starts a program again that said how it goes on, and a shell in its folder.
local function test_programs_go_on_after_a_restart()
  Page.run({}, function(it: Page)
    it:line("home.md", "Counter 3 2")
    it:click(it:part("+Counter", "a", "More"))
    it:is("the count", "/Count: 5/.test(its.text('+Counter'))", true)
    it:sh("mkdir proj")
    it:line("home.md", "cd proj; win")
    it:text("proj/+win", "$ ")
    it:restart()
    it:is("the count goes on", "/Count: 5/.test(its.text('+Counter'))", true)
    it:click(it:part("+Counter", "a", "More"))
    it:is("the next count", "/Count: 7/.test(its.text('+Counter'))", true)
    it:is("the shell", "its.text('proj/+win').trim()", "$")
  end)
end

--- The addresses of the site: an example of the documentation that runs in the page, and one of the earlier desktop.
local function test_addresses()
  Page.run({}, function(it: Page)
    it:go("try/cosmic.csv.decode")
    it:is("the example", "its.names().some(it => /try\\/.*csv.*decode/i.test(it))", true)
    it:is("the address of the page", "location.pathname + location.search", "/")
    it:go("your/desk")
    it:is("an address of the earlier desktop", "location.pathname", "/")
  end, true)
end

--- What a first visit waits for. The programs of a start come compiled (site/builds.tl), and the parts of cosmic that they use come first and all at
--- once (`FIRST` in site/made.tl). A program waits for each other part that it reads, for one after the other. This counts those.
local function test_a_first_visit_waits_for_few_parts()
  Page.run({}, function(it: Page)
    -- The worker loads the parts by fetch, and a program that waits for one uses an XMLHttpRequest. The fetches of the
    -- parts after the start wait here for the message `drawn`, so all other requests for these parts come from programs.
    local MARK <const> = [[
      const PART = /program\/(\d+)\.wasm/, real = self.fetch, drawn = new Promise(done => { new BroadcastChannel('drawn').onmessage = done; });
      self.fetch = async (what, ...more) => { if (Number(PART.exec(what.url ?? what)?.[1] ?? 0) >= FIRST) await drawn; return real(what, ...more); };
    ]]
    local first, late = 0, 0
    assert(it.page:answer("*/host.mjs", function(request: Browser.Request): Browser.Reply?
      -- offline.js keeps the file as it is, and refuses a changed one.
      if String.ends_with(request.headers["Referer"] or request.headers["referer"] or "", "/offline.js") then
        return nil
      end
      local folder = "o/site" .. assert(request.url:match("^https?://[^/]+(/.*)host%.mjs$"))
      first = assert(Json.integer_of(assert(Json.decode_object(assert(Fs.read(folder .. "program/index.json"))))["start"]))
      return { headers = { ["Content-Type"] = "text/javascript" }, body = MARK:gsub("FIRST", tostring(first)) .. assert(Fs.read(folder .. "host.mjs")) }
    end))
    -- offline.js loads all parts, to keep them.
    it.asked = function(request: Server.Request)
      local part = request.path:match("/program/(%d+)%.wasm$")
      if part ~= nil and not String.ends_with(request.headers["referer"] or "", "/offline.js") and assert(math.tointeger(tonumber(part))) >= first then
        late = late + 1
      end
    end
    it:go()
    it.asked = nil
    it:js("new BroadcastChannel('drawn').postMessage('')")
    -- Two of the seven hold the names of the modules of cosmic. A start looks up `apps.windows.main` in one and `lib.win` in the other.
    assert(first > 1 and late <= 7, "a start loads " .. tostring(first) .. " parts, and waits for " .. tostring(late) .. " more")
    assert(#it.page.console == 0, it.page.console[1])
  end, true, true)
end
