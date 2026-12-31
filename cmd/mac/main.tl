--- Makes and tests the Mac app (mac/), from the root of this repository, on a Mac with Xcode:
---
--- - `bin/cosmic cmd/mac/main.tl check` tests the windows of the app. The pictures of the tests are in o/mac/check. The program in tests/computer
---   stands in for Claude Code;
--- - `bin/cosmic cmd/mac/main.tl sandbox` makes the app, o/mac/sandbox/cosmic.app, opens it, and tests that its machine works. It needs a Mac where this app
---   was never opened. The app runs in the App Sandbox of macOS, so it cannot start Claude Code: it uses the `cosmic machine --page` of the person;
--- - `bin/cosmic cmd/mac/main.tl bundle` makes the same app and does not open it, for a Mac that has used it already. Quit the app first;
--- - `bin/cosmic cmd/mac/main.tl upload` signs the app and sends it to TestFlight. The workflow `mac` runs this. It needs the variables of
---   cmd/ios/testflight.tl.
---
--- All of them need o/machine, the machine of the app and its library (cmd/machine). The app also has the files of the page that its machine needs.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Codec = require("cosmic.codec")
local Commit = require("site.commit")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Message = require("cmd.mac.message")
local Net = require("cosmic.net")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Sqlite = require("cosmic.sqlite")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local Testflight = require("cmd.ios.testflight")
local Volume = require("cosmic.volume")

local OUT <const> = "o/mac"
local MACHINE <const> = "o/machine"
local INFO <const> = [[
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>cosmic</string>
<key>CFBundleIconFile</key><string>cosmic</string>
<key>CFBundleIdentifier</key><string>ID</string>
<key>CFBundleName</key><string>cosmic</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>BUILD</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
<key>NSHighResolutionCapable</key><true/>
<key>NSMicrophoneUsageDescription</key><string>Talk writes down what you say. The sound does not leave this Mac.</string>
<key>NSSpeechRecognitionUsageDescription</key><string>Talk writes down what you say. The sound does not leave this Mac.</string>MORE
</dict></plist>
]]
--- The id is that of the iPhone app, because both are one app at Apple.
local ID <const> = "as.cosmic.app"
local SANDBOX <const> = OUT .. "/sandbox"
--- What the sandbox allows: connections to the network, the microphone for Talk, and files that the person drops on a window.
local ENTITLEMENTS <const> = [[
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.network.client</key><true/>
<key>com.apple.security.device.audio-input</key><true/>
<key>com.apple.security.files.user-selected.read-only</key><true/>MORE
</dict></plist>
]]
--- What only an app with a signature of Apple can have: the passkeys of the site, which names the app (cmd/site). macOS does not start another app that asks
--- for this.
local PASSKEYS <const> = "\n<key>com.apple.developer.associated-domains</key><array><string>webcredentials:use.cosmic.as</string></array>"

