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
    assert(it.page:send("Emulation.setEmulatedMedia", { features = Json.array({ { name = "prefers-color-scheme", value = "light" } }) }))
    it:is("the first style", COLORS, { "rgb(10, 10, 10)", "rgb(23, 23, 23)" })
    local GUIDE <const> = "/use/guide/11-your-page.md"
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
    it:put("theme.tl", 'local Host = require("lib.host")\nlocal theme: Host.Theme = { colors = { paper = "#123456" }, sizes = { size = 22, mono_size = 18 }, rendered = { h1 = 2 } }\nreturn theme\n')
    it:is("the person's own", "[" .. COLORS .. "[0], getComputedStyle(document.querySelector('.body')).fontSize, getComputedStyle(document.querySelector('.tag')).fontSize, getComputedStyle(document.querySelector('.body h1')).fontSize, getComputedStyle(document.querySelector('.body h1')).marginBottom]", { "rgb(18, 52, 86)", "22px", "18px", "44px", "13.2px" })
    it:go("?plain")
    it:is("?plain", COLORS .. "[0]", "rgb(10, 10, 10)")
    it:go()
    it:is("and back", COLORS .. "[0]", "rgb(18, 52, 86)")
  end)
end

--- A changed program of the windows runs after a reload. If it is broken, the page says so and starts with the original files.
local function test_a_broken_program_of_the_windows()
  Page.run({}, function(it: Page)
    it:line("home.md", "cp -r /original/apps/windows apps; sed -i 's/Move: write a place/Mine: write a place/' apps/windows/commands.tl; echo 'x (' >> apps/windows/commands.tl; echo k")
    it:text("+cp", "k\n")
    assert(it.page:reload())
    it:is("the page says so", "/ended with/.test(document.body.innerText)", true)
    it:click("a, button", { text = "Start with the original files" })
    it:ready()
    it:is("the address", "location.search", "?plain")
    it:line("home.md", "sed -i '$d' apps/windows/commands.tl; echo mended")
    it:text("+sed", "mended")
    it:go()
    local said = it:sh("echo move > " .. it:files("home.md") .. "/ctl")
    assert(said:find("Mine: write a place", 1, true) ~= nil, "the program of the person: " .. said)
  end)
end

--- One of an older version drew on its standard output.
local function test_an_old_program_of_the_windows()
  Page.run({}, function(it: Page)
    it:line("home.md", [[mkdir -p apps/windows; printf '%s\n' 'local Clock = require("cosmic.clock")' "print('{\"kind\":\"ready\"}')" 'assert(Clock.sleep(Clock.minutes(9)))' > apps/windows/main.tl; echo k]])
    it:text("+mkdir", "k\n")
    assert(it.page:reload())
    it:is("the page says so", "/is of an older version/.test(document.body.innerText)", true)
  end)
end

--- The page and its worker tell what they are.
local function test_info_has_the_facts_of_the_page()
  Page.run({}, function(it: Page)
    it:line("home.md", "Info")
    it:text("+Info", "Nothing of this was sent")
    it:is("the facts", "[/App: page, http/, /Version: [0-9a-f]{12}/, /Browser: \\w+ \\d+/, /Disk: .* used, .* free, not locked/, /Keys: none/, /Tailnet: off/].map(one => one.test(its.text('+Info')))", { true, true, true, true, true, true })
  end)
end
