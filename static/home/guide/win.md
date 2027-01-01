# windows as files

A program or an agent can do what you do with a click. The command `win` reads and changes the windows as if they were files. A Teal program uses [lib/link.tl](~/lib/link.tl), with the same paths.

Each window has an id, such as `k3f9a2xq`. You can use its name in place of the id. A name can change, and an id does not. The variable `WINDOWID` has the id of the program's own window, and `FROMID` has the id of the window where you ran the line. A program can also leave out this id: `win write body WORDS`.

The folder [/mnt/acme](acme.md) has the same windows as files for every command. It is a trial.

## read

- `win ls` lists the windows, each with its id, name and state.
- `win cat k3f9a2xq/body` prints the text, and `win cat k3f9a2xq/tag` prints the tag. `win cat k3f9a2xq/ran` prints the line that made the window.
- `win take +Plan/body` prints the text and empties the window.
- `win cat k3f9a2xq/to` prints the id of the window that gets the text of this one at `Send`, or nothing.
- `win cat k3f9a2xq/state` prints what its program reported, as JSON.
- `win cat k3f9a2xq/values` prints the values of its forms, as JSON.
- `win cat k3f9a2xq/sel` prints the text that you selected in the window, below its address. It prints nothing if you selected nothing. Words that a link or a search highlights do not count.
- `win cat k3f9a2xq/drawing` prints the marks and the comments on the window, as SVG. `win cat page/comments` prints the comments on all windows, as JSON.
- `win follow k3f9a2xq` prints each event of the window. `win follow page` prints the events of all windows, with each new comment.

## change

- `win write k3f9a2xq/body WORDS` replaces the text. Without words, it reads the standard input. A write to `k3f9a2xq/add` adds to the end.
- `win write k3f9a2xq/drawing '<svg><rect data-on="two cups"/></svg>'` replaces the marks, and not the comments. A `rect` is a box, a `line` an arrow, a `text` a text, and a `path` a line of the pen. `data-on` has the words that the mark is on, and `data-to` those at the end of an arrow. The page finds the place. `data-on-at="5:1"` gives the line and the letter, if the words are there more than once.
- `win write k3f9a2xq/tag "plan.md Del make |"` sets the tag. The words become commands.
- `win write k3f9a2xq/tag "guide/03-files.md Edit Get Del |"` and then `win write k3f9a2xq/ctl get` show another file in the same window. [Apps](10-apps.md) makes a command of it.
- `win write k3f9a2xq/status "14:46"` shows a short text at the right of the tag. It is Markdown, so it can contain a button: `[Stop](!Stop)`.
- `win plumb ~/practice/plan.md:5` shows line 5 of that file, as a click on the address does.
- `win type k3f9a2xq WORDS` shows words after the bar of the tag, as if you typed them. With `--slowly`, they appear letter by letter. They do not run.
- `win write k3f9a2xq/ctl COMMAND` runs one of these commands. `win write -i` also prints the id of the window that `open`, `new` or `run` opened, or of the column that `newcol` made:
  - `del`, `get`, `put`, `undo`, `redo`, `stop`, `view` and `edit` do what the words in a tag do.
  - `edit ,s/old/new/g` changes the text. It ignores what the person selected.
  - `open FILE`, `new FILE` and `move 3` do what the lines in a tag do. `move` also takes the id of a column.
  - `comment {"text": "snacks", "words": "which ones?"}` makes a comment on the first place with that text. `comment {"id": "k3x9a7bq", "words": "apples", "closed": true}` answers the comment `k3x9a7bq` and closes it. The program [Comments](06-comments.md) does this for files too.
  - `press WORD` does what a click on that word does. `run LINE` runs a line as if the person typed it.
  - `hide` takes the window of a running program off the page, and `show` returns it.
  - `input` lets the program receive each line that the person types after the bar, as an event `line`.
  - `folder PATH` names the folder of the window, if its name cannot show it, because the folder has a space or a `|`.
  - `console` lets the program receive the lines that the person types in the text of the window, as [Shell](~/apps/Shell/main.tl) does. Output goes in before the text that is typed.
  - `compose` leaves the text of the window to the person, who writes there and sends it, as in [Say](~/apps/Say/main.tl).
  - `fixed 3` keeps the window three lines high, and the text scrolls.
  - `talk` starts to listen, and `hush` stops.
  - `draw` starts to draw. `draw pen`, `draw arrow`, `draw box` and `draw text` choose the tool, and `draw done` ends it. `erase k3x9a7bq` removes the mark `k3x9a7bq`.
  - `level 0.2 0.7` moves the sound wave in the tag. A level is between 0 and 1, and four levels make a dot.

## run programs and talk to them

- `win run LINE` runs a line in its own window and does not wait. `win run -i LINE` also prints the id of the window. `win run --column 3 LINE` opens the window in column 3. The id of a column works too.
- The window of a program stays hidden until the program prints something, or until someone writes to the window. Its id works before that, so a script does not have to wait for the window.
- `win say +Claude WORDS` sends words to the program of a window, such as an agent.
- `win ask +Claude WORDS` also waits for the answer and prints it.
- `win wait +Claude` waits until the program does not work any more, and prints its state.

In the window of an agent, `ctl run` sends the line to the model. To start a program, use `win run`. A program that you start with `&` ends when its line ends.

## link a window to another one

A window for a text that goes to another window names that window after the bar of its tag: `+Say Del Send Now Comments | +Claude`. This is so for each window with `Send` in its tag, and a program needs no code for it:

- The name can also be an id. Tab completes both in a window with `compose`.
- `Send` and `Now` send the text there. The right side of the tag shows the receiver, or that the name takes no text.
- Enter behind the name goes back to the text.

A program gets such a window when it writes `compose` to its `ctl`. It writes the first name with `line +Claude`. Then it only handles the other words of its tag, such as `Comments`, which come as events `press`. [Say](~/apps/Say/main.tl) is an example.

## report a state

A program can report `working`, `blocked`, `done`, `error` or `idle`. The box at the left of the tag shows the state, the tag shows your words and how long the program works, and other programs can wait for the state.

```sh
win state working 40% Pushing image
win state done Image pushed
```

To show steps in the window of a script, run `win todo '[x] Build' '[~] Push' '[ ] Test'`. The next `win todo` replaces the list.

In Teal, call `State.working("Pushing image", 40)`, `State.blocked`, `State.done`, `State.failed` or `State.idle` of [lib/state.tl](~/lib/state.tl). They follow the [Program Status Protocol](https://www.superlogical.com/rex/docs/build/program-status), so other programs that follow it work here too.

## the page

- `page/tag` is the tag at the top, and `page/status` is the text at its right.
- `page/layout` lists the columns and their windows, as JSON. `seen` marks the columns and windows that are in view, and `size` is the share of the width of a column, or of the height of a window. A write restores a layout:

  ```sh
  before=$(win cat page/layout)
  win write page/layout "$before"
  ```

  Windows that opened since then stay on the page.
- `win write page/ctl newcol` makes a column. `win write ID/ctl show` brings it into view. `column 3`, `left` and `right` bring columns into view, and `win write ID/ctl focus` goes to a window. `tidy`, `map`, `lock` and `restart` do what the words in the tag do.

The start of [apps/windows/main.tl](~/apps/windows/main.tl) lists all paths.

[All parts of the guide](~/home.md)