--- What Xcode reads of an archive that it did not make itself.
local ARCHIVE <const> = [[
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>ArchiveVersion</key><integer>2</integer>
<key>Name</key><string>cosmic</string>
<key>SchemeName</key><string>cosmic</string>
<key>ApplicationProperties</key><dict>
<key>ApplicationPath</key><string>Applications/cosmic.app</string>
<key>Architectures</key><array><string>arm64</string></array>
<key>CFBundleIdentifier</key><string>ID</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>BUILD</string>
<key>SigningIdentity</key><string></string>
<key>Team</key><string>TEAM</string>
</dict>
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
  Message.make()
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
  copy(MACHINE .. "/cosmic.db", to .. "/cosmic.db")
  copy(MACHINE .. "/compiled", to .. "/boot/compiled")
end

--- Returns what a command writes, without the last line break.
local function said(words: {string}): string
  local result = assert(Child.run(words, { timeout_ns = Clock.seconds(60), stdout = "capture" }))
  assert(result.ok, table.concat(words, " ") .. " failed")
  return String.trim(result.stdout or "")
end

--- Writes the app to `app`, with a signature that names nobody. `rights` are more lines of what it can do.
local function bundle(app: string, number: string, rights: string)
  local xcode, its = said({ "/usr/bin/xcodebuild", "-version" }):match("^Xcode (%S+)\nBuild version (%S+)")
  local sdk, its_sdk = said({ "/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-version" }), said({ "/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-build-version" })
  local major, minor = assert(xcode, "Xcode is not selected"):match("^(%d+)%.?(%d*)")
  -- Xcode writes these for its own projects, and Apple asks for them.
  local more = "\n<key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>" ..
    "\n<key>ITSAppUsesNonExemptEncryption</key><false/>\n<key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>"
  for name, value in pairs({ DTPlatformName = "macosx", DTPlatformVersion = sdk, DTPlatformBuild = its_sdk, DTSDKName = "macosx" .. sdk, DTSDKBuild = its_sdk,
      DTXcodeBuild = its!, DTXcode = ("%02d%s0"):format(math.tointeger(tonumber(major!))!, if minor ~= "" then minor! else "0" end), BuildMachineOSBuild = said({ "/usr/bin/sw_vers", "-buildVersion" }) }) do
    more = more .. "\n<key>" .. name .. "</key><string>" .. value .. "</string>"
  end
  local program = build("use")
  assert(Fs.remove_tree(app))
  lay(app .. "/Contents/Resources")
  -- The drawings of the icon are in icon/. A Mac draws an icon with a border of a tenth around it.
  copy("mac/cosmic.icns", app .. "/Contents/Resources/cosmic.icns")
  assert(Fs.mkdirs(app .. "/Contents/MacOS"))
  copy(program, app .. "/Contents/MacOS/cosmic")
  assert(Fs.chmod(app .. "/Contents/MacOS/cosmic", 0x1ed))
  local commit = Commit.now()
  -- The app `Info` shows it (mac/Sources/Host/Facts.swift).
  if commit ~= nil then more = more .. "\n<key>Commit</key><string>" .. commit .. "</string>" end
  assert(Fs.write(app .. "/Contents/Info.plist", (INFO:gsub("%f[%w]ID%f[%W]", ID):gsub("%f[%w]BUILD%f[%W]", number):gsub("%f[%w]MORE%f[%W]", more))))
  local allows = OUT .. "/sandbox.entitlements"
  assert(Fs.mkdirs(OUT))
  assert(Fs.write(allows, (ENTITLEMENTS:gsub("MORE", rights))))
  -- The export for TestFlight keeps what this signature allows.
  run({ "/usr/bin/codesign", "--force", "--options", "runtime", "--entitlements", allows, "--sign", "-", app }, 1)
end

--- Starts `cosmic machine --page` as a person does, with the program in tests/computer as Claude Code. Returns its process and the address that it prints, with its code.
--- Its files are in the folder `person` of the tests, and a test can put another one in `programs`. Also returns the machine that is its socket `computer`,
--- whose handle must be kept: a handle that is collected ends its child.
local function computer(): (Child.Handle, string, Child.Handle)
  local free = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
  local port = tostring(assert(free.address.port))
  assert(free:close())
  local here, cosmic = assert(Fs.absolute(".")), assert(Proc.executable())
  local out = here .. "/" .. OUT .. "/check"
  assert(Fs.mkdirs(out .. "/person"))
  local env = { HOME = out .. "/person", XDG_CACHE_HOME = Env.get("XDG_CACHE_HOME") or (assert(Env.get("HOME")) .. "/.cache"), TMPDIR = Env.get("TMPDIR") or "/tmp", COSMIC = cosmic,
    PATH = out .. "/programs:" .. here .. "/tests/computer:" .. (Env.get("PATH") or "") }
  -- The page carries only sockets: a machine of this computer is the socket `computer` of the folder of the person.
  local at = out .. "/person/computer.sock"
  local machine = assert(Child.start({ cosmic, "machine", "--listen", at }, { env = env, ends_with_parent = true, timeout_ns = Child.FOREVER }))
  for _ = 1, 600 do
    if Fs.stat(at) ~= nil then break end
    assert(Clock.sleep(Clock.ms(50)))
  end
  local process = assert(Child.start({ cosmic, "machine", "--page", port, "--socket", out .. "/person" }, {
    env = env, stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER,
  }))
  for line in Stream.lines(assert(process.stdout_stream)):each() do
    return process, line, machine
  end
  error("cosmic machine --page ended")
end

local function check()
  local program = build("check")
  lay(OUT .. "/parts")
  assert(Fs.remove_tree(OUT .. "/check"))
  assert(Fs.mkdirs(OUT .. "/check"))
  -- A disk of the person (cosmic disk), which the page offers as `notes.disk`. So the app has it at /n/notes.
  local person = assert(Fs.absolute(OUT .. "/check")) .. "/person"
  assert(Fs.mkdirs(person))
  local disk = assert(Child.start({ assert(Proc.executable()), "disk", OUT .. "/check/notes.db", person .. "/notes.disk.sock" }, {
    stdin = "stream", stdout = "stream", ends_with_parent = true, timeout_ns = Child.FOREVER }))
  local listening, unheard = Stream.lines(assert(disk.stdout_stream)):next()
  assert(listening ~= nil and listening ~= false, tostring(unheard))
  local process, address, machine = computer()
  -- A server that answers what it gets.
  local echo = assert(Net.listen(Net.unix(assert(Fs.absolute(OUT .. "/check/person")) .. "/echo.sock")))
  local serving = Poll.spawn(function()
    while true do
      local conn, _ = echo:accept()
      if conn == nil then return end
      Poll.spawn(function()
        local _, _ = Stream.copy(conn, conn)
        local _, _ = conn:close()
      end)
    end
  end)
  run({ program, OUT .. "/parts", OUT .. "/check", address }, 12)
  -- What a program of the app wrote at /n/notes is in the volume of the disk.
  assert(assert(disk.stdin_stream):close())
  assert(assert(disk:wait()).code == 0)
  local notes <close> = assert(Volume.open(OUT .. "/check/notes.db"))
  assert(notes:mount(OUT .. "/check/notes"))
  local db <close> = assert(Sqlite.open(OUT .. "/check/notes/t.db"))
  local row = assert(db:one("SELECT count(*), sum(n) FROM t"))
  assert(row:integer(1) == 2 and row:integer(2) == 84, "the disk of the app has " .. tostring(row:integer(1)) .. " rows")
  serving:cancel()
  assert(echo:close())
  assert(process:stop())
  assert(machine:stop())
end

--- Quits the app and waits until it has ended. It needs no permission of the person, which AppleScript would.
local QUIT <const> = [[
ObjC.import('AppKit')
function run() {
  const mine = () => ObjC.unwrap($.NSRunningApplication.runningApplicationsWithBundleIdentifier('ID'))
  mine().forEach(one => one.terminate)
  for (let n = 0; n < 100 && mine().length; n++) $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.1))
  if (mine().length) throw new Error('the app that is open did not quit')
}
]]

