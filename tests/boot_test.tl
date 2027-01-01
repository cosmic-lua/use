--- The first program of a machine (static/boot.tl), in `cosmic machine` without a page.

local Child = require("cosmic.child")
local Codec = require("cosmic.codec")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Poll = require("cosmic.poll")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, env = { "PATH", "HOME", "XDG_CACHE_HOME", "COSMIC_TEST_SANDBOX" }, requires = { "env:COSMIC_TEST_SANDBOX" } }

--- Starts the machine of `root`, waits for its windows, runs the shell line `line` there, and returns what that printed. `heard` gets the lines of the
--- windows.
local function start(root: string, line: string, heard?: mut {string}): string
  local here <const> = assert(Fs.absolute("."))
  local machine = assert(Child.start({ here .. "/bin/cosmic", "machine", root .. "/disk/machine.db" }, {
    cwd = root .. "/disk", stdin = "stream", stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER,
    env = { PATH = Env.get("PATH") or "", XDG_CACHE_HOME = root .. "/cache", DISK = root .. "/disk", USE_FILES = root .. "/files" },
  }))
  local function ask(request: Json.Value)
    assert(machine.stdin_stream!:write(assert(Json.encode(request)) .. "\n"))
  end
  ask({ id = "windows", start = { words = { root .. "/boot/main.tl", "Lock" } } })
  local said, out, asked = "", "", false
  for text in Stream.lines(assert(machine.stdout_stream), 64 << 20):each() do
    local event = assert(Json.decode_object(text))
    local id, bytes = Json.string_of(event["id"]), Json.string_of(event["output"])
    assert(event["error"] == nil and (id ~= "windows" or event["exit"] == nil), text)
    if bytes ~= nil and id == "windows" then error(assert(Codec.unbase64(bytes))) end
    if event["draw"] ~= nil then said = said .. text .. "\n" end
    if bytes ~= nil and id == "shell" then out = out .. assert(Codec.unbase64(bytes)) end
    -- The layout is a message of the windows, so the files are in their places.
    if not asked and said:find('"kind":"layout"', 1, true) ~= nil then
      asked = true
      ask({ id = "shell", start = { words = { "sh", "-c", line } } })
    end
    if id == "shell" and event["exit"] ~= nil then break end
  end
  if heard ~= nil then heard[#heard + 1] = said end
  assert(machine:stop())
  return out
end

--- Writes `text` to the file `path`.
local function put(path: string, text: string)
  assert(Fs.mkdirs(Fs.dirname(path)))
  assert(Fs.write(path, text))
end

--- A new version of the site gives the home folder its files, and leaves those that the person changed. A key goes from its file to the host.
local function test_an_update_of_the_home_folder()
  Poll.run(function()
    local root <const> = assert(Fs.mkdtemp("boot-"))
    assert(Fs.mkdirs(root .. "/disk"))
    assert(Fs.copy_tree("static/home", root .. "/files"))
    assert(Fs.remove_tree(root .. "/files/tests"))
    put(root .. "/boot/main.tl", assert(Fs.read("static/boot.tl")))
    put(root .. "/boot/lib/own.tl", assert(Fs.read("static/home/lib/own.tl")))
    -- The version before.
    local files <const> = root .. "/files/"
    local agent, app = assert(Fs.read(files .. "agent.md")), assert(Fs.read(files .. "apps/win/main.tl"))
    put(files .. "agent.md", "old agent\n")
    put(files .. "gone.md", "old file\n")
    put(files .. "apps/win/x.tl", "old part\n")
    local out = start(root, [[cd; cat agent.md gone.md apps/win/x.tl; echo '# MINE' >> apps/Counter/main.tl; echo mine > themes/day-night.tl
      mkdir -p .config/cosmic; echo '{"anthropic":"x"}' > .config/cosmic/agent-keys.json; echo mine > kept.md; rm agent.md
      ln -s ../../lib apps/Counter/lib; ln -s ../../views apps/Clock/lib]])
    assert(out == "old agent\nold file\nold part\n", out)
    -- The new one.
    put(files .. "agent.md", agent)
    assert(Fs.remove(files .. "gone.md"))
    assert(Fs.remove(files .. "apps/win/x.tl"))
    put(files .. "apps/Counter/main.tl", assert(Fs.read(files .. "apps/Counter/main.tl")) .. "-- new\n")
    local heard: mut {string} = {}
    out = start(root, "cd; cat keys.json; echo; ls . apps/win; ls -d apps/*/lib; tail -n 1 apps/Counter/main.tl; cat themes/day-night.tl kept.md; cat apps/win/main.tl agent.md", heard)
    assert(out:find("key:api.anthropic.com", 1, true) ~= nil and heard[1]!:find('"key":"x"', 1, true) ~= nil, out)
    -- The words after the program say what the host can do, which is not to draw.
    assert(heard[1]!:find("List Map |", 1, true) ~= nil, heard[1])
    assert(out:find("main.tl\n", 1, true) ~= nil and out:find("x.tl", 1, true) == nil and out:find("gone.md", 1, true) == nil, out)
    -- The links of an older version are gone. A link of the person stays.
    assert(out:find("apps/Clock/lib\n", 1, true) ~= nil and out:find("Counter/lib", 1, true) == nil, out)
    assert(out:find("# MINE\nmine\nmine\n" .. app .. agent, 1, true) ~= nil, out)
  end)
end
