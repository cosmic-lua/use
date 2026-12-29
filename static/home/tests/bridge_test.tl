--- A bridge that an app starts for its own machine, without a page and without a sign-in ("An app in place of the page" in cmd/bridge/README.md).
--- The test is the app. The agents are the stand-ins of tests/bridge. Because the bridge is not in this tree, a test in the sandbox cannot start
--- it: `USE_ROOT=../.. COSMIC_TEST_SANDBOX=0 ../../bin/cosmic test tests/bridge_test.tl`.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Desk = require("tests.desk")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Http = require("cosmic.http")
local Net = require("cosmic.net")
local Oauth = require("cosmic.oauth")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 60, env = { "DESK_CACHE", "USE_ROOT", "PATH" }, requires = { "env:USE_ROOT" }, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" }, { path = "/bin/sh", letters = "r" }, { path = "/usr/bin/uname", letters = "r" }, { path = "/usr/bin/id", letters = "r" }, { path = "/usr/bin/stat", letters = "r" }, { path = "/usr/bin/mkdir", letters = "r" }, { path = "/usr/bin/rm", letters = "r" }, { path = "/usr/bin/sha256sum", letters = "r" }, { path = "/usr/bin/chmod", letters = "r" }, { path = "/usr/bin/ln", letters = "r" }, { path = "/usr/bin/mv", letters = "r" }, { path = "/usr/bin/dd", letters = "r" }, { path = "/usr/bin/tail", letters = "r" }, { path = "/usr/bin/head", letters = "r" }, { path = "/usr/bin/cat", letters = "r" }, { path = "/usr/bin/mktemp", letters = "r" }, { path = "/usr/bin/wc", letters = "r" }, { path = "/usr/bin/sort", letters = "r" }, { path = "/usr/bin/tr", letters = "r" }, { path = "/usr/bin/sleep", letters = "r" }, { path = "/usr/bin/grep", letters = "r" }, { path = "/usr/bin/sed", letters = "r" }, { path = "/usr/bin/cut", letters = "r" }, { path = "/usr/bin/ls", letters = "r" }, { path = "/usr/bin/env", letters = "r" }, { path = "/usr/bin/tee", letters = "r" }, { path = "/usr/bin/seq", letters = "r" }, { path = "/usr/bin/tac", letters = "r" }, { path = "/usr/bin/base64", letters = "r" }, { path = "/usr/bin/basename", letters = "r" }, { path = "/usr/bin/dirname", letters = "r" }, { path = "agent.md", letters = "r" }, { path = "apps", letters = "r" }, { path = "guide", letters = "r" }, { path = "home.md", letters = "r" }, { path = "practice", letters = "r" }, { path = "kinds.tl", letters = "r" }, { path = "lib", letters = "r" }, { path = "settings.tl", letters = "r" }, { path = "shortcuts.tl", letters = "r" }, { path = "start.sh", letters = "r" }, { path = "theme.tl", letters = "r" }, { path = "themes", letters = "r" }, { path = "views", letters = "r" }, { path = "words.tl", letters = "r" } }, loopback = { "127.0.0.1" } }

local ROOT <const> = assert(Fs.absolute(Env.get("USE_ROOT") or "."))

--- Returns the processes of the stand-in for Claude Code whose files are in `home`.
local function agents(home: string): {string}
  local out: mut {string} = {}
  for _, id in ipairs(assert(Fs.list("/proc"))) do
    if id:find("^%d+$") ~= nil then
      local words, _ = Fs.read("/proc/" .. id .. "/cmdline")
      local folder, _ = Fs.readlink("/proc/" .. id .. "/cwd")
      if words ~= nil and folder ~= nil and words:find("/bridge/claude.tl\0", 1, true) ~= nil and folder:sub(1, #home) == home then
        out[#out + 1] = id
      end
    end
  end
  return out
end

local function test_the_bridge_of_an_app()
  Poll.run(function()
    local home <const>, secret <const> = assert(Fs.mkdtemp("bridge-")), assert(Oauth.random(32))
    local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
    local port <const> = tostring(assert(free.address.port))
    assert(free:close())
    local cosmic <const> = assert(Proc.executable())
    local bridge = assert(Child.start({ cosmic, ROOT .. "/cmd/bridge/main.tl", port }, {
      env = { HOME = home, XDG_CACHE_HOME = Desk.cache_of(home), COSMIC = cosmic, PATH = home .. "/programs:" .. ROOT .. "/tests/bridge:" .. (Env.get("PATH") or ""), BRIDGE_SESSION = secret },
      stdin = "stream", stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER,
    }))
    for _ in Stream.lines(assert(bridge.stdout_stream)):each() do
      break
    end
    local url <const> = "http://localhost:" .. port
    local function status(given: string): integer
      return assert(Http.request("GET", url .. "/agents", { headers = { authorization = "Bearer " .. given }, timeout_ns = Clock.seconds(20) })).status
    end
    assert(status("") == 401 and status("x") == 401 and status(secret) == 200, "only the secret opens it")
    Desk.within(function(desk)
      for name, words in pairs({ ["+Claude"] = "Claude sonnet low", ["+Antigravity"] = "Antigravity helium low" }) do
        desk:line("home.md", words)
        desk:text(name, "answers here by " .. (if name == "+Claude" then "Claude Code" else "Antigravity" end))
        desk:line(name, "run echo $((6*7))")
        desk:text(name, "It printed 42.")
      end
      -- An agent that no longer reads its input, so that the words after its answer do not reach it, and then ends with an error.
      local broken <const> = home .. "/programs/claude"
      assert(Fs.mkdirs(home .. "/programs"))
      assert(Fs.write(broken, [[
#!/bin/sh
exec 0<&-
echo >"$HOME/closed"
while [ ! -e "$HOME/go" ]; do sleep 0.02; done
echo '{"type":"result"}'
sleep 1
echo 'no model' >&2
exit 3
]]))
      assert(Fs.chmod(broken, 0x1ed))
      desk:line("+Claude", "hello")
      desk:wait("the agent closes its input", function(): true?
        return if Fs.stat(home .. "/closed") ~= nil then true else nil end
      end)
      desk:line("+Claude", "more")
      desk:status("+Claude", "working: 1 waiting")
      assert(Fs.write(home .. "/go", ""))
      desk:text("+Claude", "Claude Code ended: no model")
      assert(Fs.remove(broken))
      -- The app ends in the middle of a turn.
      desk:line("+Claude", "wait")
      desk:wait("the agent works", function(): true?
        return if #agents(home) == 1 then true else nil end
      end)
      assert(bridge.stdin_stream!:close())
      local ended = assert(bridge:wait())
      assert(ended.code == 0, tostring(ended.code))
      desk:wait("the agent ends", function(): true?
        return if #agents(home) == 0 then true else nil end
      end)
    end, { env = { BRIDGE = url, BRIDGE_SESSION = secret } })
  end)
end
