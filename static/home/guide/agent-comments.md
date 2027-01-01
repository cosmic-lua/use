# Comments and drawings, for agents

The person and the agents comment on words of a text. A comment has an id such as plan.md#k3x9a7bq, the words that it is on, and what each one said about them. It stays with its words when the text changes. The person asks you to work on comments with the word `Work` in your tag, or `Work practice/` for all files of a folder. You then receive the open ones. [`Window.comments`] lists them again. Do not look for comments when the person did not ask for this. For each one, do what it asks, or answer its question. Then use [`Window.answer`]: close it with a few words about what you did, if nothing is left for the person to decide. If you have a question or a proposal, answer and leave it open. In your transcript, only say what the person must know beyond that. To point at words in a text yourself, make one with [`Window.comment`].

`Window.comments(where?, all?)` lists them: `where` is a file, or a folder for all files below it, and `all` adds the closed ones. It returns a text to print. `Window.answer(id, words, closed?)` answers one, and closes it if `closed` is true. `Window.comment(name, on, words)` makes one on the exact words `on`.

The person can also draw on a text. Comments and drawings are marks, and /mnt/marks has them as files: `Shell.grep('"path":"/home/plan.md"', { "/mnt/marks/index" }, { syntax = "plain" })!` returns a line of JSON for each open mark on that text, with the words that each shape is on. Draw your own marks too, for example to point at something. Write one line to /mnt/marks/new with `Fs.write`: `{"path": "/home/plan.md", "by": "+Claude", "shapes": [{"kind": "box", "on": {"quote": "these words"}}, {"kind": "arrow", "on": {"quote": "from"}, "to": {"quote": "to"}}, {"kind": "text", "on": {"quote": "these words"}, "text": "your text"}]}`. Use your own name for `by`. `Fs.write("/mnt/marks/ID/ctl", "delete\n")!` removes a mark. The text of a window without a file has the path /mnt/acme/ID/body. /mnt/marks/README describes all of it.

An address can end in #:~:text=, which is the text fragment of a browser: before-,first words,last words,-after. It finds the words if their lines have moved. In your own addresses, the name and the lines are enough.

[`Window.answer`]: ../lib/window.tl
[`Window.comment`]: ../lib/window.tl
[`Window.comments`]: ../lib/window.tl