local function quit()
  run({ "/usr/bin/osascript", "-l", "JavaScript", "-e", (QUIT:gsub("%f[%w]ID%f[%W]", ID)) }, 1)
end

--- Types in the app that is in front, as a person does. `keys` are lines of AppleScript for System Events, which macOS must allow to type.
local function types(keys: {string})
  for _, key in ipairs(keys) do
    run({ "/usr/bin/osascript", "-e", "tell application \"System Events\" to " .. key }, 1)
    assert(Clock.sleep(Clock.ms(500)))
  end
end

--- Pastes in a new window with the keys of a person, and copies the text of the window back. A test inside the app cannot see that a key, the menu, the
--- clipboard and the text do not fit together.
local function paste()
  -- In a tag, Enter would run the first line, so both lines are only together in the text of the window.
  local typed <const>, pasted <const> = "typed", "pasted by the keys"
  local function put(words: string)
    assert(assert(Child.run({ "/usr/bin/pbcopy" }, { input = words, timeout_ns = Clock.seconds(10) })).ok, "pbcopy failed")
  end
  types({ 'keystroke "k" using command down', 'keystroke "New paste.txt"', "key code 36" })
  -- The window opens after its program has answered.
  assert(Clock.sleep(Clock.seconds(3)))
  put(pasted)
  types({ 'keystroke "' .. typed .. '"', "key code 36", 'keystroke "v" using command down' })
  put("nothing was copied")
  types({ 'keystroke "a" using command down', 'keystroke "c" using command down' })
  local got = said({ "/usr/bin/pbpaste" })
  assert(got == typed .. "\n" .. pasted, "Cmd+V in a window of the app gave: " .. got)
