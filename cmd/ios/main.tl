--- Builds the app for the iPhone and the iPad (ios/), from the root of this repository, on a Mac with Xcode 26 or newer:
---
--- - `bin/cosmic cmd/ios/main.tl build` compiles it for the simulator and for a device, without a signature;
--- - `bin/cosmic cmd/ios/main.tl upload` signs it and sends it to TestFlight. The workflow `ios` runs this. It needs the variables of
---   cmd/ios/testflight.tl.

local Fs = require("cosmic.fs")
local Testflight = require("cmd.ios.testflight")

local function build(): boolean
  for _, platform in ipairs({ "iOS Simulator", "iOS" }) do
    local passed = Testflight.xcodebuild({ "-project", "ios/cosmic.xcodeproj", "-scheme", "cosmic", "-configuration", "Release", "-quiet",
      "-destination", "generic/platform=" .. platform, "-derivedDataPath", "o/ios/build", "CODE_SIGNING_ALLOWED=NO", "build" })
    if not passed then return false end
  end
  return true
end

local function upload(given: {string: string}): boolean
  local work = assert(Fs.mkdtemp("ios-"))
  local archive = work .. "/cosmic.xcarchive"
  -- The archive has no signature. The export makes it, with the certificate that Apple keeps.
  local passed = Testflight.xcodebuild({ "-project", "ios/cosmic.xcodeproj", "-scheme", "cosmic", "-configuration", "Release", "-quiet",
    "-destination", "generic/platform=iOS", "-archivePath", archive, "DEVELOPMENT_TEAM=" .. given["APPLE_TEAM_ID"]!,
    "CURRENT_PROJECT_VERSION=" .. given["BUILD_NUMBER"]!, "CODE_SIGNING_ALLOWED=NO", "archive" })
  passed = passed and Testflight.send(archive, work, given)
  assert(Fs.remove_tree(work))
  return passed
end

return function(argv: {string}): integer
  if argv[1] == "build" and #argv == 1 then
    return if build() then 0 else 1 end
  elseif argv[1] == "upload" and #argv == 1 then
    local given = Testflight.given()
    if given == nil then return 2 end
    return if upload(given) then 0 else 1 end
  else
    local _, _ = Fs.stderr:write("usage: cmd/ios/main.tl build | upload\n")
    return 2
  end
end
