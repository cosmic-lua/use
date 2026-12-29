--- The messages for the Mac app and the iPhone app (tests/swift.tl). No Mac is here, so this finds what the compiler of Swift would find later.
--- The files of the apps are not in this tree, so run it with `--all` if only they changed.

local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Swift = require("tests.swift")
local Test = require("cosmic.test")

Test.policy{ env = { "USE_ROOT" }, requires = { "env:USE_ROOT" } }

local ROOT <const> = assert(Fs.absolute(Env.get("USE_ROOT") or "."))

local function test_the_types_of_swift()
  local text = Swift.text()
  for _, one in ipairs({ "  public var kind: Kind\n", "  public var theme: Style?\n", "    public var windows: [Row]\n", "    public var markdown: Bool\n", "    public var to: Spot?\n", "  public var times: Named<String>?\n" }) do
    assert(text:find(one, 1, true) ~= nil, one)
  end
end

local function test_both_apps_know_each_kind()
  for _, path in ipairs({ "mac/Sources/Desk/Page.swift", "ios/App/Page.swift" }) do
    local text = assert(Fs.read(ROOT .. "/" .. path))
    local cases: mut {string} = {}
    for line in text:gmatch("\n    case (%.[^\n:]+):") do
      cases[#cases + 1] = line .. ","
    end
    local all = " " .. table.concat(cases, " ")
    for _, kind in ipairs(Swift.kinds()) do
      assert(all:find(" %." .. kind .. "%f[%W]") ~= nil, path .. " does nothing for the message " .. kind)
    end
  end
end
