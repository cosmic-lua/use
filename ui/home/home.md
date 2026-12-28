# use

This page has columns, and a column has windows. Each has a tag, the line at its top. A window has a body below its tag. Here the body is the file `home.md`, rendered.

A program holds all of this. A click does what any program or agent can do too.

## Tags

A tag is text. Click in it and type. Its first word is the name of the file.

After the name, each word before the bar is a command. Click it, or press Enter in it. These are there from the start:

- `Edit` and `View` show the body as text, or rendered.
- `Get` loads the file. `Put` saves the body to it, and is there when you changed something.
- `Undo` takes the last change of the text back, whoever made it, and `Redo` makes it again. Cmd and Z do the same, with Shift for `Redo`.
- `Del` closes the window. `Stop` ends what runs there.
- `New notes.md`, written in any tag after the bar, begins a file: Enter opens its empty window, and `Put` makes the file, and its folder where there is none. If the file is there already, it opens. `New` alone opens a window without a name: write one at the start of its tag.
- `New`, `Sort` and `Delcol` are in the tag of a column, and `Newcol` in that of the page. `Delcol` moves the windows of the column to the one beside it. The tag of a column is a thin strip: rest the pointer on it to see the words. `Back` in the tag of the page goes to where you were before a jump.
- `Hide` takes a window from the page, and what runs there goes on. Press `List` in the tag of the page for the list of all windows, with buttons to show, hide and close each.
- `Tidy` in the tag of the page closes each window of a program that has ended, and each empty column. Your texts, your notes and the agents stay.

Write a word of your own there, and it is a button too. The name of a file opens it, also with a line as in `home.md:5`, so `home.md` in the tag of the page opens this text. Any other word is a line for the shell: `make` runs `make` in the folder of the window, and `Agent` in the tag of the page begins an agent. A program or an agent does the same when it writes the tag. To delete a word, click beside the words and use the keys.

## Programs

What stands after the bar in a tag is a line for the shell. Press Enter there to run it. A window shows what it prints, and the next line that begins with the same word uses that window again. A program that prints nothing has no window: while it runs, it is one of the hidden windows.

In a body that you edit, Cmd and Enter runs the line at the cursor. Alt and Enter runs what is selected.

Press these to try it:

[List the windows](<!win ls>) [Count slowly](<!for i in 1 2 3 4 5; do echo $i; sleep 1; done>) [A window with buttons](<!Counter>)

The last one is a program that draws its window in Markdown. A press on its buttons goes to the program. It is the app [Counter](apps/Counter/main.tl).

While a program follows its window, a press on a word that is not of the window goes to it. A program can also take the lines that are typed there. In all other windows both are for the shell.

## Folders

A window works in the folder of its name, so one called `proj/plan.md` works in `proj`. A line that you run there runs in that folder, and a name in the text begins there.

What comes of it is named there too: a line that begins with `ls` prints to `proj/+ls`, a fault goes to `proj/+Errors`, and your notes go to `proj/+Notes`. To work in a folder, open it: `win plumb proj/`.

## Notes

Select some words in this text, and press Cmd and Enter. That puts them into the window `+Notes`, with the cursor below them. Type what you think of them, and press Cmd and Enter again: you are back where you were. That is a note.

With nothing selected, Cmd and Enter goes to your notes, and once more sends them to an agent. If you type at once after you selected something, or click after the bar of the tag, a short note goes into the tag, and Enter keeps it.

Notes collect in the window `+Notes` of the folder, which is text that you can change. Each has its address, such as `home.md:5`, then what you selected, then your words. The address finds those words again when the text has changed, as a link to a highlight does in Chrome: `home.md#:~:text=first words,last words`.

Any program or agent can read the notes, and empty the window as it does so: `win take +Notes/body`. `win ls` finds every such window, and `win follow page` tells when a note is made.

## Talk

`Talk` in the tag of the page listens, and a second press ends that. Alt and Space do the same. The words come where typed ones would:

