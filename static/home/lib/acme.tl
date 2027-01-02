--- The windows as files, at /mnt/acme. The files have the names and the meaning of those of the editor Acme in Plan 9, acme(4). A few of them are ours.
--- The file `README` there lists them.
---
--- The program of the windows (apps/windows/main.tl) serves these files, and gives this module what it knows and can do in an [`Acme.Page`]. Here is only
--- how a file reads, and what a text that a program writes there means.

local Channel = require("cosmic.channel")
local Cons = require("lib.cons")
local Directory = require("cosmic.directory")
local Edit = require("lib.edit")
local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local Lines = require("lib.lines")
local Service = require("cosmic.service")
local State = require("lib.state")
local String = require("cosmic.string")
local Updates = require("lib.updates")
local sys = require("cosmic.sys")

--- The file `README`, which lists the files.
local README <const> = [[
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
- `ctl` takes commands: `name plan.md`, `get`, `put`, `clean`, `dirty`, `addr=dot` (take the place that the person selected into `addr`), `show` (select `addr` and go there), `del`, `cleartag`, `move 3`, and the others [below](#commands-for-ctl). A read gives the line of `index`.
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
- `screens/main/ctl` moves the view: `column NAME`, `window ID`, or `show 2 columns 3 windows`. No other file moves it, so a program can fill a column that nobody looks at.
- `screens/main/status` shows a short text at the top right of the page, and `screens/main/tag` is the tag at the top.
- `do ID LINE` in `screens/main/ctl` does what you would do: LINE is one of the commands below, and `page` in place of the id is for the whole page. It can move the view: `echo 'do page newcol' > screens/main/ctl`.
- `columns/layout` has all columns and windows with their sizes, as JSON. A write restores a layout. Windows that opened since then stay on the page:

  ```sh
  cat /mnt/acme/columns/layout > before
  cat before > /mnt/acme/columns/layout
  ```

## commands for ctl

- `get`, `put`, `undo`, `redo`, `stop`, `view` and `source` do what the words in a tag do. `edit ,s/old/new/g` changes the text, and ignores what you selected.
- `tag plan.md Get Del make |` sets the whole tag. The words become commands. Without the bar, what comes after it stays.
- `open FILE` and `new FILE` do what the lines in a tag do.
- `press WORD` does what a click on that word does, and `run LINE` runs a line as if you typed it after the bar. In the window of an agent, that line goes to the model.
- `line WORDS` shows words after the bar. They do not run.
- `hide` takes the window of a running program off the page, and `show` returns it.
- `folder PATH` names the folder of the window, if its name cannot show it, because the folder has a space or a `|`.
- `binds LINE` is a line of `bind`, `mount` and `unmount`, with `&&` between them, that runs before the program of the window goes on after the page loads again. In the shell of a window or a script, the variable `BINDS` has such a line of what was bound there.
- `stops` tells the page that the program handles `Stop` itself, as an event. After `stops only`, a press does what it does without a program that reads `event`.
- `hidden HOST BEGINS WORDS` shows [a field for a key](/use/guide/12-connections.md), and `forget HOST` a button that deletes the key.
- `draw` starts to draw. `draw pen`, `draw arrow`, `draw box`, `draw text` and `draw erase` choose the tool, and `draw done` ends it. `erase k3x9a7bq` removes the mark `k3x9a7bq`.

For `page`: `newcol`, `tidy`, `map`, `lock` and `restart` do what the words in the tag at the top do.
]]

local record Acme
  --- The folder of the files.
  AT: string

  --- A window, as it is now.
  record Window
    id: string
    tag: string
    --- The name at the start of the tag, or "".
    name: string
    body: string
    --- Whether the body has unsaved changes.
    changed: boolean
    --- What its program reports (lib/state.tl), or "", and the words about it.
    state: string
    says: string
    --- The line that made the text, or "", the window or the column where it ran, or "", and whether its program still runs.
    ran: string
    from: string
    runs: boolean
    --- Whether it shows the text as a page.
    rendered: boolean
    --- The number of bytes of the body before the output point, if the window has one.
    point?: integer
    --- Whether Enter only breaks the line.
    holds: boolean
    --- Whether it has a field for messages, and its program shows the texts itself.
    field: boolean
  end

  record Column
    id: string
    --- Its name, or its id if it has none.
    name: string
    windows: {string}
    --- The place of the first window in view, or nil if the column is out of view.
    top?: integer
  end

  --- The events of a window, as lines of JSON. `close` ends them.
  record Events
    queue: Channel.Queue<string>
    close: function()
  end

  --- The numbers of columns and windows that the person wants to see.
  record Shown
    columns: integer
    windows: integer
  end

  --- What [`Acme.serve`] returns.
  record Served
    --- Tells the readers of `log` what happened to a window: `new`, `get`, `put`, `focus` or `del`.
    log: function(id: string, op: string, name: string, more?: {{Json.Value}})
    --- Ends the files. A program that has one open gets an error.
    close: function()
  end

  --- What the program of the windows can do. An id in a call is that of a window.
  record Page
    --- The columns in their order.
    columns: function(): {Column}
    --- The windows that are in no column, because their programs have not printed anything yet.
    hidden: function(): {string}
    window: function(id: string): Window?
    --- Returns what the person selects in a window now, or the place of the cursor.
    dot: function(id: string): (Edit.Range) | (nil, Failure)
    --- Makes an empty window in a column, or without one where the person is. Returns its id.
    make: function(column?: string): string
    --- Runs a line of the shell in a window of its own, as if someone typed it in the window `from`. The window appears in `column` when the program
    --- prints something. `binds` is a line of the shell that runs before it, or nil for that of `from`. Returns its id.
    start: function(line: string, from?: string, column?: string, binds?: string): (string) | (nil, Failure)
    --- Does what a person does with a key, a click or a word of a tag, in a window, a column, or the page. Unlike `control`, this can move the view.
    act: function(id: string?, line: string): (true) | (nil, Failure)
    --- Reads or replaces a text that belongs to no window, such as `page/layout`.
    get: function(path: string): (string) | (nil, Failure)
    set: function(path: string, text: string): (true) | (nil, Failure)
    --- Runs a line of `ctl` for a window or a column, or for the page without an id.
    control: function(id: string?, line: string): (true) | (nil, Failure)
    tag: function(id: string, tag: string): (true) | (nil, Failure)
    --- Replaces the text from the byte `from` to the one before `past`. `moves` returns the new place of a place in the text, a number of bytes before
    --- it, where the text has changes on both sides of the output point.
    replace: function(id: string, from: integer, past: integer, text: string, moves?: function(place: integer): integer): (true) | (nil, Failure)
    --- Adds a text at the end, or sends it to the program that reads the window.
    append: function(id: string, text: string): (true) | (nil, Failure)
    --- Takes a whole text that was added at the end of a window whose program did not read it. The program gets it if it writes `fieldon` later, or has
    --- done so since. Returns false if the program reads the window in another way.
    early: function(id: string, text: string): boolean
    --- Puts output in at the output point.
    print: function(id: string, text: string): (true) | (nil, Failure)
    --- Waits for a text that was sent to the program of the window, and takes at most `count` bytes of it. The boolean tells whether a whole text ends there.
    --- Fails if the window is closed.
    take: function(id: string, count: integer): (string, boolean) | (nil, Failure)
    --- Makes the window one whose program reads `cons`. The program calls what this returns when it reads no more.
    reads: function(id: string): (function()) | (nil, Failure)
    --- Whether a text that is added to the window is a message to its program.
    hears: function(id: string): boolean
    hold: function(id: string, holds: boolean): (true) | (nil, Failure)
    --- Sets whether the window has a field for messages. Its program then shows the texts itself.
    field: function(id: string, field: boolean): (true) | (nil, Failure)
    --- Moves the output point to `bytes` bytes after the start.
    point: function(id: string, bytes: integer): (true) | (nil, Failure)
    --- Prints a text in the window `+Errors` of the folder of the window.
    errors: function(id: string, text: string)
    --- Takes a report of the program (lib/state.tl), or shows another text at the right of the tag.
    status: function(id: string, text: string): (true) | (nil, Failure)
    values: function(id: string): (string) | (nil, Failure)
    --- Returns a picture of the window, as PNG.
    picture: function(id: string): (string) | (nil, Failure)
    --- Returns the events of a window from now on.
    follow: function(id: string): Acme.Events
    --- Does what an event would do without a program that follows them.
    returns: function(id: string, event: {string: Json.Value}): (true) | (nil, Failure)
    show: function(): Acme.Shown
    --- The window where the person is, or "".
    active: function(): string
    --- Returns the form of a path for a tag.
    short: function(path: string): string
    --- Brings a column or a window into view.
    bring: function(id: string)
    setting: function(name: string, n: integer): (true) | (nil, Failure)
  end
end

Acme.AT = "/mnt/acme"

--- What `new/` has: the files that a program can write before it knows the window.
local NEW <const>: {string} = { "body", "consctl", "ctl", "status", "tag" }
--- What `WINDOW/` has.
local FILES <const>: {string} = { "addr", "body", "cons", "consctl", "ctl", "data", "edit", "errors", "event", "marks", "outpoint", "rdsel", "status", "tag", "values", "window", "xdata" }
--- The commands of the page that move the view. Only `ctl` of a screen does that.
local MOVES <const>: {string: boolean} = { back = true, column = true, columns = true, first = true, focus = true, go = true, left = true, map = true, next = true, previous = true, right = true, turn = true, window = true, windows = true }
--- What a screen does without a window: the moves of its view, and what only a host can do.
local SCREENS <const>: {string: boolean} = { back = true, draw = true, left = true, lock = true, map = true, restart = true, right = true, switch = true }
--- The other files of a screen, and the texts behind them ([`Page.get`]).
local TEXTS <const>: {string: string} = { info = "page/info", status = "page/status", tag = "page/tag" }
--- The one screen that the program has today. Step 3 of the plan gives each page and app its own.
local SCREEN <const> = "main"

--- Where `edit` begins, whatever the address is that the programs share.
local START <const>: Edit.Range = { from = 1, past = 1 }

--- Returns the number of characters in the first `bytes` bytes.
local function characters(text: string, bytes: integer): integer
  return utf8.len(text:sub(1, bytes)) or bytes
end

--- Returns a range of bytes as an address, such as `#12,#15`.
local function address_of(text: string, at: Edit.Range): string
  local from, past = characters(text, at.from - 1), characters(text, at.past - 1)
  return "#" .. tostring(from) .. (if past ~= from then ",#" .. tostring(past) else "" end) .. "\n"
end

--- Returns a function that gives each write to `puts` without the start of a character that the next write completes, and one that gives it what is left.
local function whole(puts: function(data: string): (true) | (nil, Failure)): function(data: string): (true) | (nil, Failure), function(): (true) | (nil, Failure)
  local rest = ""
  return function(data: string): (true) | (nil, Failure)
    data, rest = rest .. data, ""
    local at = data:find("[\xC0-\xFF][\x80-\xBF]*$")
    if at ~= nil then
      local first = data:byte(at) or 0
      local size = if first >= 0xF0 then 4 elseif first >= 0xE0 then 3 else 2 end
      if #data - at + 1 < size then data, rest = data:sub(1, at - 1), data:sub(at) end
    end
    if data == "" then return true end
    return puts(data)
  end, function(): (true) | (nil, Failure)
    if rest == "" then return true end
    return puts(rest)
  end
end

--- Returns fields as a line of JSON in this order. The id comes first, so `cut -d '"' -f 4` prints it. A field with false or an empty text is left out.
local function row(fields: {{Json.Value}}): string
  local out: mut {string} = {}
  for _, one in ipairs(fields) do
    if one[2] == "" or one[2] == false then continue end
    out[#out + 1] = assert(Json.encode(one[1]!)) .. ":" .. assert(Json.encode(one[2]!))
  end
  return "{" .. table.concat(out, ",") .. "}\n"
end

local function no_window(id: string): Failure
  return Failure.new("the window " .. id .. " is closed")
end

--- The `addr` of a window, and the text in which it is that range.
local record Place
  mut at: Edit.Range
  mut of: string
end

local class Files
  page: Acme.Page
  --- The address of each window that a program has used.
  places: mut {string: Place}
  --- The programs that read `log`.
  logs: mut {Channel.Queue<string>}

  --- Tells the readers of `log` what happened to a window: `new`, `get`, `put`, `focus` or `del`.
  function log(self, id: string, op: string, name: string, more?: {{Json.Value}})
    if op == "del" then self.places[id] = nil end
    if #self.logs == 0 then return end
    local fields: mut {{Json.Value}} = { { "id", id }, { "op", op }, { "name", name } }
    for _, one in ipairs(more or {}) do
      fields[#fields + 1] = one
    end
    for _, one in ipairs(self.logs) do
      local _, _ = one:try_send(row(fields))
    end
  end

  --- Returns the address of a window, which moves with the text.
  function place(self, window: Acme.Window): Edit.Range
    local its = self.places[window.id] or { at = { from = 1, past = 1 }, of = window.body }
    self.places[window.id] = its
    if its.of ~= window.body then
      local change = Updates.difference(its.of, window.body)
      local function moved(at: integer): integer
        if at < change.at then return at end
        return if at >= change.at + #change.was then at + #change.now - #change.was else change.at end
      end
      its.at, its.of = { from = moved(its.at.from), past = moved(its.at.past) }, window.body
    end
    return its.at
  end

  --- Reads an address in the text of a window. It starts at `at`, or at the address that the programs share.
  function address(self, window: Acme.Window, words: string, at?: Edit.Range): (Edit.Range) | (nil, Failure)
    local line = String.trim(words)
    if line == "" then
      return nil, Failure.new("write an address, such as 5,7 or #120 or /word/ or $")
    end
    local found, why = Edit.run(window.body, line, at or self:place(window))
    if found == nil then return nil, why end
    if found.selects == nil then
      return nil, Failure.new(line .. ": this is a command and not an address")
    end
    return found.selects!
  end

  function line(self, window: Acme.Window): string
    local where = ""
    for i, column in ipairs(self.page.columns()) do
      for n, id in ipairs(column.windows) do
        if id == window.id then where = tostring(i) .. Lines.letter(n) end
      end
    end
    return row({ { "id", window.id }, { "name", window.name }, { "place", where }, { "characters", utf8.len(window.body) or #window.body }, { "changed", window.changed }, { "state", window.state }, { "says", window.says }, { "rendered", window.rendered }, { "runs", window.runs }, { "ran", window.ran }, { "from", window.from }, { "tag", window.tag } })
  end

  function index(self): string
    local out: mut {string} = {}
    local function add(ids: {string})
      for _, id in ipairs(ids) do
        local window = self.page.window(id)
        if window == nil then continue end
        local line = self:line(window)
        out[#out + 1] = line
      end
    end
    for _, column in ipairs(self.page.columns()) do
      add(column.windows)
    end
    add(self.page.hidden())
    return table.concat(out)
  end

  --- The columns in their order: name, state and windows.
  function columns(self): string
    local out: mut {string} = {}
    for i, column in ipairs(self.page.columns()) do
      local has: mut {string: boolean} = {}
      for _, id in ipairs(column.windows) do
        local window = self.page.window(id)
        if window ~= nil then has[window.state] = true end
      end
      local first = ""
      for n = #State.URGENT, 1, -1 do
        if has[State.URGENT[n]!] == true then first = State.URGENT[n]! end
      end
      out[i] = row({ { "name", column.name }, { "state", first }, { "windows", Json.array(column.windows) } })
    end
    return table.concat(out)
  end

  --- What the screen shows: how many columns and windows the person wants to see, the first column in view, the first window in view of each such
  --- column, and the active window.
  function view(self): string
    local shown = self.page.show()
    local first = ""
    local tops: mut {string: Json.Value} = {}
    for _, column in ipairs(self.page.columns()) do
      local top = column.top
      if top == nil then continue end
      if first == "" then first = column.name end
      local window = column.windows[top]
      if window ~= nil then tops[column.name] = window end
    end
    return row({ { "show", { columns = shown.columns, windows = shown.windows } }, { "first", first }, { "top", tops }, { "active", self.page.active() } })
  end

  --- Returns the column with a name or a number.
  function column(self, name: string): Acme.Column?
    local all = self.page.columns()
    local n = math.tointeger(tonumber(name))
    if n ~= nil and all[n] ~= nil then return all[n] end
    for _, one in ipairs(all) do
      if one.name == name or one.id == name then return one end
    end
    return nil
  end

  --- Refuses a name that could not be told from another file or from a number.
  function names(self, name: string): (true) | (nil, Failure)
    if name:find("^%a[%w_.-]*$") == nil or name == "ctl" or name == "index" or name == "layout" then
      return nil, Failure.new(name .. ": the name of a column has letters, digits and `_.-`, begins with a letter, and is not ctl, index or layout")
    end
    return true
  end

  --- `columns` as a directory: `mkdir` makes a column, `mv` gives it another name, and `rmdir` removes it, as `Delcol` does.
  function all_columns(self): Directory.File
    local page = self.page
    return {
      names = function(): {string}
        local names: mut {string} = { "ctl", "index", "layout" }
        for _, column in ipairs(page.columns()) do
          names[#names + 1] = column.name
        end
        return names
      end,
      make = function(name: string): (true) | (nil, Failure)
        local ok, why = self:names(name)
        if ok == nil then return nil, why end
        return page.control(nil, "newcol " .. name)
      end,
      remove = function(name: string): (true) | (nil, Failure)
        local column = self:column(name)
        if column == nil then return nil, Failure.new(name .. ": this is no column") end
        return page.control(column.id, "delcol")
      end,
      move = function(from: string, name: string): (true) | (nil, Failure)
        local old = from:match("^columns/([^/]+)$")
        local column = if old ~= nil then self:column(old) else nil end
        if column == nil then return nil, Failure.new(from .. ": this is no column") end
        local ok, why = self:names(name)
        if ok == nil then return nil, why end
        local other = self:column(name)
        if other ~= nil and other.id ~= column.id then
          return nil, Failure.new(name .. ": there is a column with this name")
        end
        return page.control(column.id, "name " .. name)
      end,
    }
  end

  --- Closes the window `id`, as `del` in its `ctl` does.
  function close(self, id: string): (true) | (nil, Failure)
    if self.page.window(id) == nil then return nil, Failure.system(sys.EPERM, id) end
    return self.page.control(id, "del")
  end

  --- A column as a directory: `mv` puts a window below its others, and `rm -r` closes one.
  function one_column(self, column: Acme.Column): Directory.File
    return {
      names = function(): {string} return { "new", table.unpack(column.windows) } end,
      remove = function(name: string): (true) | (nil, Failure)
        -- The window can be in another column by now.
        for _, id in ipairs(column.windows) do
          if id == name then return self:close(name) end
        end
        return nil, Failure.system(sys.ENOENT, name)
      end,
      move = function(from: string, name: string): (true) | (nil, Failure)
        local id = from:match("[^/]+$") or ""
        if self.page.window(id) == nil then
          return nil, Failure.new(from .. ": this is no window")
        end
        if name ~= id then
          return nil, Failure.new(name .. ": a window keeps its id. Write name " .. name .. " to its ctl")
        end
        return self.page.control(id, "move " .. column.id .. " " .. tostring(#column.windows + 1))
      end,
    }
  end

  --- `ctl` of a screen: only a write here moves the view.
  function screen(self, line: string): (true) | (nil, Failure)
    local word, rest = line:match("^%s*(%S+)%s*(.-)%s*$")
    if word == nil or rest == nil then return true end
    if SCREENS[word] == true then return self.page.act(nil, String.trim(line)) end
    if word == "do" then
      -- `do ID LINE` runs a line of `ctl` as if the person did it in that window or column. `page` is the whole page.
      local id, act = rest:match("^(%S+)%s+(.+)$")
      if id == nil or act == nil then
        return nil, Failure.new("do: write the id of a window or page, and a line of ctl, such as do page newcol")
      end
      local column = if id ~= "page" then self:column(id) else nil end
      return self.page.act(if column ~= nil then column.id elseif id ~= "page" then id else nil end, act)
    end
    if word == "column" then
      local column = self:column(rest)
      if column == nil then return nil, Failure.new("column: there is no column " .. rest) end
      self.page.bring(column.id)
      return true
    elseif word == "window" then
      if self.page.window(rest) == nil then return nil, no_window(rest) end
      self.page.bring(rest)
      return true
    elseif word == "show" then
      local set = 0
      for n, what in rest:gmatch("(%d+)%s+(%a+)") do
        local name = if what:find("^column") ~= nil then "columns" elseif what:find("^window") ~= nil then "windows" else "" end
        if name == "" then
          return nil, Failure.new("show: write a line such as show 2 columns 3 windows")
        end
        local ok, why = self.page.setting(name, math.tointeger(tonumber(n)) or 1)
        if ok == nil then return nil, why end
        set = set + 1
      end
      if set == 0 then
        return nil, Failure.new("show: write a line such as show 2 columns 3 windows")
      end
      return true
    end
    return nil, Failure.new(word .. ": a screen has no such command. It has column NAME, window ID, show 2 columns 3 windows, do ID LINE, back, left, right, map, draw, lock, switch NAME and restart")
  end

  --- `ctl` of a window: the commands of acme(4), and those of the page (`README`).
  function control(self, id: string, line: string): (true) | (nil, Failure)
    local word, rest = line:match("^%s*(%S+)%s*(.-)%s*$")
    local window = self.page.window(id)
    if word == nil or rest == nil then return true end
    if window == nil then return nil, no_window(id) end
    if word == "name" then
      if rest:find("^~?/") ~= nil then rest = self.page.short(rest) end
      return self.page.tag(id, rest .. (if window.name ~= "" then window.tag:match("^%s*%S+(.*)$") or "" else " " .. (window.tag:gsub("^%s+", "")) end))
    elseif word == "tag" then
      -- Without a bar, what the person types after the bar stays.
      local typed = if rest:find("|", 1, true) == nil then " " .. (window.tag:match("|.*$") or "") else "" end
      return self.page.tag(id, rest .. typed .. (if String.ends_with(rest, "|") then " " else "" end))
    elseif word == "cleartag" then
      return self.page.tag(id, (window.tag:match("^[^|]*|") or (window.tag .. " |")) .. " ")
    elseif word == "delete" then
      return self.page.control(id, "del")
    elseif word == "dot=addr" or word == "show" then
      return self.page.control(id, "edit " .. String.trim(address_of(window.body, self:place(window))))
    elseif word == "addr=dot" then
      local dot, why = self.page.dot(id)
      if dot == nil then return nil, why end
      local now = self.page.window(id)
      if now ~= nil then self.places[id] = { at = dot, of = now.body } end
      return true
    end
    local ok, why = self:rest(id, word, line)
    if ok == nil then
      -- What the system says has no name in it.
      return nil, if why.errno ~= 0 and (word == "get" or word == "put") then Failure.new(window.name .. ": " .. why.message) else why end
    end
    return true
  end

  --- Runs a command that is not of these files.
  function rest(self, id: string?, word: string, line: string): (true) | (nil, Failure)
    if MOVES[word] == true then
      return nil, Failure.new(word .. ": this would move the view. Write column NAME, window ID or show 2 columns 3 windows to screens/" .. SCREEN .. "/ctl")
    end
    return self.page.control(id, line)
  end

  --- Runs `does` for each line of what a program wrote.
  function lines(self, data: string, does: function(line: string): (true) | (nil, Failure)): (true) | (nil, Failure)
    for line in String.lines(data) do
      local ok, why = does(line)
      if ok == nil then return nil, why end
    end
    return true
  end

  --- Returns `file` of the window `id` as one program has it open. All its writes to a program that reads the window are one message, and so are those
  --- to `data` and `errors`.
  function opened(self, id: string, name: string, file: Directory.File, how: Directory.How): (Directory.Open) | (nil, Failure)
    if file.open ~= nil then return file.open!(how) end
    local text: string? = nil
    local reads = if file.read == nil or not how.reads then nil else function(at: integer, count: integer): (string) | (nil, Failure)
      if text == nil then
        local now, why = file.read!()
        if now == nil then return nil, why end
        text = now
      end
      return text!:sub(at + 1, at + count)
    end end
    local puts = file.append or file.write
    if puts == nil or not how.writes then return { read = reads } end
    local message: mut {string} = {}
    -- `>` replaces the text in one step, but a program that reads the window gets it as a message.
    local replaces = name == "body" and how.empties and not self.page.hears(id)
    -- What was added before the program reads the window.
    local early: mut {string} = {}
    local write, ends = whole(function(data: string): (true) | (nil, Failure)
      if name == "body" and not replaces and #message == 0 and not self.page.hears(id) then
        early[#early + 1] = data
        return puts(data)
      end
      if name == "data" or name == "errors" or replaces or (name == "body" and (#message > 0 or self.page.hears(id))) then
        message[#message + 1] = data
        return true
      end
      return puts(data)
    end)
    return { read = reads, write = write, close = function(keeps: boolean): (true) | (nil, Failure)
      local ended, why = ends()
      if ended == nil then return nil, why end
      -- A message whose writer was cut off can be a part.
      if not keeps then return true end
      local all = table.concat(message)
      if replaces and not self.page.hears(id) then
        local window = self.page.window(id)
        if window == nil then return nil, no_window(id) end
        return self.page.replace(id, 1, #window.body + 1, all)
      end
      -- The program can have begun to read the window between two writes.
      if #early > 0 and self.page.early(id, table.concat(early) .. all) then return true end
      if all == "" then return true end
      if self.page.window(id) == nil then return nil, no_window(id) end
      if name == "body" and not self.page.hears(id) then
        return nil, Failure.new("the program of the window " .. id .. " does not read any more, so it did not get this")
      end
      return puts(all)
    end }
  end

  --- Runs each line of `data`, a command such as `,s/old/new/g`, on the text of a window, in one step. It does not use the address that the programs share.
  function commands(self, window: Acme.Window, data: string): (true) | (nil, Failure)
    local text = window.body
    local all: mut {Updates.Change} = {}
    for line in String.lines(data) do
      if String.trim(line) == "" then continue end
      local found, why = Edit.run(text, line, START)
      if found == nil then
        return nil, Failure.new(why.message .. ". Or write an address, a line break, and the text that goes there")
      elseif found.selects ~= nil then
        return nil, Failure.new(line .. ": this address needs the new text on the lines after it. To delete what is there, write " .. line .. "d")
      elseif found.line ~= nil then
        return nil, Failure.new(line .. ": this file runs no commands of the shell")
      end
      for i = #found.changes, 1, -1 do
        local one = found.changes[i]!
        local its = Updates.difference(text:sub(one.from, one.past - 1), one.text)
        its.at = its.at + one.from - 1
        all[#all + 1] = its
      end
      text = Edit.apply(text, found.changes)
    end
    if text == window.body then return true end
    return self.page.replace(window.id, 1, #window.body + 1, text, function(place: integer): integer
      local now = place
      for _, one in ipairs(all) do
        -- What replaces the last bytes before the place is before it too.
        now = if #one.was > 0 and one.at + #one.was - 1 == now then now + #one.now - #one.was else Cons.after(now, one.at, #one.was, #one.now) end
      end
      return now
    end)
  end

  --- Returns a file for a text of the page ([`Page.get`]). A write to it replaces the text.
  function text(self, path: string, writes: boolean): Directory.File
    local page = self.page
    return {
      read = function(): (string) | (nil, Failure)
        local text, why = page.get(path)
        if text == nil then return nil, why end
        return if text == "" or String.ends_with(text, "\n") then text else text .. "\n" end
      end,
      write = if not writes then nil else function(data: string): (true) | (nil, Failure)
        return page.set(path, (data:gsub("\n$", "")))
      end end,
    }
  end

  --- Returns the file `name` of a window.
  function file(self, id: string, name: string): Directory.File?
    local its = self:made(id, name)
    if its == nil or its.open ~= nil or name ~= "body" then return its end
    -- A long text comes in several writes.
    return { open = function(how: Directory.How): (Directory.Open) | (nil, Failure)
      if self.page.window(id) == nil then return nil, no_window(id) end
      return self:opened(id, name, its, how)
    end }
  end

  function made(self, id: string, name: string): Directory.File?
    local page = self.page
    --- Reads or writes with the window as it is at that moment.
    local function reads(what: function(window: Acme.Window): (string) | (nil, Failure)): function(): (string) | (nil, Failure)
      return function(): (string) | (nil, Failure)
        local window = page.window(id)
        if window == nil then return nil, no_window(id) end
        return what(window)
      end
    end
    local function writes(what: function(window: Acme.Window, data: string): (true) | (nil, Failure)): function(data: string): (true) | (nil, Failure)
      return function(data: string): (true) | (nil, Failure)
        local window = page.window(id)
        if window == nil then return nil, no_window(id) end
        return what(window, data)
      end
    end
    if name == "body" then
      return {
        read = reads(function(window: Acme.Window): string return window.body end),
        append = writes(function(_: Acme.Window, data: string): (true) | (nil, Failure)
          return page.append(id, data)
        end),
      }
    elseif name == "tag" then
      return {
        read = reads(function(window: Acme.Window): string return window.tag .. "\n" end),
        append = writes(function(window: Acme.Window, data: string): (true) | (nil, Failure)
          local words = data:gsub("%s*\n%s*", " ")
          -- The first word that a window without a name gets is its name.
          if window.name == "" and words:find("^%s*|") == nil then
            return page.tag(id, String.trim(words) .. " " .. String.trim(window.tag))
          end
          return page.tag(id, window.tag .. words)
        end),
      }
    elseif name == "ctl" then
      return {
        read = reads(function(window: Acme.Window): string return self:line(window) end),
        append = writes(function(_: Acme.Window, data: string): (true) | (nil, Failure)
          return self:lines(data, function(line: string): (true) | (nil, Failure)
            return self:control(id, line)
          end)
        end),
      }
    elseif name == "addr" then
      return {
        read = reads(function(window: Acme.Window): string
          return address_of(window.body, self:place(window))
        end),
        append = writes(function(window: Acme.Window, data: string): (true) | (nil, Failure)
          local at, why = self:address(window, data)
          if at == nil then return nil, why end
          self.places[id]!.at = at
          return true
        end),
      }
    elseif name == "data" or name == "xdata" then
      return {
        read = reads(function(window: Acme.Window): string
          local at = self:place(window)
          if name == "xdata" then return window.body:sub(at.from, at.past - 1) end
          self.places[id]!.at = { from = #window.body + 1, past = #window.body + 1 }
          return window.body:sub(at.from)
        end),
        append = writes(function(window: Acme.Window, data: string): (true) | (nil, Failure)
          local at = self:place(window)
          local ok, why = page.replace(id, at.from, at.past, data)
          if ok == nil then return nil, why end
          local now, past = page.window(id), at.from + #data
          if now ~= nil then
            self.places[id] = { at = { from = past, past = past }, of = now.body }
          end
          return true
        end),
      }
    elseif name == "rdsel" then
      return { read = reads(function(_: Acme.Window): (string) | (nil, Failure)
        local dot, why = page.dot(id)
        if dot == nil then return nil, why end
        -- `window` is from before the page answered, and its text can be an older one.
        local now = page.window(id)
        if now == nil then return nil, no_window(id) end
        return now.body:sub(dot.from, dot.past - 1)
      end) }
    elseif name == "edit" then
      return {
        write = writes(function(window: Acme.Window, data: string): (true) | (nil, Failure)
          local words, text = data:match("^([^\n]*)\n(.+)$")
          if words ~= nil and text ~= nil then
            local at, _ = self:address(window, words, START)
            if at ~= nil then return page.replace(id, at.from, at.past, text) end
          end
          return self:commands(window, data)
        end),
      }
    elseif name == "errors" then
      return {
        append = writes(function(_: Acme.Window, data: string): (true) | (nil, Failure)
          page.errors(id, (data:gsub("\n$", "")))
          return true
        end),
      }
    elseif name == "status" then
      return {
        read = reads(function(window: Acme.Window): string
          return String.trim(window.state .. " " .. window.says) .. "\n"
        end),
        append = writes(function(_: Acme.Window, data: string): (true) | (nil, Failure)
          return page.status(id, String.trim(data))
        end),
      }
    elseif name == "marks" then
      return { write = writes(function(_: Acme.Window, data: string): (true) | (nil, Failure)
        return page.set(id .. "/marks", data)
      end) }
    elseif name == "values" then
      return { read = reads(function(_: Acme.Window): (string) | (nil, Failure)
        return page.values(id)
      end) }
    elseif name == "window" then
      return { read = reads(function(_: Acme.Window): (string) | (nil, Failure)
        return page.picture(id)
      end) }
    elseif name == "outpoint" then
      return {
        read = reads(function(window: Acme.Window): string
          local at = (window.point or #window.body) + 1
          return address_of(window.body, { from = at, past = at })
        end),
        append = writes(function(window: Acme.Window, data: string): (true) | (nil, Failure)
          local at, why = self:address(window, data)
          if at == nil then return nil, why end
          return page.point(id, at.from - 1)
        end),
      }
    elseif name == "consctl" then
      return {
        read = reads(function(window: Acme.Window): string
          return (if window.holds then "holdon\n" else "holdoff\n" end) .. (if window.field then "fieldon\n" else "fieldoff\n" end)
        end),
        append = writes(function(_: Acme.Window, data: string): (true) | (nil, Failure)
          return self:lines(data, function(line: string): (true) | (nil, Failure)
            local word = String.trim(line)
            if word == "" then return true end
            if word == "fieldon" or word == "fieldoff" then
              return page.field(id, word == "fieldon")
            end
            if word ~= "holdon" and word ~= "holdoff" then
              return nil, Failure.new(word .. ": write holdon, holdoff, fieldon or fieldoff")
            end
            return page.hold(id, word == "holdon")
          end)
        end),
      }
    elseif name == "cons" then
      return { open = function(how: Directory.How): (Directory.Open) | (nil, Failure)
        if page.window(id) == nil then return nil, no_window(id) end
        local leaves: function()? = nil
        if how.reads then
          local ends_read, why = page.reads(id)
          if ends_read == nil then return nil, why end
          leaves = ends_read
        end
        local write, ends = whole(function(data: string): (true) | (nil, Failure)
          return page.print(id, data)
        end)
        --- Whether the reader has had a whole text, and now gets an end.
        local over = false
        return {
          read = if not how.reads then nil else function(_: integer, count: integer): (string) | (nil, Failure)
            if over then
              over = false
              return ""
            end
            local text, last = page.take(id, count)
            if text == nil then return nil, last end
            over = last
            return text
          end end,
          write = if not how.writes then nil else write end,
          close = function(_: boolean): (true) | (nil, Failure)
            local ended, why = ends()
            if leaves ~= nil then leaves() end
            if ended == nil then return nil, why end
            return true
          end,
        }
      end }
    elseif name == "event" then
      return { open = function(how: Directory.How): (Directory.Open) | (nil, Failure)
        if page.window(id) == nil then return nil, no_window(id) end
        local events: Acme.Events? = if how.reads then page.follow(id) else nil end
        return {
          read = if events == nil then nil else function(_: integer, _: integer): (string) | (nil, Failure)
            local event, why = events!.queue:receive()
            if event == nil then return nil, why end
            return if event == false then "" else event .. "\n" end
          end end,
          write = if not how.writes then nil else function(data: string): (true) | (nil, Failure)
            return self:lines(data, function(line: string): (true) | (nil, Failure)
              if String.trim(line) == "" then return true end
              local event, why = Json.decode_object(line)
              if event == nil then return nil, why end
              return page.returns(id, event)
            end)
          end end,
          close = function(_: boolean): true
            if events ~= nil then events.close() end
            return true
          end,
        }
      end }
    end
    return nil
  end

  --- Returns the file `name` below `new`. The first write of each program that has it open makes a window, and a read then gives the id of that one.
  function new(self, name: string, column?: string): Directory.File?
    if name == "" then return { names = function(): {string} return NEW end } end
    local known = false
    for _, one in ipairs(NEW) do
      known = known or one == name
    end
    if not known then return nil end
    return { open = function(how: Directory.How): Directory.Open
      local its: Directory.Open? = nil
      local says, made = "", ""
      --- What `from`, `binds` and `column` in `new/ctl` said.
      local from, binds: string?, string? = nil, nil
      local into = column
      --- Takes the lines of `new/ctl` that come before the window: `from ID`, `binds LINE`, `column NAME` and `run LINE`. Returns the lines after them.
      local function begins(data: string): (string) | (nil, Failure)
        local rest = data
        while its == nil do
          local line, more = rest:match("^([^\n]*)\n?(.*)$")
          local word, what = (line or ""):match("^%s*(%l+)%s+(.-)%s*$")
          if what == nil or (what == "" and word ~= "binds") or more == nil then break end
          if word == "from" then
            from = what
          elseif word == "binds" then
            binds = what
          elseif word == "column" then
            into = what
          elseif word == "run" then
            local id, why = self.page.start(what, from, into, binds)
            if id == nil then return nil, why end
            local open, unopened = self:opened(id, name, assert(self:made(id, name)), { ...how, reads = false, empties = false })
            if open == nil then return nil, unopened end
            its, says, made = open, id .. "\n", id
          else
            break
          end
          rest = more
        end
        return rest
      end
      return {
        read = if not how.reads then nil else function(_: integer, _: integer): string
          local text = says
          says = ""
          return text
        end end,
        write = if not how.writes then nil else function(data: string): (true) | (nil, Failure)
          if name == "ctl" and its == nil then
            local rest, why = begins(data)
            if rest == nil then return nil, why end
            data = rest
          end
          if data == "" then return true end
          if its ~= nil then return its!.write!(data) end
          local place = if into ~= nil then self:column(into!) else nil end
          if into ~= nil and place == nil then
            return nil, Failure.new("column: there is no column " .. into!)
          end
          local id = self.page.make(if place ~= nil then place.id else nil end)
          local open, why = self:opened(id, name, assert(self:made(id, name)), { ...how, reads = false, empties = false })
          if open == nil then return nil, why end
          local ok, refused = open.write!(data)
          if ok == nil then
            -- No empty window is left of what was refused.
            local _, _ = self.page.control(id, "del")
            return nil, refused
          end
          its, says, made = open, id .. "\n", id
          return true
        end end,
        close = function(keeps: boolean): (true) | (nil, Failure)
          local open = its
          if open == nil or open.close == nil then return true end
          local ok, why = open.close!(keeps)
          if ok ~= nil then return true end
          -- Nobody uses the window yet: it is empty, and its id was not read.
          local window = self.page.window(made)
          if window ~= nil and window.body == "" and window.name == "" and says ~= "" then
            local _, _ = self.page.control(made, "del")
          end
          return nil, why
        end,
      }
    end }
  end

  --- Returns what is at a path below [`Acme.AT`].
  function at(self, path: string): Directory.File?
    local page = self.page
    local function folder(names: {string}): Directory.File
      return { names = function(): {string} return names end }
    end
    if path == "" then
      return { names = function(): {string}
        local names: mut {string} = { "README", "columns", "event", "index", "new", "screens" }
        for _, column in ipairs(page.columns()) do
          for _, id in ipairs(column.windows) do
            names[#names + 1] = id
          end
        end
        for _, id in ipairs(page.hidden()) do
          names[#names + 1] = id
        end
        return names
      end, remove = function(name: string): (true) | (nil, Failure) return self:close(name) end }
    elseif path == "README" then
      return Service.readme(README)("", "")
    elseif path == "index" then
      return { read = function(): string return self:index() end }
    elseif path == "event" then
      return { open = function(_: Directory.How): Directory.Open
        local queue: Channel.Queue<string> = Channel.new({ capacity = 1024, overflow = "close" })
        self.logs[#self.logs + 1] = queue
        return {
          read = function(_: integer, _: integer): (string) | (nil, Failure)
            local line, why = queue:receive()
            if line == nil then return nil, why end
            return if line == false then "" else line end
          end,
          close = function(_: boolean): true
            queue:close()
            for i, one in ipairs(self.logs) do
              if one == queue then
                table.remove(self.logs, i)
                break
              end
            end
            return true
          end,
        }
      end }
    elseif path == "columns" then
      return self:all_columns()
    elseif path == "columns/index" then
      return { read = function(): string return self:columns() end }
    elseif path == "columns/layout" then
      return self:text("page/layout", true)
    elseif path == "columns/ctl" then
      return { append = function(data: string): (true) | (nil, Failure)
        return self:lines(data, function(line: string): (true) | (nil, Failure)
          local name, place = line:match("^%s*move%s+(%S+)%s+(%d+)%s*$")
          if name == nil or place == nil then
            local word = line:match("^%s*(%S+)")
            if word == nil then return true end
            return self:rest(nil, word, line)
          end
          local column = self:column(name)
          if column == nil then return nil, Failure.new("move: there is no column " .. name) end
          return page.control(column.id, "move " .. place)
        end)
      end }
    elseif path == "screens" then
      return folder({ SCREEN })
    elseif path == "screens/" .. SCREEN then
      return folder({ "ctl", "info", "status", "tag", "view" })
    elseif path == "screens/" .. SCREEN .. "/view" then
      return { read = function(): string return self:view() end }
    elseif path == "screens/" .. SCREEN .. "/ctl" then
      return { append = function(data: string): (true) | (nil, Failure)
        return self:lines(data, function(line: string): (true) | (nil, Failure)
          return self:screen(line)
        end)
      end }
    end
    local text = TEXTS[path:match("^screens/" .. SCREEN .. "/(%l+)$") or ""]
    if text ~= nil then return self:text(text, text ~= "page/info") end
    local name, below = path:match("^columns/([^/]+)/?(.*)$")
    if name ~= nil and below ~= nil then
      local column = self:column(name)
      if column == nil then return nil end
      if below == "" then return self:one_column(column) end
      local first, rest = below:match("^([^/]+)/?(.*)$")
      if first == nil or rest == nil then return nil end
      if first == "new" then return self:new(rest, column.id) end
      for _, id in ipairs(column.windows) do
        if id == first then return self:at(below) end
      end
      return nil
    end
    local id, file = path:match("^([^/]+)/?(.*)$")
    if id == nil or file == nil then return nil end
    if id == "new" then return self:new(file) end
    if page.window(id) == nil then return nil end
    return if file == "" then folder(FILES) else self:file(id, file) end
  end
end

--- Returns whether a read of the file at `path` waits for what happens next. The program that serves the files cannot show such a file.
function Acme.waits(path: string): boolean
  if not String.starts_with(path, Acme.AT .. "/") then return false end
  local last = path:match("[^/]*$")
  return last == "cons" or last == "event" or last == "window"
end

--- Serves the windows at [`Acme.AT`]. The programs that start after this see them.
function Acme.serve(page: Acme.Page): (Acme.Served) | (nil, Failure)
  local files: Files = { page = page, places = {}, logs = {} }
  local served, why = Directory.serve(Acme.AT, function(path: string): Directory.File?
    return files:at(path)
  end)
  if served == nil then return nil, why end
  return { log = function(id: string, op: string, name: string, more?: {{Json.Value}})
    files:log(id, op, name, more)
  end, close = function() served:close() end }
end

return Acme
