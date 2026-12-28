# use

This page shows text windows, side by side in columns. Each window has a tag, the line at its top, and a body below it. The body of this window is the file `home.md`, rendered.

A program holds the windows. Any program or agent can do what you do with a click.

## tags

A tag is text. Click in it and type. Its first word is the name of the file.

Each word between the name and the bar (`|`) is a command. Click the word to run it, or put the cursor in it and press Enter.

These commands are for a window:

- `Edit` shows the body as text that you can change. `View` shows it rendered.
- `Get` loads the file. `Put` saves the body to the file. `Put` appears when you change something.
- `Undo` reverses the last change to the text, including a change by a program. `Redo` makes that change again. You can also press Cmd+Z and Cmd+Shift+Z.
- `Del` closes the window. `Stop` ends the program that runs in it.
- `Move 3` moves the window to column 3. A number after the last column makes a new column.

These commands are in the tag of a column, the line above its windows:

- `New` opens a window without a name. Write a name at the start of its tag.
- `Sort` sorts the windows by name.
- `Delcol` closes the column and moves its windows to the column beside it.

These commands are for the page. They are in the tag at the top:

- `Back` returns to the place where you were before a jump.
- `Newcol` makes a column.
- `Tidy` closes each empty column and each window whose program has ended. It keeps your texts, your notes and the agents.
- `Restart` ends all programs, loads the page again and runs `start.sh`. If you only reload the page, your programs continue. `Restart` is not in the tag at first: write it there.
- `List` lists the windows of each column. Press a name to go to the window.
- `Map` shows all windows at once, small.
- `Talk` writes down what you say.

To start a new file, write `New notes.md` after the bar of a tag and press Enter. An empty window opens. `Put` makes the file, and its folder if the folder does not exist. If the file already exists, `New` opens it.

You can add words of your own to a tag. Each word becomes a command:

- The name of a file opens the file. `home.md:5` opens it at line 5.
- Any other word is a line for the shell. `make` runs `make` in the folder of the window. `Agent` starts an agent.

To delete a word, click beside it and use the keys. A program or an agent can write a tag too.

## programs

The text after the bar of a tag is a line for the shell. Press Enter there to run the whole line, such as `cp /use/home.md home.md`. A new window shows the output. The next line that starts with the same word uses that window again. If a program prints nothing, its window stays hidden.

In a body that you edit, Cmd+Enter runs the line at the cursor. Alt+Enter runs the selected text.

Press these buttons to try it:

[List the windows](<!win ls>) [Count slowly](<!for i in 1 2 3 4 5; do echo $i; sleep 1; done>) [Open a window with buttons](<!Counter>)

The last button runs the app [Counter](apps/Counter/main.tl). It draws its window in Markdown, and it receives each press on its buttons.

A program can follow its own window. It then receives each press on a word that is not a command of the window. It can also receive the lines that you type there. In all other windows, the shell receives both.

## a shell

Run [Shell](<!Shell>) in any tag to open a shell in the folder of that window. Type a line after the `$` and press Enter. The output appears below it. Folders and variables last, because one shell runs all lines.

- To run a line again, click in it, change it if you want, and press Enter. It runs at the end.
- `Stop` ends the command that runs, and not the shell. Lines that you typed or pasted after it still run. `exit` closes the window.
- The name of the window follows the folder: after `cd proj`, it is `proj/+Shell`.
- A command that asks for text, such as `read`, receives the lines that you type while it runs.
- An app whose name begins with a capital letter, such as `Counter`, opens its own window.
- A new app is a command in each `Shell` that you open after you make it.

Programs that fill a whole terminal, such as `vim`, do not work there. To change a file, open it in a window.

## changing text with commands

A line that starts with `|`, `<` or `>` works on the text of the window. If you select words, it works on the words only:

- `|sort` replaces the text with the output of `sort`, which reads the text.
- `<date` puts the output of `date` at the cursor, or in place of the selected words.
- `>wc` gives the text to `wc` and shows the output in a new window.

