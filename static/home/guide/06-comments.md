# 6. comments

A comment is what you say about some words in a text. You write comments for yourself or for an agent, while you read.

## try it

1. Open [practice/plan.md](~/practice/plan.md). If its tag has `View`, click it: in the source of a text, the words that you type replace the selection.
2. Click the word `snacks` twice to select it.
3. Type `which ones?`. Do not click first. The words go into the tag of the window, and `comment` appears at its right.
4. Press Enter. The word is marked, and the comment appears under its paragraph.
5. Click the field `Answer`, type an answer and press Enter. Both are one group.
6. Click `▾2` at the end of the paragraph. The group folds, and only that sign stays, with the number of the texts. Click it again to open the group. With Option, the click is for all comments on the text.
7. Click `Close` if nothing is left to say.

A closed comment is not on the text any more, but it is not deleted: the list below can show it and open it again.

This also works in the source of a text, where the group is under the line: select some words, press Cmd+Option+M, type your comment and press Enter. If nothing is selected, Cmd+Option+M goes to the comment at the cursor, or to the next one.

If you click in the tag and type there, the line runs, also while something is selected. On a phone, that line is a comment. Click in the text first to remove the selection. A line that begins with `|`, `<`, `>` or `Edit` runs on the selection.

A comment shows how long ago it was written. Point at that time, or click it, to see the time in full.

The app for the iPhone does not show the groups yet. It marks the words, and Cmd+Option+M waits for an answer in the tag.

A comment is on its words. If you change the text around them, it stays with them. If you change or delete the words themselves, the sign becomes pale, and it is back if the words are back. A comment belongs to the name of its text: `mv`, `cp` and `Put` under a new name leave it where it is.

## list them

Type `Comments` after the bar of any tag. The window `+Comments` lists the open comments on all your windows, the newest first, and follows them. If you change a text, the list shows the new lines after `Put`. Click an address to go to the place. `Answer` and `Close` are there too.

- `Comments practice/` lists those on all files of that folder, also the files that are not open.
- `Comments practice/plan.md` lists those on one text.

A script can use the same program. `Comments list practice/` prints the comments. `Comments add plan.md snacks "which ones?"` makes one, and `Comments answer plan.md#k3x9a7bq "apples"` and `Comments close plan.md#k3x9a7bq` answer it and close it.

Comments become useful when an agent works on them. This demo shows it with an agent that has fixed answers:

[Show me, step by step](<!Demo>) [Open its program](<!/use/apps/Demo/main.tl>)

The demo is one short program, and it does only what any program can do. Look at it, also if you do not know Teal yet. [Apps](10-apps.md) says how to change it.

## draw

You can also draw on a text or on a picture, as with a pen on paper.

1. Click in the window, then click `Draw` at the top. The tag of the window gets the words `Pen`, `Arrow`, `Box`, `Text`, `Erase` and `Done`.
2. Click `Box`, then drag around some words.
3. Click `Text`, click beside the words, type and press Enter.
4. Click `Done`, or press Escape.

To change a mark later, click `Draw` again and click the mark. Then drag it, or drag one of its corners or ends. Backspace or `Erase` removes it, and two clicks change a text. While you draw, `Undo` and `Redo` are about the marks.

A mark is on words. It moves with them if you change the text around them or the width of the window. If you change or delete the words, the mark becomes pale and stays there. It is back if the words are back.

All that you draw between `Draw` and `Done` is one mark. Comments and drawings are not in your text, and there is no file beside it. They are in the folder `/mnt/marks`, where agents and programs read them and add their own ([Marks as files](marks.md)). This puts a box and an arrow on the plan:

```sh
echo '{"path": "/home/practice/plan.md", "shapes": [{"kind": "box", "on": {"quote": "snacks"}},
  {"kind": "arrow", "on": {"quote": "snacks"}, "to": {"quote": "Friday"}}]}' > /mnt/marks/new
```

## talk

You can speak in place of typing. Click `Talk` at the top, or press Option+Space.

The words go to the place where typed words would go: the cursor, a comment on your selection, or the line after the bar. The window that listens has two buttons at the right of its tag:

- `■` ends the speech, so that you can correct the words. Escape does the same.
- `►` runs the words, `+` adds them as a comment, and `↑` sends them. Each of them also ends the speech.

Nothing runs before you press Enter or that button.

A computer needs a graphics chip for `Talk`, and downloads a model of about 300 MB once. The sound does not leave the computer. An iPhone uses its own speech recognition.

`Talk` knows the names of your files and windows: "plan dot md" becomes `plan.md`. To add other words, run `cp /original/words.tl ~` and change [your copy](<!~/words.tl>).

Next: [An agent](07-agents.md)
