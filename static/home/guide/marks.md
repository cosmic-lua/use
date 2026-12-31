# marks as files

A comment, or a box that you draw around some words, is a mark. The folder /mnt/marks has all marks as files, so an agent or a script needs no special command to read them and to answer. A service keeps them in one database, and nothing is written beside your texts.

A mark is a pointer to a text at a time: the path, the place, and the words there. Nothing updates it later. `mv` and `cp` do nothing for marks. If you change the text, a reader looks for the same words and for those around them. If they are gone, the mark is stale: it stays in the list with its words and its answers, and it is on the text again if the words come back.

```sh
cd /mnt/marks
cat index                                    # a line for each open mark
echo '{"path": "/home/plan.md", "on": {"quote": "two cups"}, "text": "which ones?"}' > new
echo 'the blue ones' >> k3x9a7bq/said        # answers as the person
echo 'the blue ones' >> k3x9a7bq/as/+Claude  # answers as +Claude
echo state closed > k3x9a7bq/ctl
```

## all marks

- `index` has a line of JSON for each open mark, the oldest first. So `grep '"path":"/home/plan.md"' index` prints those on one text.
- `new` takes one mark as JSON. If you keep the file open, a read then gives its id: `exec 3<> new; echo '{...}' >&3; read id <&3`.
- `event` prints a line of JSON for each change, such as `{"id":"k3x9a7bq","op":"said","path":"/home/plan.md","by":"+Claude","text":"the blue ones"}`. `op` is `new`, `said`, `closed`, `open`, `mark` (drawn again) or `del`. A read waits for the next change. To miss nothing, open `event` before you read `index`.
- `files/` follows the paths of the texts: `files/home/plan.md` has a line for each mark on that text, also for the closed ones. It is there only if the text has marks. The marks on a folder are not here if texts in it have marks too, but `index` and `ID/` have them.
- `drawings/` has the same paths. `drawings/home/plan.md` is one SVG with all marks and comments on the text, for example to send it with the text.

## one mark

A mark has an id, such as `k3x9a7bq`, and a folder of that name. A listing shows the open ones. The folder of a closed one still works.

- `mark` is the mark as a line of JSON. A write draws it again at another place, with the same fields as in `new`. The kind and the path stay.
- `said` has the texts of a comment, a line of JSON for each. What you write is one more answer, and an answer opens a closed comment again.
- `as/NAME` is `said` for the one called NAME. The name is a label, and nothing checks it.
- `ctl` takes `state closed`, `state open` and `delete`. A deleted mark is gone with its answers.

## the fields

- `path` is the whole path of the text. The text of an agent window is `/mnt/acme/ID/body`.
- `kind` is `comment` (if you leave it out), `box`, `arrow`, `text` or `pen`.
- `on` is the point: `offset` (the number of bytes before it), `line`, `quote` (the words there), and `before` and `after` (a few words around the quote). Write only what you know, such as `{"quote": "two cups"}`, `{"line": 12}` or both, and the service finds the rest in the text on the disk. With `offset`, `quote`, `before` and `after`, it does not read the text, so a mark can be on text that is not saved.
- `to` is the point at the end of an arrow.
- `text` is what a new comment says, or the words that a `text` draws.
- `by` is the name of the agent that made the mark. The person has none.
- `at` is when it was made or drawn again, and `state` is `open` or `closed`.
- `points`, `pen` and the `box` of a point are the numbers of a drawing on the screen. Without them, a box or an arrow goes to its words.

A point always has a quote. If you give only a line, it is that line. If you give only an offset, it is the word there, or the nearest one in the line. For an empty line it is the nearest line with text.

[All parts of the guide](~/home.md)