`Edit` changes the text without the shell:

- `Edit s/old/new/g` replaces each `old` with `new`. Without `g`, it replaces only the first one.
- `Edit 5,8d` deletes the lines 5 to 8. `Edit ,s/old/new/g` uses the whole text, even if words are selected.
- `Edit x/^- .*/ s/$/;/` runs the second command on each match of the first pattern.

The file `lib/edit.tl` lists all commands of `Edit`. You can put `<date` in the tag as a word to click. `Undo` reverses each of these changes.

## folders

A window works in the folder of its file. The window `proj/plan.md` works in `proj`: a line that you run there runs in `proj`, and a file name in its text is relative to `proj`.

Windows that come from there are named after the folder too:

- The output of `ls` goes to `proj/+ls`. A slash marks each folder.
- Errors go to `proj/+Errors`.
- Your notes go to `proj/+Notes`.

To work in a folder, open it: `win plumb proj/`.

## notes

To write a note about a text:

1. Select some words and press Cmd+Enter. The window `+Notes` gets the words as a quote, with the cursor below it.
2. Type your note.
3. Press Cmd+Enter again. You return to the place where you were.

If you select nothing, Cmd+Enter in a rendered text goes to your notes. Press it again there to send the notes to an agent.

For a short note, select some words and type. The words go into the tag of the window. Press Enter to add the note.

Each folder has its own `+Notes`. You can change its text. A note has an address such as `home.md:5`, the selected words, and your words. The address contains the first and the last words of the selection, as a link to a highlight in Chrome does: `home.md#:~:text=first words,last words`. The page can therefore find the place after the text changes.

Any program or agent can read the notes. `win take +Notes/body` reads them and empties the window. `win ls` lists each `+Notes` window. `win follow page` reports each new note.

## talk

Press `Talk`, or Alt+Space, and speak. The window that listens shows a sound wave below its tag, with two buttons:

- `Stop` ends the speech, and you can change the words. Alt+Space and Escape do the same.
- `Run`, `Note` or `Send` ends the speech, waits for the last words, and uses them at once. Its name says what happens. Enter in the tag does the same.

The words go to the place where typed words would go:

- If the cursor is in a text that you edit, they go to the cursor.
- If something is selected, they become a note about it.
- In all other cases, they go after the bar of the current window, for the shell or for its agent.

The page marks the words until you stop, because they can still change. Nothing runs before you press Enter or that button. If you type, the page stops listening.

An iPhone uses the speech recognition of iOS, and shows the word `listening` in place of the sound wave. A computer needs a graphics chip, and downloads a model of about 300 MB once. The sound does not leave the computer.

The page corrects the names of files, windows and commands: "home dot md" becomes `home.md`. Add other words to the file [words.txt](words.txt). A program starts to listen with `win write ID/ctl talk` and stops with `hush`.

## writing to an agent

Type `+Notes`, or another name that starts with a plus such as `+Plan`, in a tag and press Enter. This opens a window without a file. Type your text in it.

- `Send`, or Cmd+Enter, sends the whole text to an agent and empties the window. You can continue to write while the agent works. `Undo` restores the text.
- A busy agent reads the text at its next step, such as after a command. `Now`, or Cmd+Shift+Enter, interrupts the agent, and it continues with your text.
- While you answer a quote from another window, Cmd+Enter returns to that window and sends nothing. The right side of the tag tells you so. Cmd+Shift+Enter sends the notes and returns.
- `Stop` in the tag of an agent stops the current step. If the agent is idle, `Stop` ends it.

If you select some words, `Send` and `Now` send only those words and their address. You can add `Send` to the tag of any window. While you type a note in a tag, Cmd+Enter sends it with the other notes.

The right side of the tag shows which agent receives the text: the agent that you wrote to last. To choose another agent, write its name after the bar.

## agents

