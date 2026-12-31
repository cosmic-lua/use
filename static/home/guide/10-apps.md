# 10. apps

An app is a program with a name that you can run in any tag. The parts of this page are apps, such as `Agent`, `List` and `Docs`.

## make one

An app is a folder in [~/apps/](~/apps/) with a program `main.tl`. This one rolls a die:

1. Type `New ~/apps/Dice/main.tl` after the bar of this tag and press Enter.
2. Copy this program into the window, and click `Put`.

```tl
local Link = require("lib.link")

local own = Link.own
local events = assert(Link.follow(own))
assert(Link.write(own .. "/ctl", "view"))

local function draw(text: string)
  assert(Link.write(own .. "/body", "# " .. text .. "\n\n[Roll](!roll)\n"))
end

draw("Roll the die")
for event in events do
  if event["kind"] == "press" and event["text"] == "roll" then
    draw("You rolled " .. tostring(math.random(6)))
  end
end
```

3. Type `Dice` in any tag and press Enter. Click `Roll`.

The program writes Markdown to the body of its own window, and gets an event for each click on a button. A link such as `[Roll](!roll)` is a button. [lib/link.tl](~/lib/link.tl) lists what a program can do with windows, and [windows as files](win.md) describes them.

An app can have more files. The program finds them by their path from the home folder: `require("apps.Dice.faces")` is `~/apps/Dice/faces.tl`. To check a program without running it, type `cd ~; cosmic check apps/Dice/main.tl` in this tag.

After you change the program, click `Stop` in the window of the app, and run it again.

## a command for the window

A program knows the window where you ran its line: `Link.from`, or `$FROMID` in the shell. This command shows another file in that window. Store it as `~/apps/Here/main.tl`, and run `Here guide/11-your-page.md` in this tag. A name in a tag starts at the home folder:

```tl
local Link = require("lib.link")

assert(Link.write(Link.from .. "/tag", (arg[1] or "") .. " Edit Get Del |"))
assert(Link.write(Link.from .. "/ctl", "get"))
```

`Undo` brings the old file back.

Such an app is a word: it shows no window, unless it prints something. `Map`, `New`, `Undo`, `Put`, `Del` and the other words of the tags are such apps too, so they also work in a [shell](02-commands.md) and in scripts. Open [apps/Map/main.tl](~/apps/Map/main.tl) to see one, or change it. If you delete your version, the original comes back.

## work with other windows

`Demo` shows the work with an agent, step by step. It opens files, makes columns, types in tags, and restores the columns at the end. It is a good example to read and to change:

[Run the demo](<!Demo>) [Open its program](<!~/apps/Demo/main.tl>)

1. Open the program and find the sentence `ask Sam`. Write another one, and click `Put`.
2. Click `Run the demo`. The third comment has your words.
3. Add a step of your own to the list `steps`.

The demo uses these calls. Each works in any program:

```tl
local Link = require("lib.link")

-- Open a file, and get the id of its window at once.
local plan = assert(Link.write(Link.own .. "/ctl", "open ~/practice/plan.md"))
-- Run a program in a new column.
local column = assert(Link.write("page/ctl", "newcol"))
local counter = assert(Link.run("Counter", column))
assert(Link.write(counter .. "/ctl", "show"))
-- Type in the tag of a window, letter by letter.
assert(Link.type(plan, "hello", true))
-- Store the layout, and restore it later.
local before = assert(Link.read("page/layout"))
assert(Link.write("page/layout", before))
```

## forms, meters and charts

A code block with the name `form`, `meter` or `chart` is drawn in Markdown.

Open [practice/form.md](~/practice/form.md). It has a form and a button. Change the values, click `Show the values`, and click `Edit` to see how the form is written.

A button in the same window gets the values. A line of the shell gets them as variables, and an app gets them as `values` in the event.

The other blocks show numbers. A chart has a line for each name, with its number:

```meter
done 3/4
```

```chart
Monday 12
Tuesday 30
```

If the names are times, it draws a line over time. A line without a number is the heading:

```chart
minutes to the office
2026-12-01T08:00:00Z 31
2026-12-02T08:00:00Z 28
2026-12-04T08:00:00Z 44
2026-12-07T08:00:00Z 26
```

Three numbers show how far the values of a name spread: half of them are up to the first number, 95% up to the second one, and the third one is the most.

```chart
minutes on the way
bus 24 41 55
bicycle 19 23 26
```

[Counter](<!Counter>) is an app with a form and a meter. Its program is [apps/Counter/main.tl](~/apps/Counter/main.tl). A block `todo` shows a list of steps, as an agent does: write each step on a line such as `[x] Build` or `[ ] Test`. To add a kind of block, write a program in [~/views/](~/views/), such as [meter.tl](~/views/meter.tl).

## apps that keep running

- An app runs until you click `Stop`, also if you reload the page.
- To start an app each time the machine starts, add a line to [start.sh](~/start.sh), such as `win run Dice`. `win run` gives each program its own window.
- `win run Clock` starts an app that needs no window. It shows the time at the top right.
- A program can show its state in its tag, as an agent does. Use [lib/state.tl](~/lib/state.tl) in Teal, or `win state working 40% Copying` in a script.

Next: [Your page](11-your-page.md)
