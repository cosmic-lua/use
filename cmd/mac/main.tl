--- Makes and tests the Mac app (mac/), from the root of this repository, on a Mac with the command line tools of Xcode:
---
--- - `bin/cosmic cmd/mac/main.tl make` makes the app, o/mac/cosmic.app;
--- - `bin/cosmic cmd/mac/main.tl check` makes it and tests its windows. The pictures of the tests are in o/mac/check. The
---   programs in tests/bridge stand in for Claude Code and Antigravity;
--- - `bin/cosmic cmd/mac/main.tl install` puts the newest app of main that passed its tests in ~/Applications and opens it. GitHub made it, and `gh` gets
---   it. With the number of a run of the workflow `mac` it takes the app of that run, and with `made` the one that `make` made. An app that runs there
---   quits first, as with Cmd+Q.
---
--- `make` and `check` need o/machine, the machine of the app and its library (cmd/machine). The app also has the cosmic that runs this program, for the programs
--- beside its machine, and the files of the page that its machine needs.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Commit = require("site.commit")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")

local OUT <const> = "o/mac"
local MACHINE <const> = "o/machine"
local APP <const> = OUT .. "/cosmic.app"
local INFO <const> = [[
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>cosmic</string>
<key>CFBundleIconFile</key><string>cosmic</string>
<key>CFBundleIdentifier</key><string>as.cosmic.use</string>
<key>CFBundleName</key><string>cosmic</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSMicrophoneUsageDescription</key><string>Talk writes down what you say. The sound does not leave this Mac.</string>
<key>NSSpeechRecognitionUsageDescription</key><string>Talk writes down what you say. The sound does not leave this Mac.</string>
</dict></plist>
]]

--- Runs a command, whose output the person sees.
local function run(words: {string}, minutes: integer)
  local result = assert(Child.run(words, { timeout_ns = Clock.seconds(60 * minutes) }))
  assert(Child.shell_status(result) == 0, table.concat(words, " ") .. " failed")
end

local function copy(from: string, to: string)
  assert(Fs.write(to, assert(Fs.read(from))))
end

--- Compiles a program of the package mac/ and returns its path.
local function build(product: string): string
  assert(Fs.stat(MACHINE) ~= nil, "there is no " .. MACHINE .. ": cmd/machine/main.tl says how to make it")
  assert(Fs.remove_tree("mac/CosmicHost.xcframework"))
  assert(Fs.copy_tree(MACHINE .. "/CosmicHost.xcframework", "mac/CosmicHost.xcframework"))
  run({ "/usr/bin/swift", "build", "-c", "release", "--package-path", "mac", "--product", product }, 15)
  return "mac/.build/release/" .. product
end

--- Writes the files that the machine of the app needs into `to`.
local function lay(to: string)
  assert(Fs.remove_tree(to))
  assert(Fs.mkdirs(to .. "/boot/lib"))
  assert(Fs.copy_tree("static/home", to .. "/home"))
  -- The page has no tests either (site/files.tl).
  assert(Fs.remove_tree(to .. "/home/tests"))
  assert(Fs.remove_tree(to .. "/home/o"))
  assert(Fs.copy_tree("static/fonts", to .. "/fonts"))
  copy("static/boot.tl", to .. "/boot/main.tl")
  -- The first program runs before the files are in the machine, so it has its own copy of this module.
  copy("static/home/lib/own.tl", to .. "/boot/lib/own.tl")
  assert(Fs.mkdirs(to .. "/lock"))
  copy("mac/lock.tl", to .. "/lock/lock.tl")
  copy("cmd/bridge/main.tl", to .. "/bridge.tl")
  copy(MACHINE .. "/cosmic.db", to .. "/cosmic.db")
  copy(assert(Proc.executable()), to .. "/cosmic")
  assert(Fs.chmod(to .. "/cosmic", 0x1ed))
end

