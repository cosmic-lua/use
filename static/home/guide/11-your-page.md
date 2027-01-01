# 11. your page

The page is made of files in the folder [/use](/use/): its settings and all its programs. Each start restores that folder. To change something for good, make a file in your home folder. The page then uses your file instead. Your file takes in the original one by its name, and adds to it. So it has only your changes, and the rest stays up to date. `/use/original` is the folder `/use` without your programs, and `require("original.theme")` in a file gives what `/use/original/theme.tl` holds. Agents can do this too, so you can ask an agent for a change.

- A settings file goes into the home folder itself. This page shows how to begin one.
- An app goes into `~/apps`, with all its files: `cp -r /use/original/apps/Map ~/apps`.
- A module of the programs goes into `~/lib`, such as `~/lib/win.tl`. All programs then use yours. It can require the original, as `require("original.lib.win")`.

To go back to the original, delete your version, such as with `rm -r ~/apps/Map`. A folder in `~/apps` hides the whole app of that name, also if it is empty.

## colors

[theme.tl](/use/theme.tl) sets the colors, the fonts and the sizes, such as the smallest width of a column (`column_width`) or the size of a heading in a rendered text (`rendered.h1`). The file is Teal, but it can hold only values, and it never runs. The page uses a change at once. If the file has an error, the last theme stays, and `+Errors` names the line. Try a theme. Acme is light, the original is dark, and the other one follows your computer:

[Acme](<!cp /use/original/themes/acme.tl ~/theme.tl>) [Day and night](<!cp /use/original/themes/day-night.tl ~/theme.tl>) [Original](<!rm -f ~/theme.tl>)

Each button copies a theme to [~/theme.tl](<!~/theme.tl>), where you can change it. To write your own, [begin one](<!cp /use/own/theme.tl ~ && plumb ~/theme.tl>):

```teal
local Host = require("lib.host")
local came = require("original.theme")

local theme: Host.Theme = {
  ...came,
  colors = { ...came.colors!, paper = "#101418" },
}

return theme
```

`...came` takes in all values of the original, and the values after it replace them. A table inside, such as `colors`, takes in its own. If you leave out a value and do not take in the original, `+Errors` names the value. `original.themes.acme` is the theme Acme, so yours can begin with that one too.

## the other files

Each of these has an original, which says what each value can be. Your file takes it in and adds to it. Only `agent.md` cannot, so copy that one. `shortcuts.tl`, `kinds.tl` and `settings.tl` do it as a theme does. This is a [~/shortcuts.tl](<!~/shortcuts.tl>) with one more key and one key less:

```teal
local came = require("original.shortcuts")

local shortcuts: {string: string} = { ...came, F2 = "Put", ["Cmd+K"] = "" }

return shortcuts
```

The folder [/use/own](/use/own/) has files to begin with for `settings.tl`, `plumbing.tl`, `start.sh` and `namespace`, such as with `cp /use/own/settings.tl ~`.

The files whose names end in `.tl` hold only values, as `theme.tl` does. A file with an error has no effect until you correct it, and `+Errors` names the line.

- [settings.tl](/use/settings.tl) sets the number of columns, the commands in new tags, and the model for new agents.
- [shortcuts.tl](/use/shortcuts.tl) sets the keys. Each line has a key and what it does. `F2 = "Put"` makes F2 save the text where you type. `["Cmd+K"] = ""` removes a key.
- [kinds.tl](/use/kinds.tl) sets which files open as rendered Markdown or as images. The line `[".meter"] = "meter",` opens each file `NAME.meter` with the view [meter](/use/views/meter.tl). `""` opens a file as its source.
- [plumbing.tl](/use/plumbing.tl) sets what opens when you click a link or a word. The line `{ match = "BUG-([0-9]+)", to = "web", data = "https://bugs.example.com/%1" },` before `{ rules = came },` opens BUG-12 in the browser. Programs open things by the same rules ([/mnt/plumb](/mnt/plumb/README)).
- [agent.md](/use/agent.md) has the first text for new agents.
- [start.sh](/use/start.sh) runs when the machine starts.
- [namespace](/use/namespace) puts your folders `~/apps`, `~/lib`, `~/services` and `~/views` before those in `/use`, when the machine starts. The line `. /use/original/namespace` in yours runs the original one. It can also mount the [services of another machine](12-connections.md).
- [/use/apps/](/use/apps/) and [/use/lib/](/use/lib/) have the programs, with yours among them. The app [windows](/use/apps/windows/main.tl) draws this page and runs the commands in the tags.

## when something does not work

- A new version of the page does not change your files. A file that takes in the original gets its new values. If an app of yours does not work with it, copy the app again or delete your version.
- If the page does not work after a change, add `?plain` to its address. The page then uses the originals and keeps your files, so that you can correct them.
- To see the page as it comes, open [use.cosmic.as/?new](https://use.cosmic.as/?new). Each load starts a new machine, without your files, keys and windows. The browser does not save it, and your normal page stays as it is.

## have more than one

An environment has its own files, keys and windows. [Switch](!Switch) lists yours, and a click on a name opens it. `Switch work` opens the environment `work`, and makes it if it is new. `Switch /` opens the first one. Choose any name with small letters, numbers, `_`, `-` and `.`. The programs of the one that you leave stop, and go on when you come back.

The apps open the one that you used last. On an iPhone or an iPad, programs work for about half a minute after you leave the app, or until you lock the device, and go on when you come back. In the page, `work` has the address [use.cosmic.as/~work](https://use.cosmic.as/~work). Each one can be open in its own tab at the same time, and `Lock` locks only the one where you use it.

## look into the disk

All files of the home folder are in one SQLite database, and `cosmic sql` can read it. Its table `file` has a row for each file: the path from the home folder, the size, and the times in nanoseconds. Each button asks a question. Its line is then in the tag of `+cosmic`, so you can change it and press Enter:

- [The largest files](<!cosmic sql "SELECT path, size FROM file WHERE path IS NOT NULL ORDER BY size DESC LIMIT 20" ${DISK:-/disk}/machine.db>)
- [The files that changed in the last hour](<!cosmic sql "SELECT path, (unixepoch() - modified / 1000000000) / 60 AS minutes_ago FROM file WHERE kind = 'file' AND path NOT LIKE '/.%' AND unixepoch() - modified / 1000000000 BETWEEN 0 AND 3600 ORDER BY modified DESC" ${DISK:-/disk}/machine.db>), without those whose path starts with `/.`
- [The space of the files in each folder](<!cosmic sql "SELECT directory, count(*) AS files, sum(size) AS bytes FROM file WHERE kind = 'file' AND path IS NOT NULL GROUP BY directory ORDER BY bytes DESC" ${DISK:-/disk}/machine.db>), without its subfolders

Only read this database: a program that writes to it can damage your files. A new version of the page can change its tables. In the app for the Mac, this does not work after `Lock`.

## install the page

You can install the page as an app, and start it without a network.

- In Chrome, click Install in the address bar.
- On an iPhone, press Share, then Add to Home Screen. The app and Safari keep separate files there.

Next: [Connections](12-connections.md)
