--- The documentation of cosmic as files, and its app, which finds the `README` of each service too.

local Desk = require("tests.desk")
local Fs = require("cosmic.fs")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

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
    desk:line("home.md", "Docs Clock.sleep")
    desk:text(docs .. "/cosmic.clock.md", "Clock.sleep")
    -- An example opens as a file of the person, and runs.
    desk:line("home.md", "Docs String.trim")
    desk:drawn(docs .. "/cosmic.string.md", "!Docs --try")
    desk:line("home.md", "Docs --try cosmic.string.trim")
    local out = desk:over("try/+cosmic").body
    assert(out:find("v1.2.3", 1, true) ~= nil and out:find("exit ", 1, true) == nil, out)
    assert(desk:file("try/string-trim.tl") ~= nil, desk:picture())
    -- In a page of the documentation, a word that names no page opens nothing.
    local page = docs .. "/cosmic.clock.md"
    desk:select(page, "")
    desk:ctl(page, "look " .. tostring(desk:place(page, "Clock.sleep")))
    desk:wait("the place of Clock.sleep", function(): true?
      return if desk:held(page):find("^#+ .*Clock%.sleep") ~= nil then true else nil end
    end)
    for _, name in ipairs({ "Clock.sleep", "cosmic.clock" }) do
      assert(desk:has(docs .. "/" .. name) == nil and desk:has("+Errors") == nil, desk:picture())
    end
  end, { docs = true })
end

local function test_each_service_explains_itself()
  Desk.run(function(desk)
    -- The services start after the windows.
    desk:line("home.md", "until ls /mnt/bugs/index /mnt/marks/index /mnt/agent/README /mnt/github/README /mnt/plumb/README > /dev/null 2>&1; do sleep 0.1; done; head -n 1 /mnt/*/README > heads; cat /mnt/*/README > all; echo ready")
    desk:text("+until", "ready")
    local heads, all = desk:file("heads")!, desk:file("all")!
    for _, name in ipairs({ "acme", "agent", "bugs", "github", "marks", "plumb", "snarf" }) do
      local head = assert(heads:match("==> /mnt/" .. name .. "/README <==\n([^\n]*)"), heads)
      assert(head:find("^[A-Z][^#]+%.$") ~= nil, head)
    end
    -- Their links lead to files in /use, or to each other.
    for to in all:gmatch("%]%(([~/][^)]*)%)") do
      local there = if to:sub(1, 5) == "/use/" then Fs.stat(to:sub(6)) ~= nil else to == "/prog/README" or to:find("^/mnt/%l+/README$") ~= nil end
      assert(there, to)
    end
    for _, name in ipairs({ "acme", "agent", "bugs", "github", "marks", "plumb", "snarf" }) do
      desk:line("home.md", "/mnt/" .. name .. "/README")
      desk:text("/mnt/" .. name .. "/README", assert(heads:match("/mnt/" .. name .. "/README <==\n([^\n]*)")))
      desk:press("/mnt/" .. name .. "/README", "Del")
    end
    -- The app lists them, and finds one by its name or by its text.
    desk:line("home.md", "Docs")
    desk:text("+Docs", "[/mnt/marks](/mnt/marks/README)")
    desk:line("+Docs", "outpoint holdoff")
    desk:text("+Docs", "[`/mnt/acme`](/mnt/acme/README)")
    desk:line("+Docs", "snarf")
    desk:drawn("/mnt/snarf/README", "<h2")
    -- A word that a README also has does not hide the documentation.
    desk:line("+Docs", "read a file")
    local found = desk:text("+Docs", "[`Fs.read`]").body
    assert(found:find("[`Fs.read`]", 1, true)! < (found:find("(/mnt/", 1, true) or #found), found)
  end, { docs = true })
end
