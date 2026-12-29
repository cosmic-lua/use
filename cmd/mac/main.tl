--- Makes and tests the Mac app (mac/), from the root of this repository, on a Mac with the command line tools of Xcode:
---
--- - `bin/cosmic cmd/mac/main.tl make` makes the app, o/mac/cosmic.app;
--- - `bin/cosmic cmd/mac/main.tl check` makes it and tests its windows. The pictures of the tests are in o/mac/check. It needs
---   Node for the programs that stand in for Claude Code and Antigravity (tests/data).
---
--- Both need o/machine, the machine of the app and its library (cmd/machine). The app also has the cosmic that runs this program, for the programs
--- beside its machine, and the files of the page that its machine needs.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")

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
  assert(Fs.write(APP .. "/Contents/Info.plist", INFO))
  -- A Mac with Apple silicon starts only signed programs. This signature names nobody.
  run({ "/usr/bin/codesign", "--force", "--sign", "-", APP }, 1)
  print(APP)
end

local function check()
  local program = build("check")
  lay(OUT .. "/parts")
  assert(Fs.remove_tree(OUT .. "/check"))
  assert(Fs.mkdirs(OUT .. "/check"))
  run({ program, OUT .. "/parts", OUT .. "/check", "tests/data" }, 12)
end

return function(argv: {string}): integer
  if argv[1] == "make" and #argv == 1 then
    make()
  elseif argv[1] == "check" and #argv == 1 then
    check()
  else
    local _, _ = Fs.stderr:write("usage: cmd/mac/main.tl make | check\n")
    return 2
  end
  return 0
end
