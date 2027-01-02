--- The first program of a machine (static/boot.tl), in `cosmic machine` without a page.

local Child = require("cosmic.child")
local Directory = require("cosmic.directory")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Service = require("cosmic.service")
local Stream = require("cosmic.stream")
local Test = require("cosmic.test")

Test.policy{ timeout = 120, profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" } }, env = { "PATH", "COSMIC_TEST_SANDBOX" }, requires = { "env:COSMIC_TEST_SANDBOX" } }

--- Writes `text` to the file `path`.
local function put(path: string, text: string)
  assert(Fs.mkdirs(Fs.dirname(path)))
  assert(Fs.write(path, text))
end

--- Starts the machine of `root`, waits for its windows, runs the lines `lines` of the shell from there, and returns what they printed. `heard` gets the lines
--- of the windows.
local function start(root: string, lines: string, heard?: mut {string}): string
  put(root .. "/lines.sh", lines)
  local started = Test.cosmic({ "machine", "--screen", root .. "/disk/machine.db", root .. "/boot/main.tl", "Lock" }, {
    cwd = root .. "/disk", stdin = "stream", stdout = "stream", stderr = "inherit", ends_with_parent = true, timeout_ns = Child.FOREVER,
    env = { PATH = Env.get("PATH") or "", XDG_CACHE_HOME = root .. "/cache", XDG_STATE_HOME = root .. "/state", DISK = root .. "/disk", DOCS = root .. "/docs" },
  })
  local machine = assert(Child.start(started.argv, started.options))
  local said, asked = "", false
  for text in Stream.lines(assert(machine.stdout_stream), 64 << 20):each() do
    said = said .. text .. "\n"
    if not asked and said:find('"kind":"ready"', 1, true) ~= nil then
      asked = true
      -- The windows run the lines, because their programs have the namespace.
      local line = ("run cd; sh %s/lines.sh > %s/out 2>&1; echo the lines are over"):format(root, root)
      local act = { id = assert(Json.decode_object(text))["id"]!, act = { n = 1, path = "page/ctl", data = line } }
      assert(machine.stdin_stream!:write(assert(Json.encode(act)) .. "\n"))
    end
    if said:find("the lines are over\\n", 1, true) ~= nil then break end
  end
  if heard ~= nil then heard[#heard + 1] = said end
  assert(machine:stop())
  return assert(Fs.read(root .. "/out"))
end

--- Makes the folders of a machine in `root`: its disk, the first program, and the files that come with the host.
local function laid(root: string)
  assert(Fs.mkdirs(root .. "/disk"))
  assert(Fs.copy_tree("static/home", root .. "/files"))
  assert(Fs.remove_tree(root .. "/files/tests"))
  -- The host gives the files in /use.
  put(root .. "/boot/main.tl", ('assert(require("cosmic.directory").bind(%q, "/use"))\n'):format(assert(Fs.absolute(root .. "/files"))) .. assert(Fs.read("static/boot.tl")))
  put(root .. "/boot/lib/own.tl", assert(Fs.read("static/home/lib/own.tl")))
end

--- Programs run from /use, and the home folder holds only what is the person's. Their versions come before the originals.
local function test_programs_run_from_use()
  Poll.run(function()
    local root <const> = assert(Fs.mkdtemp("boot-"))
    laid(root)
    local app = assert(Fs.read(root .. "/files/apps/Counter/main.tl"))
    -- A version before kept these files in volumes.
    put(root .. "/disk/use.db", "")
    put(root .. "/disk/docs.db-wal", "")
    local out = start(root, [[cd; ls; ls apps; cp -r /use/original/apps/Counter apps; echo '-- MINE' >> /use/apps/Counter/main.tl; tail -n 1 apps/Counter/main.tl
      echo '-- new' > /use/lib/x.tl; cat lib/x.tl; cmp /use/lib/win.tl /use/original/lib/win.tl && echo same
      cp /use/own/namespace .; echo 'bind -b $HOME/none' >> namespace; echo 'bind -b $HOME/mine /use/guide' >> namespace]])
    assert(out == "apps\nhome.md\nlib\npractice\nservices\nviews\n-- MINE\n-- new\nsame\n", out)
    -- The files of a new version, and a folder more in the namespace. A line with an error stops nothing.
    put(root .. "/files/apps/Counter/main.tl", app .. "-- NEWER\n")
    assert(Fs.lstat(root .. "/disk/use.db") == nil and Fs.lstat(root .. "/disk/docs.db-wal") == nil, "the old volumes are still there")
    local heard: mut {string} = {}
    out = start(root, "cd; tail -n 1 /use/apps/Counter/main.tl /use/original/apps/Counter/main.tl; ls mine; echo g > mine/g; cat /use/guide/g; ls /use/guide | grep 01", heard)
    assert(out:find("-- MINE\n", 1, true) ~= nil and out:find("-- NEWER\ng\n01-windows.md\n", 1, true) ~= nil, out)
    -- The words after the program say what the host can do, which is not to draw.
    assert(heard[1]!:find("List Map |", 1, true) ~= nil, heard[1])
  end)
end

--- The copies that older versions made go away. What the person changed or added stays, and so does the whole app that it is in.
local function test_the_copies_of_an_older_version_go()
  Poll.run(function()
    local root <const> = assert(Fs.mkdtemp("boot-"))
    laid(root)
    -- The home folder of a version before, which had another text in some files.
    local _ = start(root, [[cd; rm -r apps lib services views home.md; for to in . .made; do mkdir -p $to; cp -r /use/original/* $to; echo old > $to/lib/gone.tl; echo old > $to/agent.md; done
      echo '-- mine' >> lib/line.tl; echo mine > themes/day-night.tl; echo mine > apps/Counter/more.tl; echo mine > apps/Clock/main.tl; echo mine > kept.md; rm apps/Map/main.tl
      ln -s ../../lib apps/windows/lib; ln -s ../../views apps/Del/more; mv services code; ln -s code services; echo mine > practice/plan.md]])
    local out = start(root, [[cd; find . -path ./.windows -prune -o -type f -print | grep -v '^./[.]' | sort; ls -d .made; ls]])
    local wanted = "./apps/Clock/main.tl\n./apps/Counter/main.tl\n./apps/Counter/more.tl\n./apps/Del/main.tl\n./code/agent.tl\n./code/bugs.tl\n./code/github.tl\n./code/marks.tl\n./code/plumb.tl\n./home.md\n" ..
      "./kept.md\n./lib/line.tl\n./practice/form.md\n./practice/plan.md\n./themes/day-night.tl\n"
    assert(out:sub(1, #wanted) == wanted, out)
    assert(out:find(".made: No such file", 1, true) ~= nil, out)
  end)
end

--- The programs have the services of the machine at their usual places.
local function test_the_services_of_the_machine()
  Poll.run(function()
    local root <const> = assert(Fs.mkdtemp("boot-"))
    laid(root)
    local out = start(root, "ls -d /cmd/clone /prog/self/status /net/unix/clone /net/tailnet/ctl /n/dump/new /dev/draw/clone")
    assert(out == "/cmd/clone\n/dev/draw/clone\n/n/dump/new\n/net/tailnet/ctl\n/net/unix/clone\n/prog/self/status\n", out)
  end)
end

--- A line of the file `namespace` mounts a service of another machine in the place of the same one of this machine.
local function test_a_service_of_another_machine()
  Poll.run(function()
    local root <const> = assert(Fs.mkdtemp("boot-"))
    laid(root)
    local far = Service.folder({ index = Service.file({ read = function(): string return "far\n" end }) })
    local listener = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
    local other <close> = Directory.serve_connections(listener, function(_: Net.Conn): Directory.At?
      return far
    end)
    put(root .. "/files/namespace", assert(Fs.read(root .. "/files/namespace")) .. "mount mack:5642 /mnt/wrong\nmount tcp://127.0.0.1:" .. tostring(listener.address.port) .. " /mnt/bugs\n")
    local out = start(root, "for n in $(seq 300); do ls /mnt/marks/index 2> /dev/null && break; sleep 0.1; done; cat /mnt/bugs/index; ls /n | grep bugs || echo none")
    assert(out == "/mnt/marks/index\nfar\nnone\n", out)
    other:close()
  end)
end