Run `Agent` in any tag. The agent works in the folder of that window, and its own window is `+Agent`. The first time, it asks for a model and for the key of a company.

`Claude`, `Gemini`, `GPT` and `OpenRouter` start an agent of that company and do not ask for a model. On a page that comes from a bridge, `Antigravity` starts the Antigravity of your computer. To choose a model, run `Claude haiku`. To choose the effort too, run `Claude opus high`.

The model receives what you type in the tag of the agent:

- `work through my notes` tells it to take the notes from `+Notes`.
- `watch +Notes` tells it to read each new note when you add it. It reads text that you type there yourself only after you send it.

The tag of an agent has these commands:

- `+Notes` opens the notes.
- `Read` gives the notes to the model. `Take` does the same and empties `+Notes`.
- `Model`, `Effort` and `Key` change the model, its effort and the key.

The transcript shows the actions of an agent as one line. Click the line to see each action. The line is a `steps` block, which [a view](views/steps.tl) draws. For a longer task, the agent also shows a list of its steps: `○` waits, `▸` is in progress, `✓` is done and `?` needs you. Click a mark to set a step to done, or back. The agent gets your change with its next step. The tag shows the state of the agent: "working", "done" when your answer is ready, "blocked" when it needs you, or "idle".

Text that an agent changes is highlighted for a moment. To reverse the change, press `Undo` in the tag of that window. You can write notes about the transcript too.

[Show me, step by step](<!Demo>)

## keys of companies

The browser stores each key outside the machine in this page, so no program or agent can read it. A program has only the name of the key, such as `key:api.openai.com`. When a program sends that name to that host, the browser replaces it with the key. An agent can use the key at that company, but it cannot show the key or send it to another host.

This works for any host and any program. Run `win write ctl "hidden api.example.com sk- Type a key of Example"` to type a key. A program then sends the header `authorization: Bearer key:api.example.com`. If you write a key into `keys.json`, the page moves it to the browser at the next load.

## GitHub

Run [GitHub](<!GitHub>) in any tag to sign in. It shows a code, which you enter at github.com. Then choose the repositories that this page can use.

- `cosmic git clone https://github.com/OWNER/NAME` copies a repository. `cosmic git push` and `cosmic git pr` push a branch and open a pull request as you. `cosmic git --help` lists all commands.
- A program or an agent can use the API of GitHub too, such as with `cosmic.github`: the variable `GITHUB_TOKEN` is the token to send. It contains only the name of the token, `key:api.github.com`.

The browser keeps the token as it keeps your other keys, and renews it. You can clone a public repository without a sign-in.

## forms, meters and charts

In rendered Markdown, a code block with one of these names is drawn as a form, a meter or a chart:

````
```form
task: fix the flaky test
model: (x) opus ( ) haiku
keep the branch: [x]
```

```meter
tests 3/4
```

```chart
Monday 12
Tuesday 30
```

[Go](<!echo "$task by $model">)
````

A form changes the text itself. `Edit` therefore shows your values, `Undo` reverses them, and an agent can read them. When you press a button in that window, the values go with it:

- A line of the shell receives them as variables, such as `$keep_the_branch`. Each character that is not a letter or a digit becomes `_`.
- The program of the window receives them as `values` in the event `press`.

A link that contains a space needs `<` and `>`.

A program in [views/](views/) draws each kind of block: [form](views/form.tl), [meter](views/meter.tl), [chart](views/chart.tl) and [todo](views/todo.tl). A view is a function. It takes the text of the block and returns the parts to draw, which [lib/parts.tl](lib/parts.tl) lists. To add a kind of block, write `views/NAME.tl`. The page uses it at once.

## times

The page shows a full time such as `2026-12-27T21:42:53Z` as the time since then. Point at it or click it to see the full time. A transcript has a time for each of your messages.

## jumps

Press a link or an address to jump to it. You can type there at once. To return, press `Back` in the tag of the page, or the Back button of the browser. When you close a window, you return to the place that you came from.

