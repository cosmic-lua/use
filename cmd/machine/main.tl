--- Writes what the apps (mac/, ios/) take from cosmic to o/machine: the library that runs `cosmic machine` in the process of an app, and the database of cosmic
--- itself. It works on each system. NATIVE is the folder in which `native-host.tar.gz` of a release of cosmic was unpacked, or to which `bin/zig build
--- native-host --prefix NATIVE` in a checkout of cosmic installed the library. The library and the database must be from the same cosmic, so the cosmic of
--- that release or checkout runs this program, from the root of this repository:
---
--- `bin/cosmic cmd/machine/main.tl NATIVE`
---
--- It also compiles the programs of a start there (site/builds.tl), and keeps that cosmic. After a change of the programs, `o/machine/cosmic
--- cmd/machine/main.tl` compiles them again. An app with older ones works, but compiles the programs that changed at its first start, and `cmd/mac/main.tl check` then fails.

local Builds = require("site.builds")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")

local MACHINE <const> = "o/machine"
--- The names of the libraries that cosmic builds, with those of Apple.
local SYSTEMS <const> = {
  { from = "aarch64-ios", to = "ios-arm64", platform = "ios", variant = "" },
  { from = "aarch64-ios-simulator", to = "ios-arm64-simulator", platform = "ios", variant = "<key>SupportedPlatformVariant</key><string>simulator</string>" },
  { from = "aarch64-macos", to = "macos-arm64", platform = "macos", variant = "" },
}

local function copy(from: string, to: string)
  assert(Fs.write(to, assert(Fs.read(from))))
end

--- Returns the database that the program `path` has in it.
local function database_of(path: string): string
  local bytes = assert(Fs.read(path))
  local at: integer = 0
  while true do
    at = assert((bytes:find("SQLite format 3\0", at + 1, true)), "no database in " .. path)
    local page, _ = string.unpack(">I2", bytes, at + 16)
    local pages, _ = string.unpack(">I4", bytes, at + 28)
    -- The program has these words too, with no header after them.
    if page == 4096 and pages > 0 and at + page * pages - 1 <= #bytes then
      return bytes:sub(at, at + page * pages - 1)
    end
  end
end

--- Writes the library and the database.
local function machine(native: string)
  assert(Fs.remove_tree(MACHINE))
  local framework = MACHINE .. "/CosmicHost.xcframework"
  local listed = ""
  for _, one in ipairs(SYSTEMS) do
    local to = framework .. "/" .. one.to
    assert(Fs.mkdirs(to .. "/Headers"))
    copy(native .. "/native/" .. one.from .. "/libcosmic-host.a", to .. "/libcosmic-host.a")
    copy(native .. "/native/host.h", to .. "/Headers/host.h")
    assert(Fs.write(to .. "/Headers/module.modulemap", 'module CosmicHost {\n  header "host.h"\n  export *\n}\n'))
    listed = listed .. "<dict><key>LibraryIdentifier</key><string>" .. one.to .. "</string><key>LibraryPath</key><string>libcosmic-host.a</string>" ..
      "<key>HeadersPath</key><string>Headers</string><key>SupportedArchitectures</key><array><string>arm64</string></array>" ..
      "<key>SupportedPlatform</key><string>" .. one.platform .. "</string>" .. one.variant .. "</dict>\n"
  end
  assert(Fs.write(framework .. "/Info.plist", '<?xml version="1.0" encoding="UTF-8"?>\n' ..
      '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n<plist version="1.0"><dict>\n' ..
      "<key>AvailableLibraries</key><array>\n" .. listed .. "</array>\n" ..
      "<key>CFBundlePackageType</key><string>XFWK</string><key>XCFrameworkFormatVersion</key><string>1.0</string>\n</dict></plist>\n"))
  local cosmic = assert(Proc.executable())
  assert(Fs.write(MACHINE .. "/cosmic.db", database_of(cosmic)))
  copy(cosmic, MACHINE .. "/cosmic")
  assert(Fs.chmod(MACHINE .. "/cosmic", 0x1ed))
end

return function(argv: {string}): integer
  if #argv > 1 then
    local _, _ = Fs.stderr:write("usage: cmd/machine/main.tl [NATIVE]\n")
    return 2
  end
  if argv[1] ~= nil then machine(argv[1]!) end
  Builds.make("static", MACHINE .. "/compiled", { "static/lock.tl", "static/tailnet.tl" })
  return 0
end
