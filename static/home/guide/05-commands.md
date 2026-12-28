# 5. commands

A line after the bar of a tag runs in a shell. `ls`, `grep`, `sed` and many other tools are here, and they work on your files. [The guide to the shell](/docs/guides/shell.md) describes them.

## try it

1. Open [practice/plan.md](~/practice/plan.md). Type `grep -n map *` after the bar of its tag and press Enter.
2. The window `practice/+grep` shows the output. The line runs in the folder of the window, so `*` means the files in `practice`.
3. Change the line to `grep -n snacks *` and press Enter. The same window shows the new output.

A command runs in the folder of its window. `cd practice && ls` runs `ls` in `practice`, and its window is `practice/+ls`.

If the output is long, scroll in its window: an error can begin above the part that you see. A line that prints nothing opens no window. If the page cannot do something, a window whose name ends with `+Errors` says why.

A button in a text can run a line too: [Count slowly](<!for i in 1 2 3 4 5; do echo $i; sleep 1; done>). In Markdown, write it as `[Count slowly](<!sleep 5; echo done>)`.

## run lines from a text

You can keep commands in a file and run them from there:

- Cmd+Enter runs the line at the cursor, in a text that you edit.
- Option+Enter runs the selected text.

## change text with commands

A line that starts with one of these signs works on the text of the window. If you select words first, it works only on them.

- `|sort` gives the text to `sort` and replaces it with the output.
- `<date` puts the output of `date` at the cursor, or in place of the selected words.
- `>wc` gives the text to `wc` and shows the output in a new window.

Try it with the plan. Click `Edit`, select the four lines of the list below `Bring`, and replace the line after the bar of its tag with `|sort`. The tag then ends with `| |sort`. Press Enter. `Undo` reverses it.

`Edit` with words changes the text without the shell:

- `Edit s/old/new/g` replaces each `old` with `new`. Without `g`, it replaces only the first one.
- `Edit 5,8d` deletes the lines 5 to 8.
- `Edit ,s/old/new/g` uses the whole text, even if you selected words.

[lib/edit.tl](~/lib/edit.tl) lists all commands of `Edit`.

## programs that continue

A program that runs for a long time has `Stop` in the tag of its window. Start it with `win run`, for example `win run Clock`. The clock appears at the top right. It needs no window, so use `List` to show or stop it.

If you reload the page, your programs continue. `Restart` ends all of them and starts the page again. It is not in a tag at first: type it in the tag at the top.

Next: [Notes](06-notes.md)
