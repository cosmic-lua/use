--- Makes and tests the Mac app (mac/), from the root of this repository, on a Mac with the command line tools of Xcode:
---
--- - `bin/cosmic cmd/mac/main.tl make` makes the app, o/mac/cosmic.app;
--- - `bin/cosmic cmd/mac/main.tl check` makes it and tests its windows. The pictures of the tests are in o/mac/check. The
---   programs in tests/bridge stand in for Claude Code and Antigravity;
--- - `bin/cosmic cmd/mac/main.tl install` puts the newest app of main that passed its tests in ~/Applications and opens it. GitHub made it, and `gh` gets
---   it. With the number of a run of the workflow `mac` it takes the app of that run, and with `made` the one that `make` made. An app that runs there
---   quits first, as with Cmd+Q.
---
--- - `bin/cosmic cmd/mac/main.tl sandbox` makes the app as TestFlight gets it, o/mac/sandbox/cosmic.app, opens it, and tests that its machine works. It
---   needs Xcode, and a Mac where this app was never opened. This app runs in the App Sandbox of macOS, so it cannot start Claude Code, and has no bridge in it (cmd/bridge/README.md);
--- - `bin/cosmic cmd/mac/main.tl upload` signs that app and sends it to TestFlight. The workflow `mac` runs this. It needs the variables of
---   cmd/ios/testflight.tl.
---
--- `make`, `check`, `sandbox` and `upload` need o/machine, the machine of the app and its library (cmd/machine). The app also has the cosmic that runs this program, for the bridge
--- beside its machine, and the files of the page that its machine needs.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Codec = require("cosmic.codec")
local Commit = require("site.commit")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Message = require("cmd.mac.message")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")
local Testflight = require("cmd.ios.testflight")

local OUT <const> = "o/mac"
local MACHINE <const> = "o/machine"
local APP <const> = OUT .. "/cosmic.app"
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
<key>NSHighResolutionCapable</key><true/>
<key>NSMicrophoneUsageDescription</key><string>Talk writes down what you say. The sound does not leave this Mac.</string>
<key>NSSpeechRecognitionUsageDescription</key><string>Talk writes down what you say. The sound does not leave this Mac.</string>MORE
</dict></plist>
]]
--- The id of the app that TestFlight installs is that of the iPhone app, because both are one app at Apple. The other one has its own id, so both can be on
--- one Mac, each with its own disk and keys.
local ID <const>, STORE_ID <const> = "as.cosmic.use", "as.cosmic.app"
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
end

--- Writes the bridge and the cosmic that runs it into `to`.
local function lay_bridge(to: string)
  copy("cmd/bridge/main.tl", to .. "/bridge.tl")
  copy(assert(Proc.executable()), to .. "/cosmic")
  assert(Fs.chmod(to .. "/cosmic", 0x1ed))
end

--- Writes the app without a signature to `app`. `more` are more lines of its Info.plist.
local function bundle(app: string, id: string, number: string, more: string)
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
  assert(Fs.write(app .. "/Contents/Info.plist", (INFO:gsub("%f[%w]ID%f[%W]", id):gsub("%f[%w]BUILD%f[%W]", number):gsub("%f[%w]MORE%f[%W]", more))))
end

local function make()
  bundle(APP, ID, "1", "")
  lay_bridge(APP .. "/Contents/Resources")
  -- A Mac with Apple silicon starts only signed programs. This signature names nobody.
  run({ "/usr/bin/codesign", "--force", "--sign", "-", APP }, 1)
  print(APP)
end

--- Returns what a command writes, without the last line break.
local function said(words: {string}): string
  local result = assert(Child.run(words, { timeout_ns = Clock.seconds(60), stdout = "capture" }))
  assert(result.ok, table.concat(words, " ") .. " failed")
  return String.trim(result.stdout or "")
end

