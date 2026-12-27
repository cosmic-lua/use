# use

This page has columns, and a column has windows. Each has a tag, the line at its top. A window has a body below its tag. Here the body is the file `home.md`, rendered.

A program holds all of this. A click does what any program or agent can do too.

## Tags

A tag is text. Click in it and type. Its first word is the name of the file.

A word in color is a command. Click it, or press Enter in it:

- `Edit` and `View` show the body as text, or rendered.
- `Get` loads the file. `Put` saves the body to it, and is there when you changed something.
- `Del` closes the window. `Stop` ends what runs there.
- `New`, `Sort` and `Delcol` are for a column, and `Newcol` for the page. `Home` in the tag of the page opens this text, and `Back` there goes to where you were before a jump.

## Programs

What stands after the bar in a tag is a line for the shell. Press Enter there to run it. A new window shows what it prints.

In a body that you edit, Cmd and Enter runs the line at the cursor, or what is selected.

Press these to try it:

[List the windows](<!win ls>) [Count slowly](<!for i in 1 2 3 4 5; do echo $i; sleep 1; done>) [A window with buttons](<!cosmic /use/counter.tl>)

The last one is a program that draws its window in Markdown. A press on its buttons goes to the program. Its text is [counter.tl](/use/counter.tl).

## Folders

A window works in the folder of its name, so one called `proj/plan.md` works in `proj`. A line that you run there runs in that folder, and a name in the text begins there.

What comes of it is named there too: `proj/+ls`, `proj/+Errors`, `proj/+Notes`, `proj/+agent`. A question goes to the agent of that folder, or else to the nearest one above it. To work in a folder, open it: `win plumb proj/`.

## Work with an agent

Select some words in this text, type what you want, and press Enter. What you type goes to the tag, and what you selected goes with it to the agent.

`Ask` in the tag does the same with nothing selected, and in a window whose text you edit.

`Note` in the tag makes a note of it in place of asking, and so does Shift and Enter. Notes collect in the window `+Notes`, which is text that you can change. Each begins with its address, such as `home.md:5`. The quotation below it finds the place again when the text has changed.

To give the notes to an agent, type `read +Notes` in its tag. It reads them and empties the window.

[Show me, step by step](<!cosmic /use/demo.tl>). The agent here is a script for now.

## Jumps

A press on a link or an address jumps to it, and you can type at once. `Back` in the tag of the page returns you, and so does Back of the browser. When you close a window, you are again where you came from.

Hold Cmd or Ctrl and click any word to follow it. What a word means is decided by a program, [plumb.tl](plumb.tl). Change it and press `Put`, and the next press goes by your version.

## Windows as files

A program reads and changes the windows by `win`:

- `win ls` lists them, each with its number.
- `win cat 2/body` prints the body of window 2, and `win cat 2/tag` its tag.
- `win cat +Notes/body` does it by the name. `win take +Notes/body` leaves the window empty too.
- `win write 2/body WORDS` changes it. Without words it takes the standard input.
- `win write 2/ctl del` does what `Del` does. The other lines are `view`, `edit`, `get`, `put`, `stop`, `open FILE` and `run WORDS`.
- `win plumb home.md:5` shows line 5 of that text. A press on such an address does the same. In a text that you edit, hold Cmd or Ctrl.
- `win follow 2` prints each thing that happens there.

Without a number, `win write body` means the window that shows the program.

## Sizes and places

The box at the left of a tag moves its window or column:

- Drag it to change the size, or to put it in another place.
- Click it to give the most room to that window or column. Click it again to share the room equally.

Your files and windows are kept in this browser.
