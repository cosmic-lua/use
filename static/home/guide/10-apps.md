# 10. apps

An app is a program with a name that you can run in any tag. The parts of this page are apps, such as `Agent`, `List` and `Docs`.

## make one

An app of yours is a folder in [~/apps/](~/apps/) with a program `main.tl`. This one rolls a die:

1. Type `New ~/apps/Dice/main.tl` after the bar of this tag and press Enter.
2. Copy this program into the window, and click `Put`.

```tl
local Win = require("lib.win")

local own = Win.own
local events = Win.events()
Win.does(own, "view")

local function draw(text: string)
  assert(Win.write(own .. "/body", "# " .. text .. "\n\n[Roll](!roll)\n"))
end

draw("Roll the die")
for event in events do
  if event["kind"] == "press" and event["text"] == "roll" then
    draw("You rolled " .. tostring(math.random(6)))
  end
end
```

3. Type `Dice` in any tag and press Enter. Click `Roll`.

The program writes Markdown to the body of its own window, and gets an event for each click on a button. A link such as `[Roll](!roll)` is a button. [lib/win.tl](/use/lib/win.tl) lists what a program can do with windows, and [windows as files](/mnt/acme/README) describes them.

An app can have more files. All apps run from the folder `/use`, which has those of the page in [/use/apps/](/use/apps/) and its modules in [/use/lib/](/use/lib/). Your folders `~/apps` and `~/lib` are part of them. So `require("apps.Dice.faces")` is `~/apps/Dice/faces.tl`, and `require("lib.win")` is a module of the page. To check a program without running it, type `cd /use; cosmic check apps/Dice/main.tl` in this tag.

After you change the program, click `Stop` in the window of the app, and run it again.

`Dice --help` prints the help of the app. It is the comment at the start of the program, with `---` before each line, and the list of `Do` shows its first sentence. This works in each app that requires `lib.win`, so the app itself never gets `--help`. Put this line first in the program:

```tl
--- Rolls a die: `Dice`.
```

## a command for the window

A program knows the window where you ran its line: `Win.from()`, or `$FROMID` in the shell. This command shows another file in that window. Store it as `~/apps/Here/main.tl`, and run `Here /use/guide/11-your-page.md` in this tag. A name in a tag starts at the home folder:

```tl
local Win = require("lib.win")

Win.does(Win.from(), "name " .. (arg[1] or "") .. "\nget")
```

`Undo` brings the old file back.

Such an app is a word: it shows no window, unless it prints something. `Map`, `New`, `Undo`, `Put`, `Del` and the other words of the tags are such apps too, so they also work in a [shell](02-commands.md) and in scripts. Open [apps/Map/main.tl](/use/apps/Map/main.tl) to see one. [Your page](11-your-page.md) says how to make your own version of it.

## work with other windows

`Demo` shows the work with an agent, step by step. It opens files, makes columns, types in tags, and restores the columns at the end. It is a good example to read and to change:

[Run the demo](<!Demo>) [Open its program](<!/use/apps/Demo/main.tl>)

1. Make your own version: [cp -r /use/original/apps/Demo ~/apps](<!cp -r /use/original/apps/Demo ~/apps>). Open [~/apps/Demo/main.tl](<!~/apps/Demo/main.tl>) and find the sentence `ask Sam`. Write another one, and click `Put`.
2. Click `Run the demo`. The third comment has your words.
3. Add a step of your own to the list `steps`.

The demo uses these calls. Each works in any program:

```tl
local Win = require("lib.win")

-- Store the layout, to restore it later.
local before = assert(Win.read("columns/layout"))
-- Open a file, and get the id of its window at once.
local plan = assert(Win.open("~/practice/plan.md"))
-- Run a program in a new column.
local column = Win.column("trial")
local counter = assert(Win.run("Counter", column))
-- Type in the tag of a window, letter by letter.
assert(Win.type(plan, "hello", true))
Win.does(counter, "del")
assert(Win.write("columns/layout", before))
```

## forms, meters and charts

A code block with the name `form`, `meter` or `chart` is drawn in Markdown.

Open [practice/form.md](~/practice/form.md). It has a form and a button. Change the values, click `Show the values`, and click `Source` to see how the form is written.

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

[Counter](<!Counter>) is an app with a form and a meter. Its program is [apps/Counter/main.tl](/use/apps/Counter/main.tl). A block `todo` shows a list of steps, as an agent does: write each step on a line such as `[x] Build` or `[ ] Test`. To add a kind of block, write a program in [~/views/](~/views/). An example is [meter.tl](/use/views/meter.tl).

## apps that keep running

- An app runs until you click `Stop`, also if you reload the page.
- After `Restart`, or a new version of the page, an app goes on if it has said how, by `Win.resumes` of [lib/win.tl](/use/lib/win.tl). `Counter` does this after each press.
- To start an app each time the machine starts, add a line to `~/start.sh`, such as `echo run Dice > /mnt/acme/new/ctl`. This gives each program its own window.
- `Clock` is an app that needs no window. It shows the time at the top right.
- A program can serve files to all others, as the conversations with agents at /mnt/agent. Write it as `~/services/NAME.tl`, with `Service.run` of `cosmic docs cosmic.service`, and add its line to your own version of [lib/served.tl](/use/lib/served.tl). It starts with the machine, and again if it ends.
- A program can show its state in its tag, as an agent does. Use [lib/state.tl](/use/lib/state.tl) in Teal, or `echo works 40% Copying > /mnt/acme/$winid/status` in a script.
- A program can take a picture of what you see: [a picture of this page](<!cp /dev/screen page.png; plumb page.png>) is a copy of the file `/dev/screen`. `/dev/window` is the program's own window. In this version, the apps for the Mac and the iPhone cannot do this.

Next: [Your page](11-your-page.md)