- in a text that you edit, at the cursor
- with something selected, as the words of a note about it
- else after the bar of the window where you are, for the shell or for the agent there.

Nothing is run or sent before you press Enter, in the tag or at its right. If you type, it stops to listen.

An iPhone hears by itself. A computer needs a graphics chip, and loads what hears once, about 300 MB. The sound does not leave the computer.

The names of files and windows, and names in the texts on the page, are written as they are: `home dot md` becomes `home.md`. Put other words into the file [words](words). A program starts it with `win write ID/ctl talk`, and ends it with `hush`.

## Write to an agent

Type `+Notes`, or any name with a plus such as `+Plan`, in a tag and press Enter. That opens a window that has no file, so its text is yours to write. Just type in it.

- Cmd and Enter, or `Send` in its tag, gives all of it to an agent and leaves the window empty. So go on with the next thing while the agent works. `Undo` brings it back.
- An agent that works reads it at its next step, such as after a command. Cmd, Shift and Enter, or `Now`, interrupts: the agent stops where it is, and goes on with what you sent.
- While you write below what you selected elsewhere, Cmd and Enter goes back and sends nothing. The tag says so at its right. Cmd, Shift and Enter sends, and goes back.
- `Stop` in the tag of an agent ends only what it does at the moment. When it does nothing, `Stop` ends the agent.

With words selected, `Send` and `Now` give only those, with their address. You can write `Send` in the tag of any window. When you type a note in the tag of a text, Cmd and Enter sends it with the other notes.

At the right of the tag you see which agent gets it: the one that you talked to last. Write the name of another one after the bar to have it go there.

## Agents

Run `Agent` in any tag. It begins in that folder, in the window `+Agent`. It asks which model it is to be, and for a key of the company, if these are not stored yet.

`Claude`, `Gemini`, `GPT` and `OpenRouter` do the same without the question about the model. `Claude haiku` names one, and `Claude opus high` says how hard it is to think too.

What you type in the tag of an agent goes to the model:

- `work through my notes` has it take them from `+Notes`.
- `watch +Notes` has each new note come to it by itself. What you write there yourself comes when you send it.

Its tag has three more words. `Model` chooses another model, `Effort` says how hard it is to think, and `Key` takes another key.

Three more words are for your notes. `+Notes` opens that window, or goes to it where it is open. `Take` gives them to the model and empties `+Notes`, and `Read` leaves them there.

What an agent did, such as the files that it read, is one line. Click it for all of them. It is a block `steps`, which [a view](views/steps.tl) draws. While the agent works its tag says so.

What an agent changes lights up for a moment. `Undo` in the tag of that window takes it back. You can make notes in the transcript too.

[Show me, step by step](<!Demo>)

## Keys of companies

The browser keeps a key outside of the machine in this page, so no program or agent can read it. They have only its name, such as `key:api.openai.com`. When a request to that host is signed with the name, the browser puts the key in its place. An agent can still use the key at that company, but it cannot show it or send it to another place.

This is for any host and program. `win write ctl "hidden api.example.com sk- A key of Example"` asks you for a key, and then `curl -H "authorization: Bearer key:api.example.com"` uses it. If you write a key into `keys.json` by hand, it is moved out when the page loads again.



## Forms, meters and charts

A block of code with one of these names shows as what it says, in each window that shows Markdown:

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

What you type or choose in a form changes the text itself, so `Edit` shows it, `Undo` takes it back, and an agent reads it. A press on a button in that window takes the values with it: a line of the shell has them as variables, with `_` for each character that is no letter or digit, such as `$keep_the_branch`. The program of a window gets them as `values` in the event `press`. A link with a space needs the `<` and `>`.

Each name is a program in [views/](views/): [form](views/form.tl), [meter](views/meter.tl) and [chart](views/chart.tl). A view is a function from the text of the block to its parts, which [lib/parts.tl](lib/parts.tl) lists. Write `views/NAME.tl`, and each block called NAME shows by it at once.

