--- The tour of part 2 of the guide, guide/02-commands.md. lib/tour.tl runs it.

local Clock = require("cosmic.clock")
local Tour = require("lib.tour")

local PLAN <const>, ECHO <const>, GREP <const> = Tour.PLAN, "~/tour/+echo", "~/tour/+grep"

--- The id of the shell's window. Its name follows its folder.
local shell = ""

--- Returns true if the shell waits for a line.
local function ready(): boolean return Tour.body(shell):find("%$ $") ~= nil end

--- Opens the shell if it is not there, and gives it lines, one after the other.
local function lines(all: {string})
  if Tour.tag(shell) == "" then shell = Tour.start("Shell") end
  Tour.look(shell)
  for _, line in ipairs(all) do
    Tour.wait(ready)
    Tour.pause()
    Tour.write(shell .. "/ctl", "run " .. line)
    assert(Clock.sleep(Clock.ms(300)))
  end
end

local part: Tour.Part = {
  title = "Commands",
  page = "02-commands.md",
  steps = {
    {
      title = "a shell",
      text = "The page has a shell, with `ls`, `grep` and many other tools. They work on your files. `Shell` in any tag opens one, and I run `ls` in it.",
      show = function()
        Tour.close({ shell })
        lines({ "ls" })
        Tour.wait(ready)
      end,
      now = "Click after the last `$`, type `cat plan.md`, and press Enter.",
      done = function(): boolean
        return Tour.body(shell):find("We leave on Friday", 1, true) ~= nil
      end,
    },
    {
      title = "folders",
      text = "One shell runs all your lines, so its folder lasts. I go to `~/practice`. The name of the window follows.",
      show = function()
        lines({ "cd ~/practice" })
        Tour.wait(ready)
      end,
      now = "Go back: type `cd ~/tour` at the last `$`, and press Enter.",
      done = function(): boolean return Tour.tag(shell):find("^%s*tour/") ~= nil end,
    },
    {
      title = "stop a command",
      text = "`Stop` in the tag ends the command that runs. The shell stays. I start `sleep 60`, stop it, and start it again.",
      show = function()
        lines({ "sleep 60" })
        Tour.pause()
        Tour.press(shell, "Stop")
        lines({ "sleep 60" })
        Tour.wait(function(): boolean return not ready() end)
      end,
      now = "Click `Stop` in the tag of the shell.",
      done = ready,
    },
    {
      title = "no shell needed",
      text = "For one command, the tag of any window is enough. It runs in the folder of that window. I look for `map` in all files there.",
      show = function()
        Tour.plan()
        Tour.close({ GREP })
        Tour.line(PLAN, "grep -n map *")
      end,
      now = "Change my line in the tag of [tour/plan.md](~/tour/plan.md) to `grep -n snacks *`, and press Enter.",
      done = function(): boolean return Tour.body(GREP):find("snacks", 1, true) ~= nil end,
    },
    {
      title = "a button in a text",
      text = "A text can hold a line as a button. I write `[Say hello](<!echo hello>)` at the end of the plan.",
      show = function()
        local id = Tour.plan()
        Tour.close({ ECHO })
        Tour.look(id)
        Tour.write(id .. "/ctl", "edit")
        Tour.pause()
        Tour.write(id .. "/body", Tour.body(id) .. "\n[Say hello](<!echo hello>)\n")
        Tour.pause()
        Tour.press(id, "View")
      end,
      now = "Click `Say hello` in [tour/plan.md](~/tour/plan.md).",
      done = function(): boolean return Tour.body(ECHO):find("hello", 1, true) ~= nil end,
    },
  },
}

return part
