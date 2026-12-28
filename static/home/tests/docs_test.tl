--- The documentation of cosmic as files, and its app.

local Desk = require("tests.desk")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.txt", letters = "r" }, { path = "lib", letters = "r" }, { path = "practice", letters = "r" }, { path = "settings.txt", letters = "r" }, { path = "shortcuts.txt", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "style.css", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.txt", letters = "r" } }, loopback = { "127.0.0.1" } }

local function test_docs_finds_opens_and_links_pages()
  Desk.run(function(desk)
    local docs = desk.home:gsub("/home$", "/docs")
    desk:line("home.md", "Docs")
    desk:follow("+Docs", "Modules")
    desk:text(docs .. "/modules.md", "cosmic.fs")
    -- A typed line is a search, and shows its results.
    desk:line("+Docs", "Fs.read")
    desk:wait("the place of Fs.read", function(): true?
      return if desk:held(docs .. "/cosmic.fs.md"):find("^#+ .*Fs%.read") ~= nil then true else nil end
    end)
    -- Another page takes the same window.
    local count = #desk:ids()
    desk:line("home.md", "Docs Clock.sleep")
    desk:text(docs .. "/cosmic.clock.md", "Clock.sleep")
    assert(#desk:ids() == count, desk:picture())
    -- An example opens as a file of the person, and runs.
    desk:line("home.md", "Docs String.trim")
    desk:drawn(docs .. "/cosmic.string.md", "!Docs --try")
    desk:line("home.md", "Docs --try cosmic.string.trim")
    local out = desk:over("try/+cosmic").body
    assert(out:find("v1.2.3", 1, true) ~= nil and out:find("exit ", 1, true) == nil, out)
    assert(desk:file("try/string-trim.tl") ~= nil, desk:picture())
  end, { docs = true })
end
