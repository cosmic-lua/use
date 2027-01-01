--- Shows the work with an agent, one step for each press on `Next`. It is also an example: a program can do with the windows all that a person does.
--- Change it, click `Put`, and run `Demo` again.
---
--- Each window has files, such as `ID/body` for its text and `ID/ctl` for commands. /use/guide/acme.md describes them, and /use/lib/win.tl reads and writes
--- them. `own` is the window of this program.

local Clock = require("cosmic.clock")
local Json = require("cosmic.json")
local State = require("lib.state")
local Win = require("lib.win")

local own = Win.own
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
  assert(Win.write(id .. "/marks", text))
  pause()
  assert(Win.type(id, words, true))
  pause()
  assert(Win.write(id .. "/ctl", "comment " .. assert(Json.encode({ text = text, words = words })) .. "\n"))
  assert(Win.type(id, ""))
  assert(Win.write(id .. "/marks", ""))
end

-- Store the layout, to restore it at the end. Then make two columns: one for this window, and one for the agent.
local before = assert(Win.read("columns/layout"))
local left = Win.column("demo")
local right = Win.column("agent")
assert(Win.write(own .. "/ctl", "tag +demo | "))
assert(Win.write(own .. "/ctl", "move " .. left))

-- The agent is a program too, /use/apps/Script/main.tl. Its answers are fixed.
local agent = assert(Win.run("Script", right))
assert(Win.write(agent .. "/ctl", "tag demo/+Agent | "))
-- The page shows only some columns. If it shows one, it is the one of this window, which comes last here.
assert(Win.act(right, "show"))
assert(Win.act(left, "show"))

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
      assert(Win.write(own .. "/ctl", "new ~/demo/plan.md"))
      plan = assert(Win.find("~/demo/plan.md")).id
      assert(Win.write(plan .. "/body", TEXT))
      assert(Win.write(plan .. "/ctl", "put\nview"))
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
      list = assert(Win.run("Comments demo/", right))
    end,
  },
  {
    title = "Let an agent work on them",
    text = "I type `Comments demo/` in the tag of an agent. The agent gets the open comments of that folder, **answers** each one and **closes** it.\n\nAn agent does this only when you say so. Without a folder, `Comments` means the comments on all open windows.",
    run = function()
      -- This makes the window of the agent larger.
      assert(Win.act(agent, "show"))
      assert(Win.type(agent, "Comments demo/", true))
      pause()
      -- A text that comes before the agent reads it would only be a text of the window.
      while Win.find(agent) ~= nil and Win.find(agent)!.state == "" do
        assert(Clock.sleep(Clock.ms(20)))
      end
      assert(Win.add(agent .. "/body", "Comments demo/"))
      -- The agent begins a moment later.
      pause()
      local _ = assert(Win.wait(agent))
      assert(Win.type(agent, ""))
    end,
  },
}

--- Replaces the text of this window. A link such as `[Next](!next)` is a button. A press on it comes back as an event.
local function show(text: string, buttons: string)
  assert(Win.write(own .. "/body", text .. "\n\n" .. buttons .. "\n"))
end

local events = Win.events()
assert(Win.write(own .. "/ctl", "view"))
show("# Work with an agent\n\nThis demo has " .. tostring(#steps) .. " steps and uses the windows of this page. Press Next for each step.\n\nThe agent here is a script with fixed answers. The demo is [a program](/use/apps/Demo/main.tl) that you can change.", "[Next](!next) [Close](!close)")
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
      show(text .. "\n\n**Now you.** Select words in `demo/plan.md`, type a comment, and press Enter. To start an agent with a real model, run `Agent`.\n\nYou can write such a demo too: copy [its program](/use/apps/Demo/main.tl) with `cp -r /original/apps/Demo ~/apps`, change it, and run `Demo` again.", "[Close the demo](!close)")
      assert(Win.act(own, "show"))
      State.done()
    end
  end
end

-- The columns of the demo close. The plan moves to the last column that is left. The person can have closed the agent, or all windows that
-- were there before. The demo then ends without these steps.
local _, _ = Win.write(list .. "/ctl", "delete")
local _, _ = Win.write(agent .. "/ctl", "delete")
local _, _ = Win.write("columns/layout", before)
assert(Win.write(own .. "/ctl", "delete"))
