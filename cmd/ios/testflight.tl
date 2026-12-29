--- Sends an app to TestFlight with Xcode, for cmd/ios and cmd/mac. Apple keeps the certificate and makes the profile (Xcode's cloud signing), so the only
--- secret is the key.
---
--- @tree

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Http = require("cosmic.http")
local Jose = require("cosmic.jose")
local Json = require("cosmic.json")
local Key = require("cosmic.key")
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
<key>destination</key><string>upload</string>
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
  return Testflight.xcodebuild({ "-exportArchive", "-archivePath", archive, "-exportOptionsPlist", options, "-exportPath", work .. "/export",
    "-allowProvisioningUpdates", "-authenticationKeyPath", key, "-authenticationKeyID", given["ASC_KEY_ID"]!,
    "-authenticationKeyIssuerID", given["ASC_ISSUER_ID"]! })
end

--- Returns the answer of App Store Connect to `path`: its lists `data` and `included`.
local function ask(path: string, given: {string: string}): {Json.Value}, {Json.Value}
  local now = Clock.now_ns() // 1000000000
  local token = Jose.sign(assert(Key.decode(given["ASC_KEY_P8"]! .. "\n")), { iss = given["ASC_ISSUER_ID"]!, iat = now, exp = now + 600, aud = "appstoreconnect-v1" }, { kid = given["ASC_KEY_ID"]!, typ = "JWT" })
  local reply = assert(Http.get("https://api.appstoreconnect.apple.com/v1/" .. path, { headers = { Authorization = "Bearer " .. token }, timeout_ns = Clock.seconds(60), classical = true, fail_status = true }))
  local its = Json.decode_object(reply.body)!
  return Json.array_of(its["data"]) or {}, Json.array_of(its["included"]) or {}
end

--- Returns the id of `one`, which is a thing in such a list, and its attributes.
local function read(one: Json.Value): string, {string: Json.Value}
  local its = Json.object_of(one) or {}
  return Json.string_of(its["id"]) or "", Json.object_of(its["attributes"]) or {}
end

--- Writes what Apple says about the newest builds of the app `bundle`, and which groups of testers get them.
function Testflight.builds(bundle: string, given: {string: string})
  local apps = ask("apps?fields[apps]=bundleId&filter[bundleId]=" .. bundle, given)
  for _, app in ipairs(apps) do
    local id = read(app)
    local groups = ask("apps/" .. id .. "/betaGroups?fields[betaGroups]=isInternalGroup,hasAccessToAllBuilds", given)
    for n, group in ipairs(groups) do
      local _, its = read(group)
      print(("group %d: internal %s, gets all builds %s"):format(n, tostring(its["isInternalGroup"]), tostring(its["hasAccessToAllBuilds"])))
    end
    local builds, details = ask("builds?filter[app]=" .. id .. "&sort=-uploadedDate&limit=20&include=buildBetaDetail&fields[builds]=version,uploadedDate,processingState,usesNonExemptEncryption,buildBetaDetail&fields[buildBetaDetails]=internalBuildState", given)
    local states: mut {string: string} = {}
    for _, detail in ipairs(details) do
      local of, its = read(detail)
      states[of] = tostring(its["internalBuildState"])
    end
    for _, build in ipairs(builds) do
      local of, its = read(build)
      print(("build %s of %s: %s, encryption %s, %s"):format(tostring(its["version"]), tostring(its["uploadedDate"]), tostring(its["processingState"]), tostring(its["usesNonExemptEncryption"]), states[of] or "?"))
    end
  end
end

return Testflight