## Times

A time that is written in full in a text, such as `2026-12-27T21:42:53Z`, shows as how long ago it is. Point at it for the whole time, or click it. A transcript has one where you say something.

## Jumps

A press on a link or an address jumps to it, and you can type at once. `Back` in the tag of the page returns you, and so does Back of the browser. When you close a window, you are again where you came from.

Hold Cmd or Ctrl and click any word to follow it. What a word means is decided by an app, [plumb](apps/plumb/main.tl). Change it and press `Put`, and the next press goes by your version.

## Windows as files

A program reads and changes the windows by `win`:

- `win ls` lists them, each with its id, such as `k3f9a`, its name and its status.
- `win cat k3f9a/body` prints the body of that window, and `win cat k3f9a/tag` its tag.
- `win cat +Notes/body` does it by the name. `win take +Notes/body` leaves the window empty too.
- `win cat k3f9a/values` prints what stands in the forms there, as JSON.
- `win write k3f9a/body WORDS` changes it. Without words it takes the standard input.
- `win write k3f9a/ctl del` does what `Del` does. The other lines are `hide`, `show`, `view`, `edit`, `get`, `put`, `stop`, `undo`, `redo`, `open FILE`, `new FILE`, `press WORD` and `run LINE`. The last two do what a press on that word does, and a line that you type.
- `win plumb home.md:5` shows line 5 of that text. A press on such an address does the same. In a text that you edit, hold Cmd or Ctrl.
- `win run LINE` starts a line of the shell in a window of its own, such as a clock that goes on. `win run -i LINE` prints the id of that window.
- `win say +Claude WORDS` says that to the program of a window, such as an agent. `win ask +Claude WORDS` waits for its answer and prints that.
- `win wait +Claude` waits until it does not work any more, or until the program there has ended.
- `win follow k3f9a` prints each thing that happens there, and `win follow page` what happens in every window.
- `win write k3f9a/tag "plan.md Del Note make |"` sets the tag, whose words are then buttons. For the program of the window, a press on a word of its own is an event `press`.
- `win write k3f9a/status "14:46"` shows something at the right of the tag. It is Markdown, so it can have a button: `[Stop](!Stop)`.
- `win write ctl input`, from the program of a window, has each line that is typed there come to it too, as an event `line`.

Without an id, `win write body` means the window that shows the program.

The page has files too: `page/tag` is the tag at the top, and `page/status` stands at its right. `win write page/ctl newcol` makes a column, `tidy` does what `Tidy` does, `map` what `Map` does, and `lock` what `Lock` does.

A line that you run in the window of an agent is for its model: `win write +Agent/ctl "run ls"` tells the model `ls`. So start programs by `win run`.

## Apps

An app is a folder in [apps/](apps/) with a program `main.tl`, in Teal. Its name is a command, in each line of the shell and in each tag. All that you see here is one of them. The next run has what you changed:

- [Agent](apps/Agent/main.tl) is the agent. [Claude](apps/Claude/main.tl), [Gemini](apps/Gemini/main.tl), [GPT](apps/GPT/main.tl) and [OpenRouter](apps/OpenRouter/main.tl) call it for one company.
- [windows](apps/windows/main.tl) is the program that holds the windows. Load the page again after a change. If it does not start any more, the page says why and offers to start with the first one.
- [plumb](apps/plumb/main.tl) says what a press on some text means.
- [win](apps/win/main.tl) is the command `win`.
- [Clock](apps/Clock/main.tl) shows the time at the top of the page: `win run Clock`. Its window has a form for the zone and how it looks.
- [List](apps/List/main.tl) is the list of windows.
- [Counter](apps/Counter/main.tl) and [Demo](apps/Demo/main.tl) are examples.

To make one, write `apps/Seattle/main.tl`:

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

Then `win run Seattle` starts it, and `Stop` in its window ends it. To have it each time, put that line in [start.sh](start.sh).