Hold Cmd or Ctrl and click any word to follow it. The name of a file opens the file. For any other word, the page goes to the next place in the text that has the word. Click again without moving the mouse, or press `Cmd+G`, to go to the next one, and `Look WORDS` after the bar searches for the words. The app [plumb](apps/plumb/main.tl) decides what a word means. After you change it and press `Put`, the page uses your version.

## finding

Press `Cmd+F` to search in a window. `Look` appears after the bar of its tag. Type the words there. The page highlights all matches while you type, and the right side of the tag counts them.

- Enter or `Cmd+G` goes to the next match, and Shift+Enter goes to the previous one.
- Escape ends the search. The match stays selected.
- A capital letter in the words makes the search exact. Without one, it ignores case.

To use the search of the browser instead, delete the line `Cmd+F` from [shortcuts.txt](shortcuts.txt).

## images

Paste an image, or drop a file on a window. The page stores it in the folder of that window and opens it in a new window. To show an image in a Markdown text, write `![a plan](plan.png)`. If the file changes, press `Get` to see the new version.

An SVG is text too: `Edit` shows its source, and `View` shows the image, including changes that you have not saved.

To collapse a section of Markdown, press the sign at the left of its heading. The sign appears when the pointer is on the text. Press it again to open the section. With Option or Alt, the press is for all headings of that level. This works in `View` and in `Edit`. The text in the file does not change. A search opens the section of its match. A copy in `Edit` includes the collapsed sections, and a copy in `View` has only what you see.

The file [kinds.txt](kinds.txt) sets which files open as an image, as Markdown or as a view of [views/](views/). To show each file `NAME.meter` as meters, add the line `.meter meter`.

## windows as files

A program reads and changes the windows with the command `win`. Each window has an id, such as `k3f9a`. You can use its name in place of the id. An agent, as any program, has the id of its window. It is also in the variable `WINDOWID`.

To read:

- `win ls` lists the windows, each with its id, name and state.
- `win cat k3f9a/body` prints the body, and `win cat k3f9a/tag` prints the tag.
- `win take +Notes/body` prints the body and empties the window.
- `win cat k3f9a/state` prints what its program reported, as JSON.
- `win cat k3f9a/values` prints the values of its forms, as JSON.
- `win follow k3f9a` prints each event of the window. `win follow page` prints the events of all windows.

To change a window:

- `win write k3f9a/body WORDS` replaces the body. Without words, it reads the standard input.
- `win write k3f9a/tag "plan.md Del Note make |"` sets the tag. The words become commands.
- `win write k3f9a/status "14:46"` shows a short text at the right of the tag. It is Markdown, so it can contain a button: `[Stop](!Stop)`.
- `win write k3f9a/ctl "level 0.2 0.7"` adds two bars to a sound wave in the tag. A level is between 0 and 1. The wave goes away one second after the last level.
- `win write k3f9a/ctl del` closes the window, as `Del` does. Other lines for `ctl` are `move 3`, `hide`, `show`, `view`, `edit`, `get`, `put`, `stop`, `undo`, `redo`, `open FILE`, `new FILE`, `press WORD` and `run LINE`. `press` does what a press on that word does. `run` runs a line as if you typed it. `hide` takes the window of a running program off the page, and `List` can show it again.
- `win plumb home.md:5` shows line 5 of that text, as a press on the address does.

To run programs and talk to them:

- `win run LINE` runs a line of the shell in its own window. Use it for a program that continues to run, such as a clock. `win run -i LINE` also prints the id of the window. `win run --column 3 LINE` opens the window in column 3, and the page keeps its view.
- `win say +Claude WORDS` sends words to the program of a window, such as an agent. `win ask +Claude WORDS` also waits for the answer and prints it.
- `win wait +Claude` waits until the program does not work any more, or ends, and prints its state.

