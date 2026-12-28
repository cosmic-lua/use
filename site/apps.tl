--- Checks the Teal programs of the page. In the page each app is a tree of its own, with the folder `lib` in it, so this lays them out like that.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Defer = require("cosmic.defer")
local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")

local record Apps
end

--- Copies the folder `from` to `to`.
local function copied(from: string, to: string)
  for _, name in ipairs((assert(Fs.walk(from)))) do
    assert(Fs.mkdirs(Fs.dirname(to .. "/" .. name)))
    assert(Fs.write(to .. "/" .. name, assert(Fs.read(from .. "/" .. name))))
  end
end

--- Checks each app in `ui`/home/apps, the views, boot.tl, tailnet.tl and the bridge. The faults go to the standard output.
function Apps.check(ui: string): (true) | (nil, Failure)
  local work, why = Fs.mkdtemp("use-check-")
  if work == nil then return nil, why end
  local _ <close> = Defer.new(function() local _, _ = Fs.remove_tree(work) end)
  local home = ui .. "/home"
  local bad: mut {string} = {}
  --- Checks the tree `name`, once its own files are there.
  local function checked(name: string)
    copied(home .. "/lib", work .. "/" .. name .. "/lib")
    print("== " .. name)
    local result = assert(Child.run({ assert(Proc.executable()), "check" }, { cwd = work .. "/" .. name, timeout_ns = Clock.seconds(120) }))
    if Child.shell_status(result) ~= 0 then bad[#bad + 1] = name end
  end
  for _, app in ipairs((assert(Fs.list(home .. "/apps")))) do
    copied(home .. "/apps/" .. app, work .. "/" .. app)
    checked(app)
  end
  assert(Fs.mkdirs(work .. "/boot"))
  assert(Fs.write(work .. "/boot/main.tl", assert(Fs.read(ui .. "/boot.tl"))))
  checked("boot")
  assert(Fs.mkdirs(work .. "/tailnet"))
  assert(Fs.write(work .. "/tailnet/main.tl", assert(Fs.read(ui .. "/tailnet.tl"))))
  checked("tailnet")
  copied("../cmd/bridge", work .. "/bridge")
  checked("bridge")
  -- The page makes a program of the views, one for each file.
  copied(home .. "/views", work .. "/all_views/views")
  local lines: mut {string} = { 'local Views = require("lib.views")\n', "Views.serve({" }
  for _, file in ipairs((assert(Fs.list(home .. "/views")))) do
    local name = file:gsub("%.tl$", "")
    lines[#lines + 1] = "  " .. name .. ' = require("views.' .. name .. '"),'
  end
  lines[#lines + 1] = "})\n"
  assert(Fs.write(work .. "/all_views/main.tl", table.concat(lines, "\n")))
  checked("all_views")
  if #bad > 0 then
    return nil, Failure.new("these programs of the page have faults, listed above: " .. table.concat(bad, ", "))
  end
  return true
end

return Apps
