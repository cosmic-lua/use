--- The app Info, which tells what a report of a fault needs, and Help.

local Desk = require("tests.desk")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

local function test_info_shows_what_the_host_tells()
  Desk.run(function(desk)
    desk:line("home.md", "Info")
    desk:drawn("+Info", "<h1>Info</h1>")
    local body = desk:over("+Info").body
    for _, text in ipairs({ "**App**: test\n", "**Version**: [abababababab](https://github.com/cosmic-lua/use/commit/abab", "**cosmic**: ", "**Environment**: `home`\n", "**Window**: 1000 × 700\n",
        "**Disk**: 2.5 MB used, not locked\n", "**Keys**: api.example.com\n", "**Tailnet**: off\n", "**Your own versions of apps**: 1\n" }) do
      assert(body:find(text, 1, true) ~= nil, text .. " is not in: " .. body)
    end
    assert(body:find("**cosmic**: unknown", 1, true) == nil, body)
  end, { files = { ["apps/Clock/main.tl"] = "print(1)\n" }, keys = { "api.example.com" } })
end

local function test_info_only_prints_in_another_window()
  Desk.run(function(desk)
    desk:line("home.md", "Info | grep App")
    desk:text("+Info", "- **App**: test\n")
    desk:over("+Info")
    assert(desk:window("+Info").state!.rendered == false, desk:picture())
  end)
end

local function test_help_opens_the_list_of_the_guide()
  Desk.run(function(desk)
    desk:press("home.md", "Del")
    desk:line("page", "Help")
    desk:text("home.md", "Start the guide")
  end)
end
