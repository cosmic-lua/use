# 1. windows

Each window has two parts:

- The **tag** is the line at the top.
- The **body** is the text below it.

A tag is text. Click in it and type. The guide uses the names of the keys of a Mac. On other computers, Cmd is Ctrl and Option is Alt.

Look at the tag of this window. It has three parts:

- The first word is the **name** of the window. Here it is the name of a file.
- The words after the name are **commands**. Click a word to run it.
- After the **bar** (`|`) is space for you. Type a line there and press Enter to run it.

The commands show when the mouse rests on the name or on `…`, or while you type in the tag. A click to the right of the bar `|` puts the cursor there. Otherwise `…` stands for them, and it is blue if a text is not saved. On a phone, tap the tag. The apps for the Mac, the iPhone and the iPad always show the commands.

If this window is small, click the small box at the left of its tag. The window then gets the most space.

## see it, then do it

[Show me](<!Guide 1>)

The page shows each action in its own windows, and then you do it. The guide sees that, and goes on. You can go back, skip a step or stop at any time. Your windows return to their places at the end.

If you prefer a window where you type one line after the other, as in a terminal, click [win](<!win>). [The next part](02-commands.md) begins with it.

## the lines that ran

After a line ran, the bar is empty again, ready for another line. Press Up to bring back the last line, change it and press Enter. Up goes further back, and Down returns to what you typed. In a window with output, the first line of this history is the one that made it.

## names

The part of a name before the slash is a folder. If the part after it starts with `+`, the window is not a file. It is the output of a program, or a text that you did not save.

If you delete the bar by accident, type `|` again. The page then knows where your line begins.

## let the page complete a word

Type the start of a word in a tag and press Tab. The page completes the word:

- The first word after the bar becomes a command, a program or a command of the shell.
- A later word becomes the name of a file or a folder. After `Move`, `Column` or `Model` it becomes a value for that command.
- A word that starts with `+` becomes the name of a window.

If several names match, Tab writes the part that they share, and the right side of the tag lists them. Press Tab again to go through the list, and Shift+Tab to go back, or click a name. Escape returns the word that you typed.

## commands that light up

A command is dim while it has nothing to do. These commands are after `Del` in a window where you can type:

- `Put` saves a text to its file. `Undo` reverses a change, and `Redo` makes it again.
- When you change a text, `Put` and `Undo` light up. `Undo` also reverses the changes of programs and agents.
- `Stop` appears while a program runs in the window. It ends the program.

## your own commands

You can write any word before the bar. The word is then a command that you can click:

- The name of a file opens the file.
- Any other word is a line for the shell, such as `date`.

Type `date` after `Del` in this tag, and click it. To remove the word, delete it as you delete any text.

The line at the top of the page is a tag too. Its commands are for the whole page. The line above the windows of a column is the tag of that column.

If you do not know a command, find it in [the list of all commands](commands.md).

Next: [Commands](02-commands.md)
