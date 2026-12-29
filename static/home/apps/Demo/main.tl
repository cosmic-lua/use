--- Shows the work with an agent, one step for each press on `Next`. It is also an example: a program can do with the windows all that a person does.
--- Change it, click `Put`, and run `Demo` again.
---
--- Each window has files, such as `ID/body` for its text and `ID/ctl` for commands. ~/guide/win.md describes them, and ~/lib/link.tl reads and writes
--- them. `own` is the window of this program.

local Clock = require("cosmic.clock")
local Json = require("cosmic.json")
local Link = require("lib.link")
local State = require("lib.state")

local own = Link.own
local TEXT <const> = [[# A trip in spring

We go by train, since it is much less trouble than a car would be for us.

## Days

- Friday: arrive, and eat near the station.
- Saturday: the museum, then the river.
- Sunday: home by noon.

## Open

Who feeds the cat?
]]

--- Gives the person time to see what happened.
local function pause() assert(Clock.sleep(Clock.ms(900))) end

--- Makes a comment on `text` in the window `id`, as a person does: select the text, type the words, press Enter.
local function comment(id: string, text: string, words: string)
  assert(Link.write(id .. "/marks", text))
  pause()
  assert(Link.type(id, words, true))
  pause()
  assert(Link.write(id .. "/ctl", "comment " .. assert(Json.encode({ text = text, words = words }))))
  assert(Link.type(id, ""))
  assert(Link.write(id .. "/marks", ""))
end

-- Store the layout, to restore it at the end. Then make two columns: one for this window, and one for the agent.
local before = assert(Link.read("page/layout"))
local left = assert(Link.write("page/ctl", "newcol"))
local right = assert(Link.write("page/ctl", "newcol"))
assert(Link.write(own .. "/tag", "+demo | "))
assert(Link.write(own .. "/ctl", "move " .. left))

-- The agent is a program too, ~/apps/Script/main.tl. Its answers are fixed.
local agent = assert(Link.run("Script", right))
assert(Link.write(agent .. "/tag", "demo/+Agent | "))
-- The page shows only some columns. If it shows one, it is the one of this window, which comes last here.
assert(Link.write(right .. "/ctl", "show"))
assert(Link.write(left .. "/ctl", "show"))

--- A step: its title, the text that this window shows, and what the program does.
local record Step
  title: string
  text: string
  run: function()
end

--- The window of the plan, which the first step opens, and that of the comments.
local plan, list = "", ""

local steps <const>: {Step} = {
  {
    title = "Select, then comment",
    text = "You **select** words in a window and **type**. The words that you type appear in the tag of that window. **Enter** adds them as a **comment**.\n\nIt stands under the paragraph, with a field for an answer. A click on the sign `▾1` at the end of the paragraph folds it, and another click opens it. The comment stays with its words if the text changes.",
    run = function()
      -- `new` also opens a file that is there already. `put` stores the text in the file.
      plan = assert(Link.write(own .. "/ctl", "new ~/demo/plan.md"))
      assert(Link.write(plan .. "/body", TEXT))
      assert(Link.write(plan .. "/ctl", "put\nview"))
      pause()
      comment(plan, "it is much less trouble than a car would be for us", "say this shorter")
    end,
  },
  {
    title = "List the comments",
    text = "I add two more comments. The program `Comments demo/` lists all open ones in that folder. A press on an **address** shows the place.\n\nThe comments are in the file `demo/plan.md.marks.svg`, so any program can read them.",
    run = function()
      comment(plan, "the museum, then the river", "swap these if it rains")
      pause()
      comment(plan, "cat", "ask Sam")
      list = assert(Link.run("Comments demo/", right))
    end,
  },
  {
    title = "Let an agent work on them",
    text = "I type `Comments demo/` in the tag of an agent. The agent gets the open comments of that folder, **answers** each one and **closes** it.\n\nAn agent does this only when you say so. Without a folder, `Comments` means the comments on all open windows.",
    run = function()
      -- This makes the window of the agent larger.
      assert(Link.write(agent .. "/ctl", "show"))
      assert(Link.type(agent, "Comments demo/", true))
      pause()
      assert(Link.ask(agent, "Comments demo/"))
    end,
  },
}

--- Replaces the text of this window. A link such as `[Next](!next)` is a button. A press on it comes back as an event.
local function show(text: string, buttons: string)
  assert(Link.write(own .. "/body", text .. "\n\n" .. buttons .. "\n"))
end

local events = assert(Link.follow(own))
assert(Link.write(own .. "/ctl", "view"))
show("# Work with an agent\n\nThis demo has " .. tostring(#steps) .. " steps and uses the windows of this page. Press Next for each step.\n\nThe agent here is a script with fixed answers. The demo is [a program](~/apps/Demo/main.tl) that you can change.", "[Next](!next) [Close](!close)")
State.blocked("press Next")

local at = 0
for event in events do
  if event["text"] == "close" then
    break
  elseif event["text"] == "next" and at < #steps then
    at = at + 1
    local step = assert(steps[at])
    local text = "# " .. tostring(at) .. " of " .. tostring(#steps) .. ": " .. step.title .. "\n\n" .. step.text
    show(text, "*Watch …*")
    State.working(step.title, ((at - 1) * 100) // #steps)
    step.run()
    if at < #steps then
      show(text, "[Next](!next) [Close](!close)")
      State.blocked("press Next")
    else
      show(text .. "\n\n**Now you.** Select words in `demo/plan.md`, type a comment, and press Enter. To start an agent with a real model, run `Agent`.\n\nYou can write such a demo too: change [its program](~/apps/Demo/main.tl), and run `Demo` again.", "[Close the demo](!close)")
      assert(Link.write(own .. "/ctl", "show"))
      State.done()
    end
  end
end

-- The columns of the demo close. The plan moves to the last column that is left. The person can have closed the agent, or all windows that
-- were there before. The demo then ends without these steps.
local _, _ = Link.write(list .. "/ctl", "del")
local _, _ = Link.write(agent .. "/ctl", "del")
local _, _ = Link.write("page/layout", before)
assert(Link.write(own .. "/ctl", "del"))