end

--- Makes the app, opens it, pastes in it, quits it, and looks at what it kept: the theme, which the program of the windows sends when it works.
local function sandbox()
  local app = SANDBOX .. "/cosmic.app"
  bundle(app, "1", "")
  local its = assert(Env.get("HOME")) .. "/Library/Containers/" .. ID .. "/Data/Library"
  assert(Fs.stat(its) == nil, "the app has been used on this Mac, and this test would change its disk")
  run({ "/usr/bin/open", app }, 1)
  -- The machine keeps this file from its first start on.
  local until_ns = Clock.monotonic_ns() + Clock.seconds(60)
  while Fs.stat(its .. "/Application Support/use/use.db") == nil do
    assert(Clock.monotonic_ns() < until_ns, "the machine did not start in the sandbox")
    assert(Clock.sleep(Clock.ms(200)))
  end
  -- The first start copies the files to the disk.
  assert(Clock.sleep(Clock.seconds(8)))
  paste()
  quit()
  -- macOS writes the settings of an app to their file some time after the app.
  local ends = Clock.monotonic_ns() + Clock.seconds(20)
  while true do
    local result = assert(Child.run({ "/usr/bin/plutil", "-extract", "theme", "raw", "-o", "-", its .. "/Preferences/" .. ID .. ".plist" }, { timeout_ns = Clock.seconds(10), stdout = "capture" }))
    local theme = if result.ok then Codec.unbase64(String.trim(result.stdout or "")) else nil end
    if theme ~= nil and theme:find('"paper"', 1, true) ~= nil then break end
    assert(Clock.monotonic_ns() < ends, "the program of the windows did not start in the sandbox")
    assert(Clock.sleep(Clock.ms(500)))
  end
  print(app)
end

local function upload(given: {string: string}): boolean
  local work = assert(Fs.mkdtemp("mac-"))
  local archive = work .. "/cosmic.xcarchive"
  bundle(archive .. "/Products/Applications/cosmic.app", given["BUILD_NUMBER"]!, PASSKEYS)
  assert(Fs.write(archive .. "/Info.plist", (ARCHIVE:gsub("%f[%w]ID%f[%W]", ID):gsub("%f[%w]BUILD%f[%W]", given["BUILD_NUMBER"]!):gsub("%f[%w]TEAM%f[%W]", given["APPLE_TEAM_ID"]!))))
  local passed = Testflight.send(archive, work, given)
  assert(Fs.remove_tree(work))
  return passed and Testflight.arrives("MAC_OS", given)
end

return function(argv: {string}): integer
  if argv[1] == "check" and #argv == 1 then
    Poll.run(check)
  elseif argv[1] == "sandbox" and #argv == 1 then
    sandbox()
  elseif argv[1] == "bundle" and #argv == 1 then
    bundle(SANDBOX .. "/cosmic.app", "1", "")
    print(SANDBOX .. "/cosmic.app")
  elseif argv[1] == "upload" and #argv == 1 then
    local given = Testflight.given()
    if given == nil then return 2 end
    return if upload(given) then 0 else 1 end
  else
    local _, _ = Fs.stderr:write("usage: cmd/mac/main.tl check | sandbox | bundle | upload\n")
    return 2
  end
  return 0
end
