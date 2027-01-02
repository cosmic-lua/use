--- Builds the app for the iPhone and the iPad (ios/), from the root of this repository, on a Mac with Xcode 26 or newer. It needs o/machine, the machine
--- of the app and its library (cmd/machine):
---
--- - `bin/cosmic cmd/ios/main.tl build` compiles the app and its test for a device, without a signature. Each pull request that changes them runs this;
--- - `bin/cosmic cmd/ios/main.tl test` tests it in the simulator. The result, with pictures, is in o/ios/test.xcresult;
--- - `bin/cosmic cmd/ios/main.tl upload` signs it and sends it to TestFlight. The workflow `ios` runs this. It needs the variables of
---   cmd/ios/testflight.tl;
--- - `bin/cosmic cmd/ios/main.tl builds` says what Apple did with the last builds, with the same variables.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Fs = require("cosmic.fs")
local Message = require("cmd.mac.message")
local Proc = require("cosmic.proc")
local Commit = require("site.commit")
local Testflight = require("cmd.ios.testflight")

local MACHINE <const> = "o/machine"

local function copy(from: string, to: string)
  assert(Fs.write(to, assert(Fs.read(from))))
end

--- Puts the files of the machine and its library where Xcode takes them.
local function lay()
  local to = "o/ios/parts"
  assert(Fs.remove_tree(to))
  assert(Fs.mkdirs(to .. "/boot/lib"))
  assert(Fs.mkdirs(to .. "/lock"))
  copy("static/lock.tl", to .. "/lock/lock.tl")
  assert(Fs.copy_tree("static/home", to .. "/home"))
  -- The page has no tests either (site/files.tl).
  assert(Fs.remove_tree(to .. "/home/tests"))
  assert(Fs.remove_tree(to .. "/home/o"))
  assert(Fs.copy_tree("static/fonts", to .. "/fonts"))
  copy("static/boot.tl", to .. "/boot/main.tl")
  assert(Fs.mkdirs(to .. "/node"))
  copy("static/tailnet.tl", to .. "/node/tailnet.tl")
  -- The first program runs before the files are in the machine, so it has its own copy of this module.
  copy("static/home/lib/own.tl", to .. "/boot/lib/own.tl")
  copy(MACHINE .. "/cosmic.db", to .. "/cosmic.db")
  copy(MACHINE .. "/compiled", to .. "/boot/compiled")
  assert(Fs.remove_tree("mac/CosmicHost.xcframework"))
  assert(Fs.copy_tree(MACHINE .. "/CosmicHost.xcframework", "mac/CosmicHost.xcframework"))
  Message.make()
end

local function build(): boolean
  lay()
  -- `build` leaves out the test. The app has no code of its own for the simulator, so one platform is enough.
  return Testflight.xcodebuild({ "-project", "ios/cosmic.xcodeproj", "-scheme", "cosmic", "-configuration", "Release", "-quiet",
    "-destination", "generic/platform=iOS", "-derivedDataPath", "o/ios/build", "ARCHS=arm64", "CODE_SIGNING_ALLOWED=NO", "build-for-testing" })
end

--- Tests the app in the simulator of `device`.
local function test(device: string): boolean
  lay()
  assert(Fs.remove_tree("o/ios/test.xcresult"))
  -- The first start of a simulator takes minutes, and Xcode does not wait that long for the app.
  local booted = assert(Child.run({ assert(Proc.find("xcrun")), "simctl", "bootstatus", device, "-b" }, { timeout_ns = Clock.seconds(60 * 8) }))
  if Child.shell_status(booted) ~= 0 then return false end
  -- An app without a signature has no keychain, and the machine is not saved. This one names nobody.
  return Testflight.xcodebuild({ "-project", "ios/cosmic.xcodeproj", "-scheme", "cosmic", "-quiet", "-destination", "platform=iOS Simulator,name=" .. device,
    "-derivedDataPath", "o/ios/build", "-resultBundlePath", "o/ios/test.xcresult", "ARCHS=arm64", "CODE_SIGN_IDENTITY=-", "COSMIC_COMMIT=" .. (Commit.now() or ""), "test" })
end

local function upload(given: {string: string}): boolean
  lay()
  local work = assert(Fs.mkdtemp("ios-"))
  local archive = work .. "/cosmic.xcarchive"
  -- The archive has no signature. The export makes it, with the certificate that Apple keeps.
  local passed = Testflight.xcodebuild({ "-project", "ios/cosmic.xcodeproj", "-scheme", "cosmic", "-configuration", "Release", "-quiet",
    "-destination", "generic/platform=iOS", "-archivePath", archive, "DEVELOPMENT_TEAM=" .. given["APPLE_TEAM_ID"]!,
    "CURRENT_PROJECT_VERSION=" .. given["BUILD_NUMBER"]!, "CODE_SIGNING_ALLOWED=NO", "COSMIC_COMMIT=" .. (Commit.now() or ""), "archive" })
  passed = passed and Testflight.send(archive, work, given)
  assert(Fs.remove_tree(work))
  return passed and Testflight.arrives("IOS", given)
end

return function(argv: {string}): integer
  if argv[1] == "build" and #argv == 1 then
    return if build() then 0 else 1 end
  elseif argv[1] == "test" and #argv <= 2 then
    return if test(argv[2] or "iPhone 17") then 0 else 1 end
  elseif argv[1] == "builds" and #argv == 1 then
    local given = Testflight.given()
    if given == nil then return 2 end
    Testflight.report(given)
    return 0
  elseif argv[1] == "upload" and #argv == 1 then
    local given = Testflight.given()
    if given == nil then return 2 end
    return if upload(given) then 0 else 1 end
  else
    local _, _ = Fs.stderr:write("usage: cmd/ios/main.tl build | test [DEVICE] | upload | builds\n")
    return 2
  end
end
