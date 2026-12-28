# 11. your page

The page is made of files in your home folder. Open one, change it and click `Put`. Agents can change these files too, so you can ask an agent for a change.

## colors

[theme.tl](~/theme.tl) sets the colors, the fonts and the sizes, such as the smallest width of a column (`column_width`). The file is Teal, but it can hold only values, and it never runs. The page uses a change at once. If the file has an error, the last theme stays, and `+Errors` names the line. Try a theme. Acme is light, the original is dark, and the other one follows your computer:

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

## install the page

You can install the page as an app, and start it without a network.

- In Chrome, click Install in the address bar.
- On an iPhone, press Share, then Add to Home Screen. The app and Safari keep separate files there.

Next: [Connections](12-connections.md)
