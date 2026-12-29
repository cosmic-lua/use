--- The commit from which a host of the windows is made, for the app `Info`.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Proc = require("cosmic.proc")
local String = require("cosmic.string")

local record Commit
end

--- Returns the commit of this tree, or nil if git does not know it.
function Commit.now(): string?
  local named = Env.get("GITHUB_SHA")
  if named ~= nil and named:find("^%x+$") ~= nil then return named end
  local git = Proc.find("git")
  if git == nil then return nil end
  local ran, _ = Child.run({ git, "rev-parse", "HEAD" }, { stdout = "capture", stderr = "null", timeout_ns = Clock.seconds(20) })
  local commit = String.trim(if ran ~= nil and ran.ok then ran.stdout or "" else "" end)
  return if commit:find("^%x+$") ~= nil then commit else nil end
end

return Commit
