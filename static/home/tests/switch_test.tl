--- The app Switch, which lists the environments and opens another one.

local Desk = require("tests.desk")
local type Host = require("lib.host")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE" }, profiles = { "cosmic", "system" }, grants = { { path = "o/bin", letters = "rx" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "own", letters = "r" }, { path = "plumbing.tl", letters = "r" }, { path = "practice", letters = "r" }, { path = "services", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" } }, loopback = { "127.0.0.1" } }

--- Waits until the host is told to open the environment `name`.
local function opens(desk: Desk, name: string)
  desk:heard("switch", function(said: Host.Message): boolean return said.name == name end)
end

local function test_a_name_opens_an_environment()
  Desk.run(function(desk)
    desk:line("home.md", "Switch work")
    opens(desk, "work")
    desk:line("page", "Switch My Plan/2")
    opens(desk, "my-plan-2")
    desk:line("page", "Switch /")
    opens(desk, "")
  end)
end

local function test_the_list_opens_one_and_goes()
  Desk.run(function(desk)
    desk:line("page", "Switch")
    desk:drawn("+Switch", "<h1>Switch</h1>")
    local body = desk:over("+Switch").body
    for _, text in ipairs({ "[`/`](<!Switch />)", "[`work`](<!Switch work>)", "| `home`" }) do
      assert(body:find(text, 1, true) ~= nil, text .. " is not in: " .. body)
    end
    desk:press("+Switch", "Switch work")
    opens(desk, "work")
    desk:wait("the list to close", function(): boolean?
      return if desk:has("+Switch") == nil then true else nil end
    end)
  end)
end