Any program can report what it does. In a script, `win state` does this:

```sh
win state working 40% Pushing image
win state done Image pushed
```

A script can also show its steps in its window:

```sh
win todo '[x] Build' '[~] Push' '[ ] Test'
```

The next `win todo` replaces the list.

A program in Teal calls `State.working("Pushing image", 40)`, `State.blocked`, `State.done`, `State.failed` or `State.idle` of [lib/state.tl](lib/state.tl). These print a line that the window does not show, by the [Program Status Protocol](https://www.superlogical.com/rex/docs/build/program-status), so other programs that follow the protocol work here too. They get no answer when they ask whether the protocol is there. `win state` writes to `k3f9a/state` of its own window, so it also works in a pipe. The text of `k3f9a/status` is not a state.

The state is `working`, `blocked`, `done`, `error` or `idle`. The tag shows it with the message. The number of a column out of view shows it too: `…` for working, `?` for blocked, `✓` for done and `!` for an error. `done` and `error` stay until you go to the window. This is how agents and other programs in the page know when a program is ready.

A program can leave out the id of its own window: `win write body WORDS`. After `win write ctl input`, it receives each line that you type there as an event `line`. After `win write ctl console`, it receives the lines that you type in the text of the window, as [Shell](apps/Shell/main.tl) does. The text that you type stays below its output.

The page has files too. `page/tag` is the tag at the top, and `page/status` is the text at its right. `win write page/ctl newcol` makes a column, and `column 3`, `left` and `right` bring columns into view. The lines `tidy`, `map`, `lock` and `restart` do what the words `Tidy`, `Map`, `Lock` and `Restart` do.

In the window of an agent, `run` sends the line to the model: `win write +Agent/ctl "run ls"` tells the model "ls". To start a program, use `win run`.

## apps

An app is a folder in [apps/](apps/) with a Teal program, `main.tl`. The name of the folder is a command in the shell and in each tag. This page itself consists of apps. You can change them, and the next run uses your version:

- [Agent](apps/Agent/main.tl) is the agent. [Claude](apps/Claude/main.tl), [Antigravity](apps/Antigravity/main.tl), [Gemini](apps/Gemini/main.tl), [GPT](apps/GPT/main.tl) and [OpenRouter](apps/OpenRouter/main.tl) start it for one company.
- [windows](apps/windows/main.tl) holds the windows. After you change it, load the page again. If it does not start, the page shows the error and offers to start the original.
- [plumb](apps/plumb/main.tl) decides what a press on a text means.
- [win](apps/win/main.tl) is the command `win`.
- [GitHub](apps/GitHub/main.tl) signs in to GitHub.
- [Clock](apps/Clock/main.tl) shows the time at the top of the page. Start it with `win run Clock`. Its window has a form for the time zone and the format.
- [List](apps/List/main.tl) lists the windows.
- [Shell](apps/Shell/main.tl) is a shell in a window.
- [Measure](apps/Measure/main.tl) shows what is slow.
- [Tailnet](apps/Tailnet/main.tl) makes this page a machine of your tailnet.
- [Counter](apps/Counter/main.tl) and [Demo](apps/Demo/main.tl) are examples.

To make an app, write `apps/Seattle/main.tl`:

```tl
local Clock = require("cosmic.clock")
local Link = require("lib.link")
local Time = require("cosmic.time")

local zone = assert(Time.zone("America/Los_Angeles"))
while true do
  local now = Time.civil(Clock.now_ns(), zone)
  assert(Link.write("page/status", ("%d:%02d"):format(now.hour, now.minute)))
  assert(Clock.sleep(Clock.seconds(5)))
end
```

Start it with `win run Seattle`. `Stop` in its window ends it. To start it with the page, add that line to [start.sh](start.sh).

Each app, and each program in the home folder, can use the modules in [lib/](lib/). `require("lib.link")` reads and writes the windows as `win` does. An app starts in the folder where you ran it. A background program that you start with `&` ends when its line ends, so use `win run`.

## tailnet

[Tailnet](<!win run Tailnet>) makes this page a machine of your [Tailscale](https://tailscale.com) network. Press `Join`, and approve the machine at the address that appears. All programs and agents here then reach your other machines by name:

- `cosmic fetch http://NAME` gets a page from a machine. A program uses the same names, with http, https or any TCP port.
- `cosmic tailscale status` lists the machines, and `cosmic tailscale ping NAME` shows the way to one.
- A machine that offers to be an exit node can carry all other connections too. A page reaches most sites only if they allow it, and an exit node has no such limit. A site for which you gave a key is still reached by the browser.

The page joins again each time it loads, until you press `Leave`. The browser stores the keys of this machine beside your other keys, where no program can read them. `Tailnet join --help` tells how to join with a key, or at another control server such as Headscale.

## speed

The page, the machine and its programs record how long their work takes. The records are in `/disk/measures.db`, an SQLite file that stays in this browser. [Measure](<!Measure>) shows a report: the last start, the time for each kind of work, and the slowest single events. An agent can read the same records, so you can ask it why something is slow.

`Measure SQL` runs a query, such as `Measure "SELECT * FROM summary ORDER BY total DESC LIMIT 20"`. The tables are `event`, `time` and `summary`. The report explains the kinds of record.

A program records its own work with `Measure.span("name")` of `cosmic.measure`. Its requests and its SQL are recorded automatically. To stop the records of a program, start it with `COSMIC_MEASURE=`. To delete all records, run `rm /disk/measures.db` and load the page again.

## your files

You configure the page with files in the home folder, [~/](~/). Open a file, change it and press `Put`. A program or an agent can change these files too.

- [style.css](style.css) sets the colors, fonts and sizes. The page applies a change at once.
- [apps/](apps/) and [lib/](lib/) hold the apps and the modules that they share.
- [start.sh](start.sh) runs each time the machine starts: after `Restart`, or with a new version of the page.
- [settings.txt](settings.txt) sets the number of columns in view, the words in the tag of a new column or agent, and the first model and effort of `Agent`.
- [agent.md](agent.md) holds the instructions for each new agent.
- [kinds.txt](kinds.txt) sets how a window shows each kind of file, such as `.md` as Markdown and `.svg` as an image.
- [shortcuts.txt](shortcuts.txt) sets the keys. A shortcut can run any word of a tag or any line of the shell.
- `keys.json` holds the names of the keys that you gave.
- [home.md](home.md) is this text.

A theme is a `style.css`. Press one to use it: [Acme](<!cp themes/acme.css style.css>) [Day and night](<!cp themes/day-night.css style.css>) [Original](<!cp /use/style.css style.css>). The original has the colors of Pierre Dark for people who see red and green alike. To make a theme, change `style.css` and keep a copy in [themes/](themes/).

A new version of this page replaces only the files that you did not change. If you changed one file of an app, the whole app stays as it is. The folder `/use` holds the original of each file:

- To see what differs, run `diff /use/home.md home.md`.
- To restore an original, delete your file and load the page again.
- If you cannot see or use the page, add `?plain` to its address. The page then runs the originals and keeps your files.

## docs

[Docs](!Docs) shows the guides of cosmic, and searches all documentation while you type. Type a few words, such as `read a file`, or a name, such as `Fs.read`. Enter opens the first result. You can also run `Docs Fs.read` in any tag.

The pages are files in the folder `/docs`, so you can link, search and quote them like your own files. They all open in one window, and `Back` returns to the page before. To keep a page open beside it, hold Cmd and click the link.

Hold Cmd and click a name such as `Fs.read` in any text, also in a program, to open its page.

`Try it` below an example copies it to the folder `try` and runs it. Change it and run it again.

## selecting

Each extra click selects more:

- Two clicks select a word, or a whole name such as `a/plan.md:5`.
- Three clicks select a sentence. In code they select a line, in JSON an item, in a table a field.
- Four clicks select a paragraph. In code they select a whole statement, such as an `if` or a function.
- Each further click selects the next larger part: a list, a section, the whole text.

Hold a key to select a larger part with one click:

- Option and a click select a sentence, or a line of code.
- Cmd, Option and a click select a paragraph, or a statement of code.

Each further click then selects the next larger part. On other computers, Option is Alt and Cmd is Ctrl.

Hold Shift and click to extend the selection. It extends to the whole word, sentence or paragraph that you click, before or after the first one.

Two clicks on a bracket or a quotation mark select the text between the pair. To select more units of the same kind, keep the button down and move the mouse.

Option+Up selects the next larger part in smaller steps, and Option+Down goes back. These keys also work while the cursor is in the tag.

Cmd+A in a body selects the whole text. In a tag it first selects one side of the bar, and the second time the whole tag.

## sizes and places

The page chooses a place for a new window, as Acme does:

- A file opens in the current column. It takes a large blank space below a text if there is one, or else half of the current window or of the largest window.
- Output and notes go to the last column in view.
- When you close a window, the window below it takes the space.

To change the width of two columns, drag the line between them. To change the height of a window, drag its upper edge.

The box at the left of a tag moves the window or the column:

- Drag it to change the size or the place.
- Click it to give that window or column the most space. Click it again to share the space equally.

To go through the windows of a column, hold Cmd or Option and scroll up or down over it. Each scroll makes the next window active, and gives it half of the column if it has less.

`Map` shows all windows at once:

- Press a window to go to it, or press `Map` or Escape to go back.
- Drag a window to move it. Drag the bar above a column to move the column.

On a phone, or in a narrow browser window, one window fills the page. `--tag-side: 1` in `style.css` puts the tag of each window at the bottom.

- Swipe sideways to go to the next column.
- Swipe up or down on the tag to go to the next window of the column. At the end of a text, you can swipe on the text too.
- Press `Map` at the top, or pinch with two fingers, to see all windows. Press a window to go to it.
- To write a note, hold a word to select it, then press the empty part of the tag and type.

You can install this page as an app. On an iPhone, press Share, then Add to Home Screen. In Chrome, press Install in the address bar. The app also starts without a network. On an iPhone, the app and Safari keep separate files.

## more columns

You can have as many columns as you want. The page shows two of them, and the others wait at the left and the right. To put a window out of the way, move it to a column that waits. Its program continues to run.

Each column has a number. The numbers are at the top right, and those in view stand out. The columns in view follow one another: with four columns, the page shows 1 and 2, 2 and 3, or 3 and 4.

- Press a number, or Cmd and the number, to go to that column.
- Cmd+. shows the next column at the right, and Cmd+, the next one at the left. You can also scroll or swipe sideways, one column at a time. With Cmd or Option, this also works over wide code, which otherwise scrolls first.
- Drag the box of a window onto a number to move the window there. The last number, which appears during the drag, makes a new column. You can also write `Move 3` in the tag.
- `Columns 3` in any tag shows three columns. If they do not fit, the page shows fewer. `--column-width` in `style.css` sets the minimum width of a column.

A browser can use Cmd and a number for its own tabs. In that case, install the page as an app, or change the keys in [shortcuts.txt](shortcuts.txt).

## locking your files

This browser stores your files and windows. To lock them with a passkey, write `Lock` in the tag at the top and press it. The page then asks for the passkey each time it loads.

- The first lock asks for the passkey twice: once to create it, and once to check it. The page then opens with the locked files.
- The first lock copies all files to a locked store and then deletes the old files. During the copy, it needs as much free space as the files take.
- Only the page's own copy of `style.css` stays readable.
- Without the passkey, nobody can open the files, and there is no recovery. Keep the passkey safe.
- After the first lock, `Lock` ends all programs and locks the page again.
