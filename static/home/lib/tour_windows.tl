--- The tour of part 1 of the guide, guide/01-windows.md. lib/tour.tl runs it.

local Tour = require("lib.tour")

--- The windows of the steps, in the folder of the tour.
local PLAN <const>, ECHO <const>, DATE <const>, LS <const> = "plan.md", "+echo", "+date", "+ls"

--- Returns the text of the plan's tag before or after the bar.
local function side(after: boolean): string
  local left, right = Tour.tag(PLAN):match("^([^|]*)|%s*(.-)%s*$")
  return (if after then right else left end) or ""
end

local part: Tour.Part = {
  title = "Windows",
  page = "01-windows.md",
  steps = {
    {
      title = "click a command",
      text = "The line at the top of a window is its **tag**. It has the name of the window, and then words that are **commands**. I click `Source` in the tag of `tour/plan.md`, and the window shows the source of its text.",
      show = function()
        Tour.plan()
        Tour.press(PLAN, "Source")
      end,
      now = "Click `View` in the tag of [tour/plan.md](~/tour/plan.md). The text is rendered again.",
      done = function(): boolean return Tour.rendered(PLAN) end,
    },
    {
      title = "type a command",
      text = "The space after the **bar** (`|`) is for you. A line there runs when you press Enter. Its output gets a window, here `tour/+echo`.",
      show = function()
        Tour.plan()
        Tour.close({ DATE })
        Tour.line(PLAN, "echo hello")
      end,
      now = "Click after the bar in the tag of [tour/plan.md](~/tour/plan.md). Type `date`, and press Enter.",
      done = function(): boolean return Tour.body(DATE) ~= "" end,
    },
    {
      title = "close a window",
      text = "`Del` closes a window. A file stays when its window closes.",
      show = function()
        Tour.plan()
        if Tour.tag(ECHO) == "" then Tour.line(PLAN, "echo hello") end
        if Tour.tag(DATE) == "" then Tour.line(PLAN, "date") end
        Tour.press(ECHO, "Del")
      end,
      now = "Click `Del` in the tag of [tour/+date](~/tour/+date).",
      done = function(): boolean return Tour.tag(DATE) == "" end,
    },
    {
      title = "let Tab write",
      text = "Tab completes a word in a tag: a command, a program or the name of a file. I type `ec` and press Tab.",
      show = function()
        Tour.plan()
        Tour.close({ DATE })
        Tour.type(PLAN, "ec")
        Tour.complete(PLAN)
        Tour.write(PLAN, "ctl", "line")
      end,
      now = "Type `da` after the bar in the tag of [tour/plan.md](~/tour/plan.md), and press Tab. If you have no Tab key, press Skip.",
      done = function(): boolean return side(true) == "date" or Tour.body(DATE) ~= "" end,
    },
    {
      title = "undo",
      text = "Programs and agents can change your text too. I write `cake` in place of `snacks`, and `Undo` reverses that. Then I do it again.",
      show = function()
        Tour.plan()
        Tour.look(PLAN)
        Tour.write(PLAN, "ctl", "edit ,s/snacks/cake/")
        Tour.pause()
        Tour.press(PLAN, "Undo")
        Tour.write(PLAN, "ctl", "edit ,s/snacks/cake/")
      end,
      now = "Click `Undo` in the tag of [tour/plan.md](~/tour/plan.md). The snacks return.",
      done = function(): boolean return Tour.body(PLAN):find("snacks", 1, true) ~= nil end,
    },
    {
      title = "make a command",
      text = "A tag is only text. Each word that you write before the bar becomes a command. I add `ls` there and click it.",
      show = function()
        Tour.plan()
        Tour.close({ DATE, LS })
        Tour.look(PLAN)
        Tour.write(PLAN, "ctl", "tag " .. (side(false):gsub("%f[%w]date%f[%W]%s*", ""):gsub("%f[%w]ls%f[%W]%s*", "")) .. "ls | ")
        Tour.pause()
        Tour.press(PLAN, "ls")
      end,
      now = "Click just before the bar in the tag of [tour/plan.md](~/tour/plan.md), type `date` and a space, and click your new word.",
      done = function(): boolean
        return side(false):find("%f[%w]date%f[%W]") ~= nil and Tour.body(DATE) ~= ""
      end,
    },
  },
}

return part
