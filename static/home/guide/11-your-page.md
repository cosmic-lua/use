# 11. your page

The page is made of files in your home folder. Open one, change it and click `Put`. Agents can change these files too, so you can ask an agent for a change.

## colors

[theme.tl](~/theme.tl) sets the colors, the fonts and the sizes, such as the smallest width of a column (`column_width`) or the size of a heading in a rendered text (`rendered.h1`). The file is Teal, but it can hold only values, and it never runs. The page uses a change at once. If the file has an error, the last theme stays, and `+Errors` names the line. Try a theme. Acme is light, the original is dark, and the other one follows your computer:

[Acme](<!cp ~/themes/acme.tl ~/theme.tl>) [Day and night](<!cp ~/themes/day-night.tl ~/theme.tl>) [Original](<!cp /use/theme.tl ~/theme.tl>)

To make a theme, change `theme.tl` and keep a copy in [~/themes/](~/themes/).

## the other files

The files whose names end in `.tl` hold only values, as `theme.tl` does. A file with an error has no effect until you correct it, and `+Errors` names the line.

- [settings.tl](~/settings.tl) sets the number of columns, the commands in new tags, and the model for new agents.
- [shortcuts.tl](~/shortcuts.tl) sets the keys. Each line has a key and what it does. Add the line `F2 = "Put",`, and F2 saves the text where you type.
- [kinds.tl](~/kinds.tl) sets which files open as rendered Markdown or as images. The line `[".meter"] = "meter",` opens each file `NAME.meter` with the view [meter](~/views/meter.tl).
- [words.tl](~/words.tl) has the words that `Talk` must know.
- [agent.md](~/agent.md) has the instructions for new agents.
- [start.sh](~/start.sh) runs when the machine starts.
- [~/apps/](~/apps/) and [~/lib/](~/lib/) have the programs. The app [windows](~/apps/windows/main.tl) draws this page and runs the commands in the tags. The app [plumb](~/apps/plumb/main.tl) decides what opens when you click a link or a word.

## go back to the original

The folder `/use` has the original of each file. A new version of the page replaces only the files that you did not change. If you changed one file of an app, the whole app stays as it is.

- Run `diff /use/theme.tl ~/theme.tl` to see what you changed.
- Run `cp /use/theme.tl ~/theme.tl` to restore a file. If you delete a file, `Restart` also restores it.
- If the page does not work after a change, add `?plain` to its address. The page then uses the originals and keeps your files, so that you can correct them.
- To see the page as it comes, open [use.cosmic.as/?new](https://use.cosmic.as/?new). Each load starts a new machine, without your files, keys and windows. The browser does not save it, and your normal page stays as it is.

## have more than one

An environment has its own files, keys and windows. [Switch](!Switch) lists yours, and a click on a name opens it. `Switch work` opens the environment `work`, and makes it if it is new. `Switch /` opens the first one. Choose any name with small letters, numbers, `_`, `-` and `.`. The programs of the one that you leave stop, and go on when you come back.

The apps open the one that you used last. On an iPhone or an iPad, programs work for about half a minute after you leave the app, or until you lock the device, and go on when you come back. In the page, `work` has the address [use.cosmic.as/~work](https://use.cosmic.as/~work). Unlike your normal page, it does not start without a network. Each one can be open in its own tab at the same time, and `Lock` locks only the one where you use it.

## look into the disk

All files of the home folder are in one SQLite database, and `cosmic sql` can read it. Its table `file` has a row for each file: the path from the home folder, the size, and the times in nanoseconds. Each button asks a question. Its line is then in the tag of `+cosmic`, so you can change it and press Enter:

- [The largest files](<!cosmic sql "SELECT path, size FROM file WHERE path IS NOT NULL ORDER BY size DESC LIMIT 20" ${DISK:-/disk}/machine.db>)
- [The files that changed in the last hour](<!cosmic sql "SELECT path, (unixepoch() - modified / 1000000000) / 60 AS minutes_ago FROM file WHERE kind = 'file' AND path NOT LIKE '/.%' AND unixepoch() - modified / 1000000000 BETWEEN 0 AND 3600 ORDER BY modified DESC" ${DISK:-/disk}/machine.db>), without those whose path starts with `/.`
- [The space of the files in each folder](<!cosmic sql "SELECT directory, count(*) AS files, sum(size) AS bytes FROM file WHERE kind = 'file' AND path IS NOT NULL GROUP BY directory ORDER BY bytes DESC" ${DISK:-/disk}/machine.db>), without its subfolders

The folder `/.made` has the page's own copies of the files that it gave you. Leave them as they are. Only read this database: a program that writes to it can damage your files. A new version of the page can change its tables. In the app for the Mac, this does not work after `Lock`.

## install the page

You can install the page as an app, and start it without a network.

- In Chrome, click Install in the address bar.
- On an iPhone, press Share, then Add to Home Screen. The app and Safari keep separate files there.

Next: [Connections](12-connections.md)
