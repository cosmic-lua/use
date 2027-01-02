# all commands and keys

Click a command in a tag, or type it after the bar and press Enter. It does the same in each tag: `Delcol` in the tag of a window closes the column of that window, and `Put` in the tag of a column is for the window that you used last. In a shell and in a script, a command is for the window of the shell or the script.

`NAME --help` tells what the command or the app `NAME` does and which words it takes, such as `Move --help` or `Comments --help`. In the tag of a window, `Look --help` searches for that word. In the tag of an agent, such a line goes to the agent as a message.

## in the tag of a window

- `Source`, `View`: show the source, or the rendered text.
- `Get`, `Put`: load the file, or save it.
- `Undo`, `Redo`: reverse the last change, or make it again.
- `Del`: close the window.
- `Stop`: end the program in the window.
- `Send`, `Now`: send the text to an agent. `Now` interrupts the agent. You can add these words to any tag.
- `New NAME`: open a file, or a new one. Without a name, open an empty window.
- `Move 3`, `Move b`, `Move 3b`: move the window to column 3, before the window b, or both.
- `Swap b`, `Swap 3b`: exchange the window with another one.
- `Maximize`, `Share`, `Collapse`: give the window all the space, its share from before, or only its tag. A click on the handle does these in turn.
- `Window b`: go to the window with that letter in the column.
- `Look WORDS`: find the words ([Selecting and finding](04-selecting.md)).
- `Next`, `Previous`: go to the next or the previous match, or place that has the selected text.
- `More`, `Less`, `All`: select a larger part, a smaller part, or the whole text.
- `Run`: run the selected text, or the line at the cursor. In a window with `Send` in its tag, such as `+Plan`, `Run` sends the text.
- `Comment`: write a comment on the selected text, in a window below it. If nothing is selected, show the comment at the cursor, or the next one ([Comments](06-comments.md)).
- `Comments`: list the open comments on all windows. `Comments practice/` lists those on the files of that folder.
- `Bar`: go to the line after the bar.
- `Sort size`, `Sort changed`, `Sort name`: sort a list of files. If the list has that order already, it turns around.
- `|LINE`, `<LINE`, `>LINE`: use the text with a line of the shell ([Selecting and finding](04-selecting.md)).
- `Edit COMMAND`: change the text, such as `Edit s/old/new/g` ([lib/edit.tl](/use/lib/edit.tl)).

## in the tag of a column

- `New`: open an empty window in the same folder.
- `Swap 1`: exchange the column with column 1.
- `Delcol`: close the column. Its windows move to the column beside it.

## in the tag of the page

- `Go plan`: go to the window or the file whose name fits the letters best. `Do undo` does the command that fits best. Both show a list in the place of the tag while you type.
- `Back`: return to the place before a jump. It works in the tag of a window too.
- `Newcol`: make a column.
- `Tidy`: close empty columns and the output of programs that ended.
- `List`: list all windows.
- `Map`: show all windows, small.
- `Draw`: draw on the active window. Its tag gets `Pen`, `Arrow`, `Box`, `Text`, `Erase` and `Done`.
- `Show 3 Columns`: show three columns. `Show 3 Windows`: show three windows in this column, or in the tag of the page, in each column without a number of its own. `Show Windows` ends the number of a column. `Column 3` goes to column 3, and `Left` and `Right` go to the next column.
- `Restart`: end all programs, and start the page again.
- `Lock`: lock your files with a passkey. `Lock new` makes another passkey, if the first one is gone and the files are not locked.
- `Switch work`: open the environment `work`, with its own files, keys and windows. `Switch` lists all of them.

## in the tag of an agent

- `Context`: show how full the context of the agent was after each answer, with the tokens and the price. In another tag, write the id of a conversation after it.
- `Work`: give the open comments on all windows to the agent. `Work practice/` gives it those on the files of that folder.
- `Model`, `Effort`, `Key`: change the model, its effort or the key.

## apps

