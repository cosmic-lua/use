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

1. Select some words and press Cmd+Enter. You go to `+Notes`, with the cursor below the selected words.
2. Type your note.
3. Press Cmd+Enter again. You return to the place where you were. Cmd+Shift+Enter also sends all notes to an agent, which [the next part](07-agents.md) explains.

Each folder has its own `+Notes`. It is a text like any other: click `Edit` in its tag to change your notes or delete some.

Notes become useful when an agent reads them. This demo shows it with an agent that has fixed answers:

[Show me, step by step](<!Demo>) [Open its program](<!~/apps/Demo/main.tl>)

The demo is one short program, and it does only what any program can do. Look at it, also if you do not know Teal yet. Change a sentence, click `Put`, and run `Demo` again.

## talk

You can speak in place of typing. Click `Talk` at the top, or press Option+Space.

The words go to the place where typed words would go: the cursor, a note about your selection, or the line after the bar. The window that listens has two buttons at the right of its tag:

- `Stop` ends the speech, so that you can correct the words. Escape does the same.
- `Run`, `Note` or `Send` ends the speech and uses the words at once.

Nothing runs before you press Enter or that button.

A computer needs a graphics chip for `Talk`, and downloads a model of about 300 MB once. The sound does not leave the computer. An iPhone uses its own speech recognition.

`Talk` knows the names of your files and windows: "plan dot md" becomes `plan.md`. Add other words in [words.tl](~/words.tl).

Next: [An agent](07-agents.md)
