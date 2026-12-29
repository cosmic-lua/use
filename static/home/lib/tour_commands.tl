--- The tour of part 2 of the guide, guide/02-commands.md. lib/tour.tl runs it.

local Tour = require("lib.tour")

--- The windows of the steps, in the folder of the tour.
local PLAN <const>, ECHO <const>, GREP <const> = "plan.md", "+echo", "+grep"

--- The id of the shell's window. Its name follows its folder.
local shell = ""

--- Returns true if the shell waits for a line.
local function ready(): boolean return Tour.body(shell):find("%$ $") ~= nil end

--- Gives the shell the line `line`. Opens a new shell if there is none, or if the old one does not wait for a line.
local function enter(line: string)
  if Tour.tag(shell) == "" or not Tour.wait(ready, 2) then
    Tour.close({ shell })
    shell = Tour.start("Shell")
    Tour.wait(ready, 10)
  end
  Tour.look(shell)
  Tour.pause()
  Tour.write(shell, "ctl", "run " .. line)
  Tour.pause()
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
        enter("ls")
      end,
      now = "Click after the last `$` of [tour/+Shell](~/tour/+Shell), type `cat plan.md`, and press Enter.",
      done = function(): boolean
        return Tour.body(shell):find("We leave on Friday", 1, true) ~= nil
      end,
    },
    {
      title = "folders",
      text = "One shell runs all your lines, so its folder lasts. I go to `~/practice`. The name of the window follows.",
      show = function()
        Tour.folder("practice")
        enter("cd ~/practice")
        Tour.wait(function(): boolean return Tour.tag(shell):find("^%s*practice/") ~= nil end, 5)
      end,
      now = "Go back: type `cd ~/tour/` at the last `$` of [practice/+Shell](~/practice/+Shell), and press Enter.",
      done = function(): boolean return Tour.tag(shell):find("^%s*tour%d*/") ~= nil end,
    },
    {
      title = "stop a command",
      text = "`Stop` in the tag ends the command that runs. The shell stays. I start `sleep 600`, stop it, and start it again.",
      show = function()
        enter("sleep 600")
        Tour.press(shell, "Stop")
        enter("sleep 600")
        Tour.wait(function(): boolean return not ready() end, 10)
      end,
      now = "Click `Stop` in the tag of [tour/+Shell](~/tour/+Shell).",
      done = ready,
    },
    {
      title = "no shell needed",
      text = "For one command, the tag of any window is enough. It runs in the folder of that window. I look for `map` in all files there.",
      show = function()
        Tour.plan()
        Tour.close({ GREP })
        Tour.line(PLAN, "grep -n map *")
        -- The window of a line that still runs is not free for the line of the person.
        Tour.wait(function(): boolean
          return Tour.body(GREP) ~= "" and Tour.tag(GREP):find(" Stop", 1, true) == nil
        end, 10)
      end,
      now = "Look for the snacks: type `grep -n snacks *` after the bar in the tag of [tour/plan.md](~/tour/plan.md), and press Enter.",
      done = function(): boolean return Tour.body(GREP):find("snacks", 1, true) ~= nil end,
    },
    {
      title = "a button in a text",
      text = "A text can hold a line as a button. I write `[Say hello](<!echo hello>)` at the end of the plan.",
      show = function()
        Tour.plan()
        Tour.close({ ECHO })
        Tour.look(PLAN)
        Tour.write(PLAN, "ctl", "edit")
        Tour.pause()
        Tour.write(PLAN, "body", Tour.body(PLAN) .. "\n[Say hello](<!echo hello>)\n")
        Tour.pause()
        Tour.press(PLAN, "View")
      end,
      now = "Click `Say hello` in [tour/plan.md](~/tour/plan.md).",
      done = function(): boolean return Tour.body(ECHO):find("hello", 1, true) ~= nil end,
    },
  },
}

return part