- `win`: open a shell in the folder of the window. There, `Stop` ends only the command that runs, and `exit` closes the window. `win LINE` runs one line in a window where the command reads what you type.
- `Agent`, `Gemini`, `GPT`, `OpenRouter`: start an agent that uses the API of a company with your key. `Agent anthropic` uses that of Anthropic. `Agent k3x9a7bq` shows the conversation with that id.
- `Agents`: list all conversations with agents, and show the one that you click. [One computer](07-agents.md) can serve them for all your machines.
- `Claude`: start the Claude Code of your computer as an agent. This needs two programs on your computer: see [An agent](07-agents.md).
- `Docs WORDS`: search the documentation.
- `GitHub`, `Tailnet`: connect the page.
- `Pulls`: list the open pull requests at GitHub. `Pulls cosmic-lua/use` lists those of one repository, and `Pulls cosmic-lua/use#266` opens one, to read, answer and merge it.
- `Keys`: list, add and delete the keys of your services. `Keys api.example.com` asks for the key of that host.
- `Measure`: show what is slow. `Measure SQL` runs a query on the records.
- `Info`: show the versions, the system, the disk and the connections, for a report of a fault. `Help` opens the list of the guide.
- `Bugs`: show the faults and ideas that you recorded. `Bugs add "The table is cut off"` records one, with the words that you selected in the window and the facts of `Info`. `Bugs attach ID` adds the image that you copied. An agent can record one too, and so can another machine ([/mnt/bugs](/mnt/bugs/README)).
- `Clock`: show the time at the top.
- `Guide`, `Guide 2`: show a part of the guide, step by step.
- `plumb ADDRESS`: open an address, as a click on it does, such as `plumb home.md:5`. The rules in /mnt/plumb/rules decide what opens ([Your page](11-your-page.md)).
- `todo '[x] Read' '[ ] Write'`: show a list of steps.
- `Counter`, `Demo`: examples. `Demo` uses the app `Script` in place of an agent.

## keys

On a computer that is not a Mac, use Ctrl for Cmd and Alt for Option. [shortcuts.tl](/use/shortcuts.tl) sets the line that each key runs. The key does the same as the line in a tag. An agent gets the lines that you type in its tag, so use the keys there, or Option and Enter:

- Cmd+Enter: `Run`.
- Cmd+Shift+Enter: `Now`.
- Cmd+Option+M: `Comment`.
- Cmd+K: `Bar`. Press it again, or press Escape, to return to the text.
- Cmd+P: `Go`, a list of the windows and files, in the tag of the window where you are, or in the apps in the tag at the top. Type a few letters, choose with Up and Down, and press Enter. Tab writes the chosen name, and Escape ends it.
- Cmd+Shift+P: `Do`, the same list for commands and programs, with the key of each. The commands of the window where you are come first, and in the tag of the page also those of the page. In Firefox, this key opens a private window, so type `Do`.
- Cmd+N: `New`. In a tab, browsers keep this key for themselves. It works in the page as an installed app of Chrome.
- Cmd+S: `Put`.
- Cmd+Z, Cmd+Shift+Z: `Undo` and `Redo`.
- Cmd+A: `All`. In a tag, select one side of the bar, then the whole tag.
- Option+Up, Option+Down: `More` and `Less`.
- Cmd+F: `Look`.
- Cmd+G, Cmd+Shift+G: `Next` and `Previous`.
- Cmd+1 to Cmd+9: `Column 1` to `Column 9`. Cmd+, and Cmd+. are `Left` and `Right`.

Some keys have no line there: Tab completes the word at the cursor in a tag or in a shell, Up and Down in a tag or in the last line of a shell bring back the lines that ran there, Escape ends a search, and Cmd and a click follow the word at the mouse.

## the mouse

- Drag a handle to move a window or a column. Click it to give it the most space.
- Two, three or more clicks select a word, a sentence, and larger parts ([Selecting and finding](04-selecting.md)).
- Option and a click run the word at the mouse, or the selection. After the bar of a tag, they execute the whole line, also in the tag of a shell or an agent, where Enter sends the line to the program. Option and Enter do the same. Cmd and a click, or Option, Shift and a click, follow it.
- While the button that selects is down, Option cuts and Cmd pastes ([Selecting and finding](04-selecting.md)).
- Point at a time such as `2026-12-27T21:42:53Z`, or click it, to see it in full. The page shows how long ago it was.

[All parts of the guide](~/home.md)
