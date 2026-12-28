local Json = require("cosmic.json")
local Page = require("tests.page")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, loopback = { "127.0.0.1" }, env = { "PATH", "HOME", "COSMIC_BROWSER" }, requires = { "env:COSMIC_BROWSER" } }

--- The color of the page, and that of the tags.
local COLORS <const> = "[getComputedStyle(document.documentElement).backgroundColor, getComputedStyle(its.window('home.md').querySelector('.line')).backgroundColor]"

--- Back and Forward go to a window that was closed, and to its place in the text, also after a reload.
local function test_back_and_forward()
  Page.run({}, function(it: Page)
    it:line("home.md", "seq 1 500 > a.txt; echo made")
    it:text("+seq", "made")
    it:line("home.md", "a.txt:300")
    it:is("line 300", "its.field('a.txt')?.scrollTop > 3000", true)
    it:still()
    local place = it:get("Math.round(its.field('a.txt').scrollTop)")
    it:press("Escape")
    it:js("history.back()")
    it:is("back", "its.current()", "home.md")
    it:command("a.txt", "Del")
    it:is("closed", "!!its.window('a.txt')", false)
    it:js("history.forward()")
    it:is("forward, at the same place", "Math.round(its.field('a.txt')?.scrollTop)", place)
    it:is("the window", "its.current()", "a.txt")
    it:reload()
    it:is("after a reload", "Math.round(its.field('a.txt')?.scrollTop)", place)
    it:js("history.back()")
    it:is("back after a reload", "its.current()", "home.md")
  end)
end

--- The style of the person's file, at once and before the program runs, and `?plain` without it.
local function test_the_style_of_the_person()
  Page.run({}, function(it: Page)
    it:is("the first style", COLORS, { "rgb(10, 10, 10)", "rgb(23, 23, 23)" })
    local GUIDE <const> = "guide/11-your-page.md"
    it:click(it:part("home.md", "a", "Your page"))
    it:click(it:part(GUIDE, "a", "Acme"))
    it:is("Acme", COLORS, { "rgb(255, 255, 234)", "rgb(234, 255, 255)" })
    it:click(it:part(GUIDE, "a", "Day and night"))
    it:is("by day", COLORS .. "[0]", "rgb(255, 255, 244)")
    assert(it.page:send("Emulation.setEmulatedMedia", { features = Json.array({ { name = "prefers-color-scheme", value = "dark" } }) }))
    it:is("by night", COLORS .. "[0]", "rgb(17, 17, 17)")
    it:click(it:part(GUIDE, "a", "Acme"))
    it:is("Acme again", COLORS .. "[0]", "rgb(255, 255, 234)")
    assert(it.page:send("Page.addScriptToEvaluateOnNewDocument", { source = "addEventListener('DOMContentLoaded', () => requestAnimationFrame(() => { globalThis.first = [getComputedStyle(document.documentElement).backgroundColor, !!document.querySelector('.window .body h1')]; }))" }))
    it:reload()
    it:is("before the program runs", "globalThis.first", { "rgb(255, 255, 234)", false })
    it:put("theme.tl", 'local Host = require("lib.host")\nlocal theme: Host.Theme = { colors = { paper = "#123456" }, sizes = { size = 22, mono_size = 18 } }\nreturn theme\n')
    it:is("the person's own", "[" .. COLORS .. "[0], getComputedStyle(document.querySelector('.body')).fontSize, getComputedStyle(document.querySelector('.tag')).fontSize]", { "rgb(18, 52, 86)", "22px", "18px" })
    it:go("?plain")
    it:is("?plain", COLORS .. "[0]", "rgb(10, 10, 10)")
    it:go()
    it:is("and back", COLORS .. "[0]", "rgb(18, 52, 86)")
  end)
end

--- A new version of the site gives the home folder its files, and leaves those that the person changed.
local function test_an_update_of_the_home_folder()
  Page.run({}, function(it: Page)
    it:line("home.md", "sed -i 's/# Count/# MINE/' apps/Counter/main.tl; echo old > apps/win/x.tl; echo old > .made/apps/win/x.tl; echo -n old > lib/app.tl; echo -n old > .made/lib/app.tl; echo 'win write page/status started' > start.sh; echo k")
    it:text("+sed", "k\n")
    it:line("home.md", "mkdir -p .config/cosmic; echo '{\"anthropic\":\"x\"}' > .config/cosmic/agent-keys.json; echo 'agent: model haiku' > .config/cosmic/settings; echo 'agent: model opus   # cheap' >> settings.txt; echo 'agent: model sonnet' >> settings.txt; rm -r apps/plumb; echo old > .made/agent.md; echo old > agent.md; echo mine > themes/day-night.tl; mv words.txt words; cp words .made/words; rm .made/words.txt; echo 'foo: bar' >> words; cp kinds.txt kinds; mv .made/kinds.txt .made/kinds; rm kinds.txt; echo k")
    it:text("+mkdir", "k\n")
    it:restart()
    it:is("start.sh", "its.status('page')", "started")
    it:line("home.md", "head -c 3 lib/app.tl; echo; cat keys.json; ls apps/win apps/plumb; cat settings.txt themes/day-night.tl; head -c 13 agent.md; echo; tail -1 words.txt; ls -d kinds.txt kinds words; echo end")
    it:text("+head", "end\n")
    it:is("the files", "(text => [text.includes('key:api.anthropic.com'), text.startsWith('---\\n'), text.includes('x.tl'), text.includes('agent: model haiku   # cheap'), text.includes('sonnet'), text.includes('mine'), text.includes('You work with'), text.includes('foo: bar'), /^kinds.txt$/m.test(text), /^(kinds|words)$/m.test(text)])(its.field('+head').value)", { true, true, false, true, false, true, true, true, true, false })
    it:line("home.md", "Counter")
    it:text("+Counter", "MINE")
  end)
end

--- A changed program of the windows runs after a reload. If it is broken, the page says so and starts with the original files.
local function test_a_broken_program_of_the_windows()
  Page.run({}, function(it: Page)
    it:line("home.md", "sed -i 's/Move: write the number/Mine: write the number/' apps/windows/main.tl; echo 'x (' >> apps/windows/main.tl; echo k")
    it:text("+sed", "k\n")
    assert(it.page:reload())
    it:is("the page says so", "/ended with/.test(document.body.innerText)", true)
    it:click("a, button", { text = "Start with the original files" })
    it:ready()
    it:is("the address", "location.search", "?plain")
    it:line("home.md", "sed -i '$d' apps/windows/main.tl; echo mended")
    it:text("+sed", "mended")
    it:go()
    local said = it:sh("win write home.md/ctl 'move x'")
    assert(said:find("Mine: write the number", 1, true) ~= nil, "the program of the person: " .. said)
  end)
end
