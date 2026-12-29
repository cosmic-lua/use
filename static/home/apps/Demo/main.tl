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

--- Adds a note about `text` in the window `id`, as a person does: select the text, type the words, press Enter.
local function comment(id: string, text: string, words: string)
  assert(Link.write(id .. "/marks", text))
  pause()
  assert(Link.type(id, words, true))
  pause()
  assert(Link.write(id .. "/ctl", "note " .. assert(Json.encode({ text = text, words = words }))))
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

--- The window of the plan, which the first step opens.
local plan = ""

local steps <const>: {Step} = {
  {
    title = "Select, then comment",
    text = "You **select** words in a window and **type**. The words that you type appear in the tag of that window. **Enter** adds them as a **note**.\n\nThe note goes to the window `+Notes` of the same folder. It is plain text: an address, your selection, and your words.",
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
    title = "Collect notes",
    text = "I add two more notes in `demo/plan.md`. A press on an **address** in `+Notes` shows the place, even if its lines have moved.",
    run = function()
      comment(plan, "the museum, then the river", "swap these if it rains")
      pause()
      comment(plan, "cat", "ask Sam")
    end,
  },
  {
    title = "Let an agent read them",
    text = "I type `read +Notes` in the tag of an agent. The agent reads the notes and **empties** the window, in one step.\n\nThe notes do not belong to one agent. Any program can take them with `win take +Notes/body`.",
    run = function()
      -- This makes the window of the agent larger.
      assert(Link.write(agent .. "/ctl", "show"))
      assert(Link.type(agent, "read +Notes", true))
      pause()
      assert(Link.ask(agent, "read +Notes"))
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

-- The columns of the demo close. The plan and the notes move to the last column that is left. The person can have closed the agent, or all windows that
-- were there before. The demo then ends without these two steps.
local _, _ = Link.write(agent .. "/ctl", "del")
local _, _ = Link.write("page/layout", before)
assert(Link.write(own .. "/ctl", "del"))
