--- Builds the app for the iPhone and the iPad (ios/), from the root of this repository, on a Mac with Xcode 26 or newer:
---
--- - `bin/cosmic cmd/ios/main.tl build` compiles it for the simulator and for a device, without a signature;
--- - `bin/cosmic cmd/ios/main.tl upload` signs it and sends it to TestFlight. The workflow `ios` runs this. It needs the variables of
---   [`NEEDS`].
---
--- Apple keeps the certificate and makes the profile (Xcode's cloud signing), so the only secret is the key.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")

--- The variables that `upload` needs.
local NEEDS <const> = {
  { name = "APPLE_TEAM_ID", about = "the team, from Membership details at developer.apple.com" },
  { name = "ASC_KEY_ID", about = "the ID of a team key of App Store Connect, with the role Admin" },
  { name = "ASC_ISSUER_ID", about = "the issuer ID, which stands above the list of the keys" },
  { name = "ASC_KEY_P8", about = "the text of the .p8 file of that key" },
  { name = "BUILD_NUMBER", about = "a number that is higher than the one of each earlier upload" },
}

--- How Xcode exports the archive. TestFlight gives such a build only to the testers of the team, so that Apple does not review it.
local EXPORT <const> = [[
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>upload</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>TEAM</string>
<key>manageAppVersionAndBuildNumber</key><false/>
<key>testFlightInternalTestingOnly</key><true/>
</dict></plist>
]]

--- Runs xcodebuild, whose output the person sees, and returns whether it passed.
local function xcodebuild(words: {string}): boolean
  local argv: mut {string} = { assert(Proc.find("xcodebuild")) }
  for _, word in ipairs(words) do
    argv[#argv + 1] = word
  end
  local result = assert(Child.run(argv, { timeout_ns = Clock.seconds(60 * 15) }))
  return Child.shell_status(result) == 0
end

local function build(): boolean
  for _, platform in ipairs({ "iOS Simulator", "iOS" }) do
    local passed = xcodebuild({ "-project", "ios/cosmic.xcodeproj", "-scheme", "cosmic", "-configuration", "Release", "-quiet",
      "-destination", "generic/platform=" .. platform, "-derivedDataPath", "o/ios/build", "CODE_SIGNING_ALLOWED=NO", "build" })
    if not passed then return false end
  end
  return true
end

local function upload(given: {string: string}): boolean
  local work = assert(Fs.mkdtemp("ios-"))
  local key, archive, options = work .. "/key.p8", work .. "/cosmic.xcarchive", work .. "/export.plist"
  assert(Fs.write(options, (EXPORT:gsub("TEAM", given["APPLE_TEAM_ID"]!))))
  -- The archive has no signature. The export makes it, with the certificate that Apple keeps.
  local passed = xcodebuild({ "-project", "ios/cosmic.xcodeproj", "-scheme", "cosmic", "-configuration", "Release", "-quiet",
    "-destination", "generic/platform=iOS", "-archivePath", archive, "DEVELOPMENT_TEAM=" .. given["APPLE_TEAM_ID"]!,
    "CURRENT_PROJECT_VERSION=" .. given["BUILD_NUMBER"]!, "CODE_SIGNING_ALLOWED=NO", "archive" })
  if passed then
    assert(Fs.write(key, given["ASC_KEY_P8"]! .. "\n", 0x180))
    passed = xcodebuild({ "-exportArchive", "-archivePath", archive, "-exportOptionsPlist", options, "-exportPath", work .. "/export",
      "-allowProvisioningUpdates", "-authenticationKeyPath", key, "-authenticationKeyID", given["ASC_KEY_ID"]!,
      "-authenticationKeyIssuerID", given["ASC_ISSUER_ID"]! })
  end
  assert(Fs.remove_tree(work))
  return passed
end

return function(argv: {string}): integer
  if argv[1] == "build" and #argv == 1 then
    return if build() then 0 else 1 end
  elseif argv[1] == "upload" and #argv == 1 then
    local given: mut {string: string} = {}
    for _, need in ipairs(NEEDS) do
      local value = Env.get(need.name) or ""
      if value == "" then
        local _, _ = Fs.stderr:write("ios: " .. need.name .. " is not set: " .. need.about .. "\n")
        return 2
      end
      given[need.name] = value
    end
    return if upload(given) then 0 else 1 end
  else
    local _, _ = Fs.stderr:write("usage: cmd/ios/main.tl build | upload\n")
    return 2
  end
end