--- Writes the app that TestFlight gets to `app`, with a signature that names nobody. `rights` are more lines of what it can do.
local function bundle_for_store(app: string, number: string, rights: string)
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
  bundle(app, STORE_ID, number, more)
  local allows = OUT .. "/sandbox.entitlements"
  assert(Fs.mkdirs(OUT))
  assert(Fs.write(allows, (ENTITLEMENTS:gsub("MORE", rights))))
  -- The export for TestFlight keeps what this signature allows.
  run({ "/usr/bin/codesign", "--force", "--options", "runtime", "--entitlements", allows, "--sign", "-", app }, 1)
end

local function check()
  local program = build("check")
  lay(OUT .. "/parts")
  lay_bridge(OUT .. "/parts")
  assert(Fs.remove_tree(OUT .. "/check"))
  assert(Fs.mkdirs(OUT .. "/check"))
  run({ program, OUT .. "/parts", OUT .. "/check", "tests/bridge" }, 12)
end

--- Quits the app, from where ever it was opened, as two of them would use one disk. Waits until it has ended. It needs no permission of the person, which AppleScript would.
local QUIT <const> = [[
ObjC.import('AppKit')
function run() {
  const mine = () => ObjC.unwrap($.NSRunningApplication.runningApplicationsWithBundleIdentifier('ID'))
  mine().forEach(one => one.terminate)
  for (let n = 0; n < 100 && mine().length; n++) $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.1))
  if (mine().length) throw new Error('the app that is open did not quit')
}
]]

--- Quits the app with the id `id`.
local function quit(id: string)
  run({ "/usr/bin/osascript", "-l", "JavaScript", "-e", (QUIT:gsub("%f[%w]ID%f[%W]", id)) }, 1)
end

--- Opens the app that TestFlight gets, quits it, and looks at what it kept: the theme, which the program of the windows sends when it works.
local function sandbox()
  local app = SANDBOX .. "/cosmic.app"
  bundle_for_store(app, "1", "")
  local its = assert(Env.get("HOME")) .. "/Library/Containers/" .. STORE_ID .. "/Data/Library"
  assert(Fs.stat(its) == nil, "the app of TestFlight has been used on this Mac, and this test would change its disk")
  run({ "/usr/bin/open", app }, 1)
  -- The machine keeps this file from its first start on.
  local until_ns = Clock.monotonic_ns() + Clock.seconds(60)
  while Fs.stat(its .. "/Application Support/use/use.db") == nil do
    assert(Clock.monotonic_ns() < until_ns, "the machine did not start in the sandbox")
    assert(Clock.sleep(Clock.ms(200)))
  end
  -- The first start copies the files to the disk and compiles the programs.
  assert(Clock.sleep(Clock.seconds(20)))
  quit(STORE_ID)
  -- macOS writes the settings of an app to their file some time after the app.
  local ends = Clock.monotonic_ns() + Clock.seconds(20)
  while true do
    local result = assert(Child.run({ "/usr/bin/plutil", "-extract", "theme", "raw", "-o", "-", its .. "/Preferences/" .. STORE_ID .. ".plist" }, { timeout_ns = Clock.seconds(10), stdout = "capture" }))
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
  bundle_for_store(archive .. "/Products/Applications/cosmic.app", given["BUILD_NUMBER"]!, PASSKEYS)
  assert(Fs.write(archive .. "/Info.plist", (ARCHIVE:gsub("%f[%w]ID%f[%W]", STORE_ID):gsub("%f[%w]BUILD%f[%W]", given["BUILD_NUMBER"]!):gsub("%f[%w]TEAM%f[%W]", given["APPLE_TEAM_ID"]!))))
  local passed = Testflight.send(archive, work, given)
  assert(Fs.remove_tree(work))
  return passed and Testflight.arrives("MAC_OS", given)
end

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
  quit(ID)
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
  elseif argv[1] == "sandbox" and #argv == 1 then
    sandbox()
  elseif argv[1] == "upload" and #argv == 1 then
    local given = Testflight.given()
    if given == nil then return 2 end
    return if upload(given) then 0 else 1 end
  elseif argv[1] == "install" and #argv <= 2 then
    install(argv[2])
  else
    local _, _ = Fs.stderr:write("usage: cmd/mac/main.tl make | check | install [RUN | made] | sandbox | upload\n")
    return 2
  end
  return 0
end
