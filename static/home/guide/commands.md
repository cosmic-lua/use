# all commands and keys

Click a command in a tag, or type it after the bar and press Enter.

## in the tag of a window

- `Edit`, `View`: show the source, or the rendered text.
- `Get`, `Put`: load the file, or save it.
- `Undo`, `Redo`: reverse the last change, or make it again.
- `Del`: close the window.
- `Stop`: end the program in the window.
- `Send`, `Now`: send the text to an agent. `Now` interrupts the agent. You can add these words to any tag.
- `New NAME`: open a file, or a new one. Without a name, open an empty window.
- `Move 3`: move the window to column 3.
- `Maximize`, `Share`, `Collapse`: give the window all the space, its share from before, or only its tag. A click on the handle does these in turn.
- `Window b`: go to the window with that letter in the column.
- `Look WORDS`: find the words.
- `Sort size`, `Sort changed`, `Sort name`: sort a list of files. If the list has that order already, it turns around.
- `|LINE`, `<LINE`, `>LINE`: use the text with a line of the shell ([Commands](05-commands.md)).
- `Edit COMMAND`: change the text, such as `Edit s/old/new/g` ([lib/edit.tl](~/lib/edit.tl)).

## in the tag of a column

- `New`: open an empty window in the same folder.
- `Sort`: sort the windows by name.
- `Delcol`: close the column. Its windows move to the column beside it.

## in the tag of the page

- `Back`: return to the place before a jump.
- `Newcol`: make a column.
- `Tidy`: close empty columns and the output of programs that ended.
- `List`: list all windows.
- `Map`: show all windows, small.
- `Talk`: write down what you say.
- `Draw`: draw on the active window. Its tag gets `Pen`, `Arrow`, `Box`, `Text`, `Erase` and `Done`.
- `Show 3 Columns`: show three columns. `Show 3 Windows`: show three windows in each column. `Column 3` goes to column 3, and `Left` and `Right` go to the next column.
- `Restart`: end all programs, and start the page again.
- `Lock`: lock your files with a passkey.

## in the tag of an agent

- `+Notes`: open the notes.
- `Read`, `Take`: give the notes to the agent. `Take` also empties them.
- `Model`, `Effort`, `Key`: change the model, its effort or the key.

## apps

- `Agent`, `Claude`, `Gemini`, `GPT`, `OpenRouter`: start an agent. If you open the page from a bridge, a small server on your own computer, `Claude` and `Antigravity` use the programs of these names there.
- `Docs WORDS`: search the documentation.
- `GitHub`, `Tailnet`: connect the page.
- `Measure`: show what is slow. `Measure SQL` runs a query on the records.
- `win run Clock`: show the time at the top.
- `Counter`, `Demo`: examples.

## keys

On a computer that is not a Mac, use Ctrl for Cmd and Alt for Option. [shortcuts.tl](~/shortcuts.tl) sets these keys:

- Tab, in a tag or in a `Shell`: complete the word at the cursor.
- Up and Down, in a tag: bring back the lines that ran there. Down after the last one returns to what you typed.
- Cmd+Enter: run the line at the cursor, send the text, or start and end a note.
- Cmd+Shift+Enter: send the text now.
- Option+Enter: run the selected text.
- Cmd+K: go to the line after the bar of the tag. Press it again, or press Escape, to return to the text.
- Cmd+N: open a new window, as `New` does. In a tab, browsers keep this key for themselves. It works in the page as an installed app of Chrome.
- Cmd+Z, Cmd+Shift+Z: undo and redo.
- Cmd+A: select the whole text. In a tag, select one side of the bar, then the whole tag.
- Option+Up, Option+Down: select a larger or a smaller part.
- Cmd+F, Cmd+G: find words, and go to the next match.
- Option+Space: start and stop `Talk`.
- Cmd+1 to Cmd+9: go to a column. Cmd+, and Cmd+. show the next column at the left or the right.

Two actions have no line there: Escape ends a search or the speech, and Cmd and a click follow the word at the mouse.

## the mouse

- Drag a handle to move a window or a column. Click it to give it the most space.
- Two, three or more clicks select a word, a sentence, and larger parts ([Selecting and finding](03-selecting.md)).
- Point at a time such as `2026-12-27T21:42:53Z` to see it in full. The page shows how long ago it was.

[All parts of the guide](~/home.md)