The modules in [lib/](lib/) are for every app and for a program in the home folder: `require("lib.link")` reads and writes the windows as `win` does. An app begins in the folder where you ran it. A program that you start in the background with `&` ends with its line, so use `win run`.

## Your files

All that you can configure is a file in the home folder, [~/](~/). Open one, change it and press `Put`. A program or an agent can change it too.

- [style.css](style.css): colors, fonts and sizes. The page takes them at once.
- [apps/](apps/) and [lib/](lib/): the apps, and the modules that they share.
- [start.sh](start.sh): what runs each time the page loads.
- [settings](settings): the words in the tag of a new column or a new agent, and the model and the effort that `Agent` begins with.
- [agent.md](agent.md): what each agent is told first. A new agent, or one that begins again, has it.
- [shortcuts](shortcuts): what keys do, such as Cmd and Z. A shortcut does any word of a tag, or runs a line of the shell.
- `keys.json`: the names of the keys of the agents, once you gave one.
- [home.md](home.md): this text.

A theme is a style.css. Press one to put it on: [Acme](<!cp themes/acme.css style.css>) [Night](<!cp themes/night.css style.css>) [As it came](<!cp /use/style.css style.css>). To make your own, change `style.css`, and keep a copy in [themes/](themes/).

When a new version of this page comes, it replaces the files that you never changed, and leaves yours. An app stays whole: if you changed one file of it, no file of it is replaced. All files as they came are in `/use`, so `diff /use/home.md home.md` shows what is another. To have the first one again, delete yours and load the page again. If a style hides the page, open it with `?plain` at the end of its address. Everything runs as it came then, and your files stay.

## Selecting

Each click more takes more:

- Two clicks take a word, or a whole name such as `a/plan.md:5`.
- Three take a sentence. In code that is a line, in JSON an item, in a table a field.
- Four take a paragraph. In code that is a statement with all that is in it, such as an `if` or a function.
- Each further click takes the next larger thing: a list, a section, all.
- Shift and a click takes all from there up to the whole word, sentence or paragraph where you click, before or after it.

Two clicks on a bracket or a quote take what stands between. Move the mouse with the button still down to take more of the same.

Option and the arrow up take the next larger thing in smaller steps, and Option and the arrow down go back. This works from the tag too, also while you type a note.

## Sizes and places

A new window goes where Acme would put it. A file opens in the column where you are: in a large blank space below a text, or else in half of your window, or of the largest one. What a program prints, and your notes, go to the last column. When you close a window, the one below it gets the room.

Drag the line between two columns to change how wide they are, and the upper edge of a window to change how high it is.

The box at the left of a tag moves its window or column:

- Drag it to change the size, or to put it in another place.
- Click it to give the most room to that window or column. Click it again to share the room equally.

Where the columns do not fit, the page shows some of them. Scroll to the side for the others. `Map` zooms out to all windows: press one to go into it, or press `Map` or Escape to go back. Drag a window there to put it in another place, or a column by the bar above it. The least width of a column is `--column` in `style.css`.

On a phone, or in a narrow window of the browser, one window fills the page, and its tag is at the bottom.

- Swipe to the side for the next column.
- Swipe up or down on the tag for the next window of the column. At the end of a text a swipe in the text does that too.
- `Map` at the top, or two fingers that come together, zooms out to all windows. Press one to go into it.
- Hold a word to select it, then press beside the words in the tag to type a note about it.

This page can be an app. On an iPhone press Share, then Add to Home Screen. In Chrome press Install in the bar of the address. The app starts without a network too. On an iPhone it has files of its own, apart from those in Safari.

Your files and windows are kept in this browser. `Lock`, which you write in the tag at the top, locks them with a passkey: the machine then starts only once you give it. The first time, all files are copied to a locked place, which takes as much room again, and the old ones are deleted. Only the page's own copy of `style.css` stays readable. Without the passkey nobody can open them, and there is no other way in, so keep it where your other passkeys are. After that, `Lock` ends all programs and locks the machine again.
