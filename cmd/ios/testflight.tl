--- Sends an app to TestFlight with Xcode, for cmd/ios and cmd/mac. Apple keeps the certificate and makes the profile (Xcode's cloud signing), so the only
--- secret is the key.
---
--- @tree

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")

local record Testflight
end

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
<key>destination</key><string>export</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>TEAM</string>
<key>manageAppVersionAndBuildNumber</key><false/>
<key>testFlightInternalTestingOnly</key><true/>
</dict></plist>
]]

--- Runs xcodebuild, whose output the person sees, and returns whether it passed.
function Testflight.xcodebuild(words: {string}): boolean
  local argv: mut {string} = { assert(Proc.find("xcodebuild")) }
  for _, word in ipairs(words) do
    argv[#argv + 1] = word
  end
  local result = assert(Child.run(argv, { timeout_ns = Clock.seconds(60 * 15) }))
  return Child.shell_status(result) == 0
end

--- Returns the variables of [`NEEDS`], or nil after it said which one is not set.
function Testflight.given(): {string: string}?
  local given: mut {string: string} = {}
  for _, need in ipairs(NEEDS) do
    local value = Env.get(need.name) or ""
    if value == "" then
      local _, _ = Fs.stderr:write("testflight: " .. need.name .. " is not set: " .. need.about .. "\n")
      return nil
    end
    given[need.name] = value
  end
  return given
end

--- Signs the archive of Xcode at `archive` and sends it. The folder `work` gets the files for that, and the caller removes it.
function Testflight.send(archive: string, work: string, given: {string: string}): boolean
  local key, options = work .. "/key.p8", work .. "/export.plist"
  assert(Fs.write(options, (EXPORT:gsub("TEAM", given["APPLE_TEAM_ID"]!))))
  assert(Fs.write(key, given["ASC_KEY_P8"]! .. "\n", 0x180))
  local ok = Testflight.xcodebuild({ "-exportArchive", "-archivePath", archive, "-exportOptionsPlist", options, "-exportPath", work .. "/export",
    "-allowProvisioningUpdates", "-authenticationKeyPath", key, "-authenticationKeyID", given["ASC_KEY_ID"]!,
    "-authenticationKeyIssuerID", given["ASC_ISSUER_ID"]! })
  local _, _ = Child.run({ "/bin/sh", "-c", "cd " .. work .. "/export && ls -la && pkgutil --expand-full *.pkg x && codesign -d --entitlements - --xml x/*/Payload/*.app x/Payload/*.app 2>/dev/null | plutil -convert xml1 -o - - ; codesign -dvv x/*/Payload/*.app; find x -name embedded.provisionprofile -exec security cms -D -i {} \\; | grep -A6 'Entitlements\\|associated'" }, { timeout_ns = Clock.seconds(120) })
  return ok
end

return Testflight
