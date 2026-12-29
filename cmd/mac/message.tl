--- Makes mac/Sources/Host/Message.swift: the messages of static/home/lib/host.tl for the Mac app and the iPhone app (static/home/tests/swift.tl).
--- @tree

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Proc = require("cosmic.proc")

local record Message
end

local PATH <const> = "mac/Sources/Host/Message.swift"

--- Writes the file, from the root of the repository.
function Message.make()
  local env = Env.all()
  env["COSMIC_TREE"] = "."
  local result = assert(Child.run({ assert(Proc.executable()), "-e", 'print(require("tests.swift").text())' }, { cwd = "static/home", env = env, stdout = "capture", timeout_ns = Clock.seconds(120) }))
  assert(Child.shell_status(result) == 0, "static/home/tests/swift.tl failed")
  -- A new time of the file makes Swift compile all again.
  if Fs.read(PATH) ~= result.stdout then assert(Fs.write(PATH, result.stdout or "")) end
end

return Message
