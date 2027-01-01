--- Runs one app as another app with extra arguments.

local Env = require("cosmic.env")
local Fs = require("cosmic.fs")
local Help = require("lib.help")
local Own = require("lib.own")
local Proc = require("cosmic.proc")
local sys = require("cosmic.sys")

local record App
end

Help.answer()

--- Replaces this program with the app `name`, run with the arguments `words`.
function App.become(name: string, words: {string})
  local program = Own.app(name)
  assert(sys.chdir(Own.CAME))
  local env = Env.all()
  env["PWD"] = Own.CAME
  local argv: mut {string} = { assert(Proc.executable()), program }
  for _, word in ipairs(words) do
    argv[#argv + 1] = word
  end
  local _, _ = Fs.stderr:write(name .. ": " .. tostring(Proc.exec(argv, { env = env })) .. "\n")
  Proc.exit(1)
end

return App
