# 2. commands

The page has a shell: `ls`, `grep`, `sed` and many other tools are here, and they work on your files. You can type a line in the window of a shell, or in the tag of any window.

[Show me](<!Guide 2>), step by step.

## a shell

[win](<!win>) opens a window with a `$` where you type. It starts in the folder of the window where you clicked. `exit` closes it.

One shell runs all lines of its window, so folders and variables last. More about it:

- Up and Down in the last line bring back the lines that ran. Above it, they move the cursor.
- To run a line again, click in it, change it if you want, and press Enter. It runs at the end.
- Lines that you type or paste while a command runs wait until it ends. `Stop` does not remove them.
- If a command asks for text, such as `read`, it receives the lines that you type while it runs.
- An app whose name begins with a capital letter, such as `Counter`, opens its own window.
- The words of the tags, such as `Map`, `New`, `Undo` and `Del`, do the same as in the tag of this window.

Programs that fill a whole terminal, such as `vim`, do not work there. To change a file, open it in a window. `help` lists all tools, and `help sort` describes one. [The guide to the shell](/docs/guides/shell.md) describes its language.

## a line in a tag

For one command you need no shell window. A line after the bar of a tag runs too, and its output gets a window of its own. The cursor goes there, unless you did something else before the output came. If you type `grep -n map *` in the tag of [practice/plan.md](~/practice/plan.md), the window `practice/+grep` shows the output. The line runs in the folder of the window, so `*` means the files in `practice`. To look for another word, press Cmd+K and then Up, change the line and press Enter. The same window shows the new output.

In the tag of a shell or an agent, Enter sends the line to that program. To execute it here instead, such as `Show 5 Windows`, hold Option and press Enter or click the line. If a part of it is selected, only that part runs. On a phone, tap the `▸` after the line, or in the app the one above the keyboard. In any other tag, each line runs alone, so `cd` lasts only for its line. `cd practice && ls` runs `ls` in `practice`, and its window is `practice/+ls`.

If the output is long, scroll in its window: an error can begin above the part that you see. A line that prints nothing opens no window. If the page cannot do something, a window whose name ends with `+Errors` says why.

A button in a text can run a line too: [Count slowly](<!for i in 1 2 3 4 5; do echo $i; sleep 1; done>). In the source of the text, it is `[Count slowly](<!for i in 1 2 3 4 5; do echo $i; sleep 1; done>)`.

## programs that continue

A program that runs for a long time has `Stop` in the tag of its window. For example, run `Clock`. The clock appears at the top right. It needs no window. To stop it, type `List` in the tag at the top and press Enter: it shows all windows and programs.

`Restart` starts the page again, as a reload does. It ends all programs, and those that can go on then do, such as `Clock`, a shell or an agent. It is not in a tag at first: type it in the tag at the top.

Next: [Files](03-files.md)
