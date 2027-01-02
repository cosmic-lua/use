# 6. comments

A comment is what you say about some words in a text. You write comments for yourself or for an agent, while you read.

## try it

1. Open [practice/plan.md](~/practice/plan.md).
2. Click the word `snacks` twice to select it.
3. Press Cmd+Option+M, or run `Comment` in the tag of the window. A window `practice/plan.md:9+Comment` opens below the text. It has the word that you selected, and a field.
4. Type `which ones?` and press Enter. The word is marked in the text, and one gray line after it has your comment: `◂ you: which ones?`.
5. Type an answer in the same field and press Enter. The gray line shows the last text, and how many there are.
6. Run `Del` in the tag of the comment. Only the window goes away. Cmd+click the marked word, or click the gray line, to open it again.
7. Run `Close` in its tag if nothing is left to say. What you have typed and not sent goes to the comment first.

A closed comment is not on the text any more, but it is not deleted: the list below can show it and open it again.

This works in the source of a text too. If nothing is selected, Cmd+Option+M opens the comment at the cursor, or the next one. The address in the tag of a comment goes back to its words: Cmd+click it.

To ask an agent, name it in the window of the comment: `+Claude is this still true?` sends the comment to the agent in the window `+Claude`, and its answer comes to the window of the comment. Without such a name, a comment is only a note.

A comment can suggest an edit, for example one from an agent. Its window shows the words that should stand there instead. `Apply` in its tag changes the text and closes the comment, and `Undo` in the window of the text takes the change back. If you have changed the words, or the text on both sides of them, since, `Apply` does nothing and says so.

A comment shows how long ago its last text was written. Point at that time, or click it, to see the time in full.

The apps for the Mac, the iPhone and the iPad show a comment and its answers as a group under the line, with a field for an answer. `▾2` at the end of the line folds the group. In the app for the iPhone and the iPad, hold a word to select it, and tap `Comment` in the menu that appears.

A comment is on its words. If you change the text around them, it stays with them. If you change or delete the words themselves, its line becomes pale, until the words are back. Its window then has the link `old text`, which opens the saved text as it was when you made the comment ([Files](03-files.md)). A comment belongs to the name of its text: `mv`, `cp` and `Put` under a new name leave it where it is.

## list them

Type `Comments` after the bar of any tag. The window `+Comments` lists the open comments on all your windows, the newest first, and follows them. If you change a text, the list shows the new lines after `Put`. It has one line for each comment, such as `practice/plan.md:9: which ones?`. Click the address to open the comment. If some are closed, `1 closed` at the top shows them too.

- `Comments practice/` lists those on all files of that folder, also the files that are not open.
- `Comments practice/plan.md` lists those on one text.

A script can use the same program. `Comments list practice/` prints the comments. `Comments add plan.md snacks "which ones?"` makes one, `Comments suggest plan.md snacks "apples and nuts"` suggests other words, and `Comments answer plan.md#k3x9a7bq "apples"` and `Comments close plan.md#k3x9a7bq` answer it and close it.

Comments become useful when an agent works on them. This demo shows it with an agent that has fixed answers:

[Show me, step by step](<!Demo>) [Open its program](<!/use/apps/Demo/main.tl>)

The demo is one short program, and it does only what any program can do. Look at it, also if you do not know Teal yet. [Apps](10-apps.md) says how to change it.

## draw

You can also draw on a text or on a picture, as with a pen on paper.

1. Click in the window, then click `Draw` at the top. The tag of the window gets the words `Pen`, `Arrow`, `Box`, `Text`, `Erase` and `Done`.
2. Click `Box`, then drag around some words.
3. Click `Text`, click beside the words, type and press Enter.
4. Click `Done`, or press Escape.

To change a mark later, click `Draw` again and click the mark. Then drag it, or drag one of its corners or ends. Backspace or `Erase` removes it, and two clicks change a text. `Erase` is a tool if no mark is selected: drag over the marks that you want to remove. While you draw, `Undo` and `Redo` are about the marks. In the app for the iPhone and the iPad, one finger draws and two fingers scroll.

A mark is on words. It moves with them if you change the text around them or the width of the window. If you change or delete the words, the mark becomes pale and stays there. It is back if the words are back.

All that you draw between `Draw` and `Done` is one mark. Comments and drawings are not in your text, and there is no file beside it. They are in the folder `/mnt/marks`, where agents and programs read them and add their own ([Marks as files](/mnt/marks/README)). This puts a box and an arrow on the plan:

```sh
echo '{"path": "/machine/practice/plan.md", "shapes": [{"kind": "box", "on": {"quote": "snacks"}},
  {"kind": "arrow", "on": {"quote": "snacks"}, "to": {"quote": "Friday"}}]}' > /mnt/marks/new
```

Next: [An agent](07-agents.md)
