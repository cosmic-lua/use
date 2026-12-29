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

--- The app at Apple, for all platforms.
local BUNDLE <const> = "as.cosmic.app"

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

local function sign(given: {string: string}): string
  local now = Clock.now_ns() // 1000000000
  return Jose.sign(assert(Key.decode(given["ASC_KEY_P8"]! .. "\n")), { iss = given["ASC_ISSUER_ID"]!, iat = now, exp = now + 600, aud = "appstoreconnect-v1" }, { kid = given["ASC_KEY_ID"]!, typ = "JWT" })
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

--- What Apple says about a build.
local record Build
  number: string
  uploaded: string
  processing: string
  --- `nil` until someone said whether the app has encryption that the export rules name. Testers get no build before that.
  encryption: string
  state: string
end

--- Returns the newest builds for `platform`, which is `IOS` or `MAC_OS`.
local function builds(platform: string, given: {string: string}): {Build}
  local all: mut {Build} = {}
  local token = sign(given)
  for _, app in ipairs((ask("apps?fields[apps]=bundleId&filter[bundleId]=" .. BUNDLE, given))) do
    local found, details = ask("builds?filter[app]=" .. read(app) .. "&filter[preReleaseVersion.platform]=" .. platform .. "&sort=-uploadedDate&limit=10&include=buildBetaDetail&fields[builds]=version,uploadedDate,processingState,usesNonExemptEncryption,buildBetaDetail&fields[buildBetaDetails]=internalBuildState", given)
    local states: mut {string: string} = {}
    for _, detail in ipairs(details) do
      local of, its = read(detail)
      states[of] = tostring(its["internalBuildState"])
    end
    for _, build in ipairs(found) do
      local of, its = read(build)
      if its["usesNonExemptEncryption"] == nil or its["usesNonExemptEncryption"] == Json.null then
        local reply = assert(Http.request("PATCH", "https://api.appstoreconnect.apple.com/v1/builds/" .. of, { headers = { Authorization = "Bearer " .. token, ["Content-Type"] = "application/json" }, timeout_ns = Clock.seconds(60), classical = true,
          body = '{"data":{"type":"builds","id":"' .. of .. '","attributes":{"usesNonExemptEncryption":false}}}' }))
        print("answered for build " .. tostring(its["version"]) .. ": " .. tostring(reply.status))
      end
      all[#all + 1] = { number = tostring(its["version"]), uploaded = tostring(its["uploadedDate"]), processing = tostring(its["processingState"]), encryption = tostring(its["usesNonExemptEncryption"]), state = states[of] or "?" }
    end
  end
  return all
end

--- Writes what Apple says about the newest builds.
function Testflight.report(given: {string: string})
  for _, platform in ipairs({ "IOS", "MAC_OS" }) do
    for _, build in ipairs(builds(platform, given)) do
      print(("%s build %s of %s: %s, encryption %s, %s"):format(platform, build.number, build.uploaded, build.processing, build.encryption, build.state))
    end
  end
end

--- Waits until the testers can install the build that was sent for `platform`. Returns false if Apple does not give it to them. An upload alone does not say that.
function Testflight.arrives(platform: string, given: {string: string}): boolean
  local number = given["BUILD_NUMBER"]!
  local last = "Apple does not list it"
  for _ = 1, 30 do
    -- Apple has the build already, so a request that fails says nothing about it.
    local asked, all = pcall(builds, platform, given)
    local none: {Build} = {}
    for _, build in ipairs(if asked then all else none end) do
      if build.number == number then last = build.processing .. ", " .. build.state end
    end
    if last:find("IN_BETA_TESTING", 1, true) ~= nil then
      print("testflight: the testers can install build " .. number)
      return true
    end
    if last:find("MISSING_EXPORT_COMPLIANCE", 1, true) ~= nil or last:find("INVALID", 1, true) ~= nil or last:find("FAILED", 1, true) ~= nil then
      local _, _ = Fs.stderr:write("testflight: the testers cannot install build " .. number .. ": " .. last .. "\n")
      return false
    end
    assert(Clock.sleep(Clock.seconds(20)))
  end
  print("testflight: it is not known yet if the testers can install build " .. number .. ": " .. last .. ". `cmd/ios/main.tl builds` says it later")
  return true
end

return Testflight