local function make()
  local program = build("use")
  assert(Fs.remove_tree(APP))
  lay(APP .. "/Contents/Resources")
  -- The drawings of the icon are in icon/. A Mac draws an icon with a border of a tenth around it.
  copy("mac/cosmic.icns", APP .. "/Contents/Resources/cosmic.icns")
  assert(Fs.mkdirs(APP .. "/Contents/MacOS"))
  copy(program, APP .. "/Contents/MacOS/cosmic")
  assert(Fs.chmod(APP .. "/Contents/MacOS/cosmic", 0x1ed))
  local commit = Commit.now()
  -- The app `Info` shows it (mac/Sources/Host/Facts.swift).
  assert(Fs.write(APP .. "/Contents/Info.plist", if commit ~= nil then (INFO:gsub("</dict>", "<key>Commit</key><string>" .. commit .. "</string>\n%0")) else INFO end))
  -- A Mac with Apple silicon starts only signed programs. This signature names nobody.
  run({ "/usr/bin/codesign", "--force", "--sign", "-", APP }, 1)
  print(APP)
end

local function check()
  local program = build("check")
  lay(OUT .. "/parts")
  assert(Fs.remove_tree(OUT .. "/check"))
  assert(Fs.mkdirs(OUT .. "/check"))
  run({ program, OUT .. "/parts", OUT .. "/check", "tests/bridge" }, 12)
end

--- Quits the app, from where ever it was opened, as two of them would use one disk. Waits until it has ended. It needs no permission of the person, which AppleScript would.
local QUIT <const> = [[
ObjC.import('AppKit')
function run() {
  const mine = () => ObjC.unwrap($.NSRunningApplication.runningApplicationsWithBundleIdentifier('as.cosmic.use'))
  mine().forEach(one => one.terminate)
  for (let n = 0; n < 100 && mine().length; n++) $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.1))
  if (mine().length) throw new Error('the app that is open did not quit')
}
]]

local function install(which?: string)
  local from: string = APP
  if which ~= "made" then
    local gh = assert(Proc.find("gh"))
    local number: string? = which
    if number == nil then
      local found = assert(Child.run({ gh, "run", "list", "-R", "cosmic-lua/use", "--workflow", "mac.yml", "--branch", "main", "--event", "push", "--status", "success", "--limit", "1",
        "--json", "databaseId", "--jq", ".[].databaseId" }, { timeout_ns = Clock.seconds(60), stdout = "capture" }))
      number = String.trim(found.stdout or "")
      assert(found.ok and number ~= "", "GitHub has no app of main that passed its tests")
    end
    local came = OUT .. "/came"
    assert(Fs.remove_tree(came))
    run({ gh, "run", "download", number!, "-R", "cosmic-lua/use", "-n", "mac", "-D", came }, 10)
    local packed = assert(Fs.walk(came, { skip = function(entry: string): boolean
      return entry:find("%.png$") ~= nil
    end }))
    for _, name in ipairs(packed) do
      if name:find("cosmic.app.tar.gz", 1, true) ~= nil then
        run({ "/usr/bin/tar", "-xzf", came .. "/" .. name, "-C", came }, 1)
      end
    end
    from = came .. "/cosmic.app"
  end
  assert(Fs.stat(from) ~= nil, "there is no " .. from)
  local folder = assert(Env.get("HOME")) .. "/Applications"
  local to, next_ = folder .. "/cosmic.app", folder .. "/.cosmic-next.app"
  assert(Fs.mkdirs(folder))
  assert(Fs.remove_tree(next_))
  run({ "/usr/bin/ditto", from, next_ }, 2)
  run({ "/usr/bin/osascript", "-l", "JavaScript", "-e", QUIT }, 1)
  assert(Fs.remove_tree(to))
  assert(Fs.rename(next_, to))
  run({ "/usr/bin/open", to }, 1)
  print(to)
end

return function(argv: {string}): integer
  if argv[1] == "make" and #argv == 1 then
    make()
  elseif argv[1] == "check" and #argv == 1 then
    check()
  elseif argv[1] == "install" and #argv <= 2 then
    install(argv[2])
  else
    local _, _ = Fs.stderr:write("usage: cmd/mac/main.tl make | check | install [RUN | made]\n")
    return 2
  end
  return 0
end
