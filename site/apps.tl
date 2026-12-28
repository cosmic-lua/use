--- Checks the Teal programs of the page. The home folder is not a tree of Teal alone, so its programs are copied to one: `lib` once, the apps and
--- the views that require it, boot.tl and tailnet.tl.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Failure = require("cosmic.failure")
local Files = require("site.files")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")

local record Apps
end

--- The tree of the copies. It stays, so that the next check is fast.
local TREE <const> = "o/check"

--- Returns the text of each file of the tree, by its path there.
local function programs(): {string: string}
  local out: mut {string: string} = { ["boot.tl"] = assert(Fs.read(Files.UI .. "/boot.tl")), ["tailnet.tl"] = assert(Fs.read(Files.UI .. "/tailnet.tl")) }
  -- The page makes a program of the views, one for each file.
  local views: mut {string} = { 'local Views = require("lib.views")\n', "Views.serve({" }
  for _, path in ipairs(Files.page()) do
    local name = path:match("^home/(.+%.tl)$")
    if name ~= nil then
      out[name] = assert(Fs.read(Files.UI .. "/" .. path))
      local view = name:match("^views/(.+)%.tl$")
      if view ~= nil then
        views[#views + 1] = "  " .. view .. ' = require("views.' .. view .. '"),'
      end
    end
  end
  views[#views + 1] = "})\n"
  out["all_views.tl"] = table.concat(views, "\n")
  return out
end

--- Checks all of them. The message of the failure has the faults.
function Apps.check(): (true) | (nil, Failure)
  assert(Fs.mkdirs(TREE))
  -- A file can go away while this reads them.
  local fine, wanted = pcall(programs)
  if not fine then return nil, Failure.new(tostring(wanted)) end
  for _, name in ipairs((assert(Fs.walk(TREE)))) do
    if wanted[name] == nil then assert(Fs.remove(TREE .. "/" .. name)) end
  end
  for name, text in pairs(wanted) do
    local path = TREE .. "/" .. name
    if Fs.read(path) ~= text then
      assert(Fs.mkdirs(Fs.dirname(path)))
      assert(Fs.write(path, text))
    end
  end
  local result, why = Child.run({ assert(Proc.executable()), "check" }, { cwd = TREE, stdout = "capture", stderr = "stdout", timeout_ns = Clock.seconds(300) })
  if result == nil then return nil, why end
  if Child.shell_status(result) ~= 0 then return nil, Failure.new(result.stdout or "") end
  return true
end

return Apps
