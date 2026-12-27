--- Holds the lists of [`node.shell_commands`] to what the cosmic that builds this says of itself.

local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local ShellCommands = require("node.shell_commands")
local Test = require("cosmic.test")

Test.policy{ profiles = { "cosmic" }, grants = { { path = "o/bin", letters = "rx" } } }

local function help(words: {string}, tmp: string): string
  local program = Test.cosmic(words, { cwd = tmp, stdout = "capture", timeout_ns = Clock.seconds(30) })
  return assert(Child.run(program.argv, program.options)).stdout!
end

local function test_each_command_of_the_shell_is_there(tmp: string)
  local names = ShellCommands.names("")
  -- Its lines begin with two spaces, and the titles of its parts with none.
  for line in help({ "sh", "-c", "help" }, tmp):gmatch("\n  ([^\n]+)") do
    for name in line:gmatch("%S+") do
      assert(names[name] == true, name)
    end
  end
end

local function test_each_verb_is_there(tmp: string)
  for verb in help({ "help" }, tmp):gmatch("\n  cosmic (%l+)") do
    -- The desktop's own, which cosmic had once.
    assert(ShellCommands.VERBS[verb] == true or verb == "desktop", verb)
  end
end
