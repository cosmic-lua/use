# 2. commands

The page has a shell: `ls`, `grep`, `sed` and many other tools are here, and they work on your files. You can type a line in the window of a shell, or in the tag of any window.

## a shell

Click [Shell](<!Shell>). A window opens, with a `$` where you type. Its name ends with `+Shell`. Try these lines, each with Enter:

1. `pwd` prints the folder of the shell. The shell starts in the folder of the window where you clicked, here `guide`.
2. `cd ~/practice` goes to another folder. The name of the window becomes `practice/+Shell`.
3. `ls` lists the files there.
4. Type `cat pl` and press Tab. The page completes the name to `plan.md`. Press Enter to print the file.
5. `sleep 60` waits for a minute. Click `Stop` in the tag to end it. The shell stays.
6. `exit` closes the window.

One shell runs all lines of its window, so folders and variables last. More about it:

- To run a line again, click in it, change it if you want, and press Enter. It runs at the end.
- Lines that you type or paste while a command runs start after it, also after `Stop`.
- If a command asks for text, such as `read`, it receives the lines that you type while it runs.
- An app whose name begins with a capital letter, such as `Counter`, opens its own window.

Programs that fill a whole terminal, such as `vim`, do not work there. To change a file, open it in a window. [The guide to the shell](/docs/guides/shell.md) describes all tools.

## a line in a tag

For one command you need no shell window. A line after the bar of a tag runs too, and its output gets a window of its own:

1. Open [practice/plan.md](~/practice/plan.md). Type `grep -n map *` after the bar of its tag and press Enter.
2. The window `practice/+grep` shows the output. The line runs in the folder of the window, so `*` means the files in `practice`.
3. Change the line to `grep -n snacks *` and press Enter. The same window shows the new output.

Each of these lines runs alone, so `cd` lasts only for its line. `cd practice && ls` runs `ls` in `practice`, and its window is `practice/+ls`.

If the output is long, scroll in its window: an error can begin above the part that you see. A line that prints nothing opens no window. If the page cannot do something, a window whose name ends with `+Errors` says why.

A button in a text can run a line too: [Count slowly](<!for i in 1 2 3 4 5; do echo $i; sleep 1; done>). In Markdown, write it as `[Count slowly](<!for i in 1 2 3 4 5; do echo $i; sleep 1; done>)`.

## programs that continue

A program that runs for a long time has `Stop` in the tag of its window. Start it with `win run`, for example `win run Clock`. The clock appears at the top right. It needs no window, so use `List` to show or stop it.

If you reload the page, your programs continue. `Restart` ends all of them and starts the page again. It is not in a tag at first: type it in the tag at the top.

Next: [Files](03-files.md)
