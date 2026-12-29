# 6. notes

A note is a comment about a place in a text. You write notes for yourself or for an agent, while you read.

## try it

1. Open [practice/plan.md](~/practice/plan.md). If its tag has `View`, click it: in the source of a text, the words that you type replace the selection.
2. Click the word `snacks` twice to select it.
3. Type `which ones?`. Do not click first. The words go into the tag of the window, and `note` appears at its right.
4. Press Enter. The window `practice/+Notes` has your note.

The note has an address, the selected words and your words. Click the address to go back to the place. The page finds the place even if the lines move.

If you click in the tag and type there, the line runs, also while something is selected. On a phone, that line is a note. Click in the text first to remove the selection. A line that begins with `|`, `<`, `>` or `Edit` runs on the selection.

## longer notes

This works in the rendered text and in its source.

1. Select some words and press Cmd+Option+M. You go to `+Notes`, with the cursor below the selected words.
2. Type your note.
3. Press Cmd+Option+M again. You return to the place where you were. Cmd+Shift+Enter also sends all notes to an agent, which [the next part](07-agents.md) explains.

Each folder has its own `+Notes`. It is a text like any other: click `Edit` in its tag to change your notes or delete some.

Notes become useful when an agent reads them. This demo shows it with an agent that has fixed answers:

[Show me, step by step](<!Demo>) [Open its program](<!~/apps/Demo/main.tl>)

The demo is one short program, and it does only what any program can do. Look at it, also if you do not know Teal yet. Change a sentence, click `Put`, and run `Demo` again.

## draw

You can also draw on a text or on a picture, as with a pen on paper.

1. Click in the window, then click `Draw` at the top. The tag of the window gets the words `Pen`, `Arrow`, `Box`, `Text`, `Erase` and `Done`.
2. Click `Box`, then drag around some words.
3. Click `Text`, click beside the words, type and press Enter.
4. Click `Done`, or press Escape.

To change a mark later, click `Draw` again and click the mark. Then drag it, or drag one of its corners or ends. Backspace or `Erase` removes it, and two clicks change a text. While you draw, `Undo` and `Redo` are about the marks.

A mark is on words. It moves with them if you change the text or the width of the window, and a box grows with its words. If you delete the words, the mark becomes pale and stays there. It is back if the words are back.

The marks on `plan.md` are the file `plan.md.marks.svg`. Agents and programs can read it, and they can draw in it too. The next lines put a box and an arrow on the plan:

```
<svg>
<rect data-on="snacks"/>
<line data-on="snacks" data-to="Friday"/>
</svg>
```

## talk

You can speak in place of typing. Click `Talk` at the top, or press Option+Space.

The words go to the place where typed words would go: the cursor, a note about your selection, or the line after the bar. The window that listens has two buttons at the right of its tag:

- `■` ends the speech, so that you can correct the words. Escape does the same.
- `►` runs the words, `+` adds them as a note, and `↑` sends them. Each of them also ends the speech.

Nothing runs before you press Enter or that button.

A computer needs a graphics chip for `Talk`, and downloads a model of about 300 MB once. The sound does not leave the computer. An iPhone uses its own speech recognition.

`Talk` knows the names of your files and windows: "plan dot md" becomes `plan.md`. Add other words in [words.tl](~/words.tl).

Next: [An agent](07-agents.md)
