# marks as files

A mark is a point in a text with a drawing, a conversation, or both. The folder /mnt/marks has all marks as files, so an agent or a script needs no special command to read them and to answer. A service keeps them in one database, and nothing is written beside your texts.

A mark is a pointer to a text at a time: the path, the place, and the words there. Nothing updates it later. `mv` and `cp` do nothing for marks. If you change the text, a reader looks for the same words and for those around them. If they are gone, the mark is stale: it stays in the list with its words and its answers, and it is on the text again if the words come back.

```sh
cd /mnt/marks
cat index                                    # a line for each open mark
echo '{"path": "/home/plan.md", "on": {"quote": "two cups"}, "text": "which ones?"}' > new
echo 'the blue ones' >> k3x9a7bq/said        # answers as the person
echo 'the blue ones' >> k3x9a7bq/as/+Claude  # answers as +Claude
echo state closed > k3x9a7bq/ctl             # it goes to archive/
cat archive/index                            # a line for each closed mark
```

The windows show these marks. What you draw there between `Draw` and `Done` is one mark, and so is each comment with its answers ([Comments](06-comments.md)). A mark that you make before the text of a window has a file belongs to the window. It is closed when the window closes.

## all marks

- `index` has a line of JSON for each open mark, the oldest first. So `grep '"path":"/home/plan.md"' index` prints those on one text.
- `archive/` has the closed marks: a folder for each, and `archive/index` with their lines. If you open a mark again or answer it, it goes back to the others.
- `new` takes one mark as JSON. If you keep the file open, a read then gives its id: `exec 3<> new; echo '{...}' >&3; read id <&3`.
- `event` prints a line of JSON for each change, such as `{"id":"k3x9a7bq","op":"said","path":"/home/plan.md","by":"+Claude","text":"the blue ones"}`. `op` is `new`, `said`, `closed`, `open`, `mark` (drawn again) or `del`. A read waits for the next change. To miss nothing, open `event` before you read `index`.

## one mark

A mark has an id, such as `k3x9a7bq`, and a folder of that name. The folder `ID/` keeps working after you close the mark, but the listing leaves it out.

- `mark` is the mark as a line of JSON. A write gives it another point and another drawing, with the same fields as in `new`. The path, `by` and the conversation stay.
- `said` has the conversation, a line of JSON for each text. What you write is one more text, and it opens a closed mark again.
- `as/NAME` is `said` for the one called NAME. The name is a label, and nothing checks it.
- `svg` is the drawing as a picture, for example to copy it. It has only the shapes that have numbers, and a mark without such shapes does not have this file.
- `ctl` takes `state closed`, `state open` and `delete`. A deleted mark is gone with its conversation.

## the fields

- `path` is the whole path of the text. The text of an agent window is `/mnt/acme/ID/body`.
- `on` is the point: `offset` (the number of bytes before it), `line`, `quote` (the words there), and `before` and `after` (a few words around the quote). Write only what you know, such as `{"quote": "two cups"}`, `{"line": 12}` or both, and the service finds the rest in the text on the disk. With `offset`, `quote`, `before` and `after`, it does not read the text, so a mark can be on text that is not saved.
- `text` is the first text of the conversation, only in what you write to `new`.
- `shapes` is the drawing, a list of shapes. A circle and an arrow that belong together are one mark.
- `by` is the name of the agent that made the mark. The person has none.
- `at` is when it was made or drawn again, and `state` is `open` or `closed`.

A shape has these fields:

- `kind` is `box`, `arrow`, `text` or `pen`.
- `on` is a point of its own, so each shape stays with its words. Without it, the shape is at the point of the mark. If the mark has no `on`, it is at the point of its first shape.
- `to` is the point at the end of an arrow.
- `text` has the words that a `text` draws.
- `points` has the two corners of a box, the two ends of an arrow, or the place of a text.
- `pen` has the lines of a pen, such as `M10 200L14 204`.
- `points`, `pen` and the `box` of a point are the numbers of a drawing on the screen. Without them, a box or an arrow goes to its words.

```sh
echo '{"path": "/home/plan.md", "shapes": [{"kind": "box", "on": {"quote": "two cups"}},
  {"kind": "arrow", "on": {"quote": "beans"}, "to": {"quote": "two cups"}}], "text": "buy these first"}' > new
```

A point always has a quote. If you give only a line, it is that line. If you give only an offset, it is the word there, or the nearest one in the line. For an empty line it is the nearest line with text.

[All parts of the guide](~/home.md)
