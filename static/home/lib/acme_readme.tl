--- The file `README` of /mnt/acme (lib/acme.tl), which lists the files there.

local Acts = require("lib.acts")

local record AcmeReadme
  TEXT: string
end

AcmeReadme.TEXT = [[
The windows of the page as files, so that a program or an agent can do what you do with a click.

Every command of the shell can use these files: `cat`, `echo`, `sed`, or a program of your own. The names and their meaning are those of the editor Acme in Plan 9, in its page acme(4). Some files are ours. A program in Teal can use [lib/win.tl](/use/lib/win.tl), which reads and writes these files.

A window has an id, such as `k3f9a2xq`, and a folder of that name. A name can change, and an id does not. The variable `winid` has the id of the program's own window, and `FROMID` has the id of the window where you ran the line.

```sh
cd /mnt/acme
cat index                          # a line for each window
echo hello > new/body              # makes a window with this text
cat k3f9a2xq/body
echo more >> k3f9a2xq/body         # adds a line, and `>` replaces the text
echo ls >> t7m2wq5d/body           # types a line for the shell in this window
echo ',s/helo/hello/g' > k3f9a2xq/edit
echo 'move 3' > k3f9a2xq/ctl
rm -r k3f9a2xq                     # closes the window, as `del` in its ctl does
```

## all windows

- `index` has a line of JSON for each window: `id`, `name`, `place` such as `3b`, `characters` (the length of its text), `changed` if it has changes that are not saved, `state` and `says` of its program, `ran` (the line that made it) and `tag`. A field with nothing to say is not there. The id comes first, so `grep '"name":"plan.md"' index | cut -d '"' -f 4` prints the id of `plan.md`.
- `new/` makes a window at your first write to a file there. To list, open or read a file makes nothing. This opens a file: `printf 'name /machine/plan.md\nget\n' > new/ctl`. If you keep the file open, a read then gives the id: `exec 3<> new/body; echo hello >&3; read id <&3`.
- `new/ctl` can also run a line in a window of its own, and does not wait: `echo 'run make' > new/ctl`. The lines `from ID` (the window whose folder and column it uses), `column work`, and `binds bind /n/other /mnt/agent && mount ADDRESS PATH` (what the line finds at these places, as in the shell, in place of what the window `ID` has bound) can come before `run`. The window stays hidden until the program prints something. A program that you start with `&` ends when its line ends, but this one goes on.
- `event` prints a line of JSON when a window opens (`new`), closes (`del`), is saved (`put`) or becomes the active one (`focus`), such as `{"id":"k3f9a2xq","op":"put","name":"plan.md"}`. A read waits for the next line, so read it with a command: a window cannot show `event` or `cons`.

## one window

- `body` is the text, with the changes that are not saved. `>` replaces it, and `>>` adds to it. If a program reads the window, such as a shell or an agent, what you write to `body` is a line or a message for that program.
- `edit` changes a part of the text in one step. Write a command such as `,s/old/new/g` (all), `5d` or `/word/c/other/`. Or write an address, a line break, and the new text: `printf '5\nnew line\n' > k3f9a2xq/edit`. A command without an address works on the whole text, but `a` and `i` then add at its start: write `$a/words/` for the end. An address is `5` or `5,7` for lines, `/words/`, `#120` for the place after 120 characters, `$` for the end, or `,` for the whole text. The address of a line includes its line break, so end the new text with one too.
- `addr` holds an address between two writes. `xdata` then reads the text there, and a write to `data` replaces it. A read of `data` goes on to the end of the text. All programs share this address, so `edit`, which does not use it, is safer.
- `rdsel` has the text that the person selected in the window, as it is in `body`, with the signs of Markdown. It is empty if they selected nothing, and for a place that the page shows, such as a match of a search. A read does not use or change `addr`.
- `tag` is the line at the top. What you write is added at its end. In a window without a name it is the name.
- `ctl` takes commands such as `name plan.md`, `get`, `put`, `del` and `move 3`, and the others [below](#commands-for-ctl). `addr=dot` takes the place that the person selected into `addr`, and `dot=addr` selects `addr` and goes there. A read gives the line of `index`.
- `event` gives a program what the person does, as a line of JSON. The program gets a click on a word first. It writes the line back if the click must do what it usually does.
- `errors` adds a text to the window `+Errors` of the same folder.
- `status` shows a short text at the right of the tag. It is Markdown, so it can contain a button: `[Stop](!Stop)`. `waits`, `works`, `done`, `failed` or `idle` as the first word is the [state of the program](#report-a-state).
- `values` has the values of its forms, as JSON.
- `window` is a [picture of the window](#pictures), as PNG.
- `marks` marks the texts that you write to it, with an empty line between them. Comments and drawings are in [/mnt/marks](/mnt/marks/README).

## a program that reads what you type

The window keeps an output point: the place between what the program has written and what you have typed for it.

- `cons` is for the program of the window itself: a write is its output, and a read waits for the next line that you type. To send the program something, add it to `body`.
- `consctl`: after `holdon`, Enter only breaks the line, and `Send` sends the whole text. A read then gets that text and an end, so `text=$(cat cons)` reads one message. `holdoff` ends this. After `fieldon`, the window has a field for messages of several lines, as an agent has. A read gives each message that a person or another program sends, and the window does not add it to `body`: the program shows it itself. Such a program writes its own text to `cons`, and replaces a part of the text by `edit`: what it adds to `body`, also before `fieldon`, comes back to it as a message. `fieldoff` ends this.
- `outpoint` is the place itself, as an address.

While a program reads `cons`, a text that another program adds to `body` is a message to it. It goes in before what you are typing. All that one `>>` writes is one message. Two agents write to each other in this way. The first line says who writes:

```sh
printf 'From +Claude (window k3f9a2xq):\nWhich tests fail?\n' >> /mnt/acme/t7m2wq5d/body
```

The window stays one for a program until its own program ends, or until it closes if it came from `new/`. A window that shows a file is that again when nobody reads `cons` and after `holdoff`.

A program can say how it goes on: it writes that to `/prog/self/resume`, as [/prog/README](/prog/README) describes. If it reads what you type and ends with a failure or by `Stop`, its window stays one for it, and your next line starts it again in this way. The page does the same when it loads, for each program that ran before. `argv` is a line for the shell, so its first word can be an app. A program in Teal uses `Win.resumes` of [lib/win.tl](/use/lib/win.tl).

`win` in a tag runs a shell on these files ([lib/shell.tl](/use/lib/shell.tl)). `win LINE` runs one line of it, such as `win cosmic ask.tl`: the program reads what you type from its standard input.

## report a state

The box at the left of the tag shows the state of a program, the tag shows its words and how long it works, and other programs find the state in `index`:

```sh
echo works 40% Pushing image > /mnt/acme/$winid/status
echo done Image pushed > /mnt/acme/$winid/status
```

`waits` means that the program needs you. To show steps in the window of a script, run `todo '[x] Build' '[~] Push' '[ ] Test'`. The next `todo` replaces the list.

In Teal, call `State.works("Pushing image", 40)`, `State.waits`, `State.done`, `State.failed` or `State.idle` of [lib/state.tl](/use/lib/state.tl). They write to `status`.

## pictures

To see what a person sees, such as colors and sizes, read a picture. Each read makes a new one, as PNG with one pixel for each point of the page. The names are those of Plan 9:

```sh
cp /dev/screen page.png            # the whole page
cp /dev/window mine.png            # the window of this program
cp /mnt/acme/k3f9a2xq/window it.png
```

A window that is not in view gets the height of its column. The cursor, the mouse and the scrollbars are not in a picture.

## send a text to another window

A text without a file, such as `+Plan`, can go to an agent or another program. Its tag has `Send`. Write the name or the id of the other window after the bar: `+Plan Del Send | +Claude`. `Send` sends the text there, and `Undo` brings it back. The right side of the tag shows the receiver. Look there before you send: if no window has the name after the bar, it is the last one that takes texts.

## columns and what you see

- `mkdir columns/work` makes a column with the name `work`, at the end. `mv columns/work columns/play` gives it another name, and `rmdir columns/play` removes it, as `Delcol` does. A column that you made with `Newcol` has an id in place of a name. The number of a column, such as `columns/3`, works too.
- `columns/index` has a line of JSON for each column, in their order: `name`, `state` (the most urgent one of its programs) and `windows` (their ids).
- `echo hello > columns/work/new/body` makes a window in that column. `mv columns/3/k3f9a2xq columns/work/` moves one there, below the others. `echo 'move work 1' > columns/ctl` moves the column to the first place.
- `screens/main/view` says what you see, as JSON: `show` (how many columns and windows you want to see; a column can have its own number of windows), `first` (the first column in view), `top` (the first window in view of each such column) and `active` (the window where you are).
- `screens/main/ctl` takes the [commands for the page](#commands-for-ctl), and moves the view: `column NAME`, `window ID`, `columns 2` or `windows 3`. The cursor stays where it is. No other `ctl` takes these commands, so a program can fill a column that nobody looks at.
- `screens/main/status` shows a short text at the top right of the page, and `screens/main/tag` is the tag at the top.
- `do ID LINE` in `screens/main/ctl` does what you would do: LINE is one of the commands below or a word of the tags, and `page` in place of the id is for the whole page. It can move the view: `echo 'do page newcol' > screens/main/ctl`.
- `columns/layout` has all columns and windows with their sizes, as JSON. A write restores a layout. Windows that opened since then stay on the page:

  ```sh
  cat /mnt/acme/columns/layout > before
  cat before > /mnt/acme/columns/layout
  ```

## commands for ctl

Each line is one command. A word of the tags works too, as in `do Del` or `do Move 2`.

]] .. Acts.readme()

return AcmeReadme
