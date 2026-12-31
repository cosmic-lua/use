--- Holds the state of the page: its columns, their windows, and the tag and body of each. The page only draws this state. Everyone changes it by the
--- same calls. The page sends the actions of the person as lines of JSON on the standard streams. A program calls `win`, which connects to a port of
--- the loopback.
---
--- Paths are below `/dev/windows`. `ID` is the id of a window, such as `k3f9a2xq`, or its name, such as `+Claude`, relative to the folder of the program
--- that asks:
--- - `page/tag`, `page/ctl`, `page/status` and `page/event` are the tag, the commands, the status and the events of the whole page. `page/layout`
---   lists the columns, their windows and the share of each. The number of a column is its place in that list. A program that writes back what it read
---   restores the page, with the columns that were in view (`seen`): a column or window that is gone is left out, and a window that came since then
---   stays. `page/info` has what the host tells about itself and the system ([`Host.Facts`] in lib/host.tl).
--- - `ID/tag` and `ID/ctl` belong to a column or a window. A write to `ctl` runs one command for each line, and a read returns the state. The answer
---   to a write has the id of the window that it opened or started, or of the column that it made, as `began`.
--- - `ID/body` is the text of a window. A write to `ID/add` appends to it. A read with `take` also empties the body, in one step.
--- - `ID/sel` is the text that the person has selected in a window, below its address, or nothing. The host answers with the selection of this moment.
--- - `ID/to` is the id of the window that gets the text at `Send`, or nothing.
--- - `ID/ran` is the line that made the text of a window, or nothing.
--- - `ID/event` has the events of a window, for the program that follows it.
--- - `ID/status` is Markdown that shows at the right of the tag, such as a clock or a button. It is not part of the text of the tag.
--- - `ID/state` is what the program reported about its work (lib/state.tl): a JSON array of records, of which the window shows the first one. A write is
---   one report, such as `state=done`. The followers receive an event `state` after each change.
--- - `ID/marks` has the marked texts, with an empty line between them. A prefix such as `#120,#140 ` gives the position of a text that occurs more
---   than once.
--- - `ID/drawing` is the SVG with the marks that are drawn on a window and the comments (lib/drawing.tl). A write leaves the comments as they are. For a window `plan.md` it is the file `plan.md.marks.svg`, and a
---   change of either shows in the window.
--- - `page/comments` has the comments on all windows, as JSON ([`Comments.Open`] in lib/comments.tl).
--- - `ID/values` is a JSON object with the values of the forms in the body. A press on a button in the body has the same `values`.
--- - `ID/say` sends an event `line` to the program of the window, with the id of the sender in `from` and its name in `name`. An agent has no other id than that of its window. A sender that expects an answer adds a unique word as
---   `ask`. The program then writes the answer to its own `ID/answer` with the same `ask`, and the followers of the window receive an event `answer`.
---
--- In a rendered body, the view of the same name draws a code block `form`, `meter` or `chart` (lib/views.tl). A change in a form changes the text of
--- the body.
---
--- Two commands of `ctl` are the actions of a person:
--- - `press WORDS` is a press on words in the tag or on a button in the body. Every word between the name and the bar of a tag is a command. This
---   program handles the built-in commands. The program of the window receives any other command as an event `press` if it follows `event`. Otherwise
---   the shell runs it.
--- - `run LINE` is a typed line. `start LINE` runs a line in a window of its own, and `start-in N LINE` puts that window in column N, a number or an id. The shell runs a typed line, unless the program of the window wrote `input`: that program then receives an event `line`, and
---   is restarted for it if it has ended. When the shell runs another line in the window, it replaces that program.
---
--- A program that writes `console` takes the lines that the person types in the text itself (apps/Shell/main.tl). The output of the program goes in
--- before the text that the person types at the end. Enter there sends that line as an event `line` with `typed`, and it is then a part of the output.
--- Pasted lines are one such event. Enter in a line above sends that line too, without `typed`: it did not become a part of the output, so the program
--- shows it again. Such a program is restarted for a line, as one with `input` is, but `Send` gives it no texts.
---
--- A program that writes `compose` leaves the text of its window to the person, who writes there and sends it (apps/Say/main.tl). `Send` and `Now` are then
--- in the tag, and the text counts as Markdown. The line after the bar does not run. It is a link: the name or the id of the window that receives the
--- text. Such a program receives a press on another word of its tag, and is restarted for it if it has ended. `fixed LINES` gives a window the height
--- of that many lines, and the others in its column share the rest.

local Channel = require("cosmic.channel")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Able = require("lib.able")
local Acme = require("lib.acme")
local Complete = require("lib.complete")
local Cons = require("lib.cons")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Codec = require("cosmic.codec")
local Drawing = require("lib.drawing")
local Docs = require("lib.docs")
local Edit = require("lib.edit")
local Folder = require("lib.folder")
local Fragment = require("lib.fragment")
local Heard = require("lib.heard")
local Highlight = require("cosmic.highlight")
local Host = require("lib.host")
local Html = require("cosmic.html")
local Shown = require("lib.shown")
local State = require("lib.state")
local Speed = require("lib.speed")
local Units = require("lib.units")
local Updates = require("lib.updates")
local Fs = require("cosmic.fs")
local Json = require("cosmic.json")
local Ids = require("lib.ids")
local Kept = require("lib.kept")
local Kinds = require("lib.kinds")
local Line = require("lib.line")
local Lines = require("lib.lines")
local Marked = require("lib.marked")
local Net = require("cosmic.net")
local Own = require("lib.own")
local Palette = require("lib.palette")
local Past = require("lib.past")
local Settings = require("lib.settings")
local Sheet = require("lib.sheet")
local Signs = require("lib.signs")
local Theme = require("lib.theme")
local View = require("lib.view")
local Words = require("lib.words")
local Poll = require("cosmic.poll")
local Proc = require("cosmic.proc")
local Sections = require("lib.sections")
local Stream = require("cosmic.stream")
local String = require("cosmic.string")
local Time = require("cosmic.time")
local sys = require("cosmic.sys")

local HOME <const> = Env.get("HOME") or "/home"
--- The limits of this program, in one record because a Lua function can have only 200 locals.
local record Most
  --- The size in bytes of the program output that a window keeps, of a text that gets colors, and of the part of a text that is searched for names that
  --- a person can say.
  body: integer
  colors: integer
  said: integer
  --- The changes of a text that `Undo` can take back, and their size in bytes.
  steps: integer
  steps_bytes: integer
  --- The matches of a search that the page highlights.
  matches: integer
  --- The part of a long text that is rendered first.
  first: integer
  --- The height in pixels of a line of text, and of a tag of one line.
  line: number
  tag: number
end
local MOST <const>: Most = { line = 24.0, tag = 34.0, body = 1 << 20, colors = 400 << 10, said = 100 << 10, steps = 200, steps_bytes = 256 << 10, matches = 2000, first = 16 << 10 }

--- A connection that receives the events of one window or of all windows, and the window that its program runs in.
local record Watcher
  queue: Channel.Queue<string>
  asker: string
end

--- The result of a view for one block (lib/views.tl): the HTML with signs for places (lib/places.tl), the values of its buttons, and the parts of the text that the person can change.
local record Drawn
  html: string
  values: {string: Json.Value}
  fields: {{string: Json.Value}}
  --- The text that `fields` fits.
  text: string
end

--- The unit that a Shift-click extends.
local record Anchor
  unit: Units.Unit
  text: string
  count: integer
end

--- A column, or a window in a column.
local record Part
  id: string
  --- The name of a column, which a program gave it.
  mut name?: string
  mut tag: string
  --- The share of the space.
  mut size: number
  --- The commands that were last added to the tag.
  mut offered: string
  --- The commands in the tag that have nothing to do now, with a space between them.
  mut dim?: string
  --- Set only for a column.
  windows?: mut {Part}
  mut body: string
  mut rendered: boolean
  --- The texts that a program marked in the body.
  mut marks?: string
  --- The ranges of the marked texts that the host has, and the text that they are in.
  mut placed?: Marked.Placed
  --- Whether the program of the window receives typed lines, and the events that wait until it runs.
  mut input?: boolean
  mut waiting?: mut {string}
  --- The number of bytes of the body before the text that the person types for the program, if the program wrote `console`.
  mut console?: integer
  --- What was sent to the program of the window, if it reads the file `cons` (lib/acme.tl). `console` is then the output point.
  mut cons?: Cons
  --- Whether the text belongs to the person, though a program made the window: it wrote `compose`. `link` is the last line after the bar that named a
  --- window which takes text.
  mut compose?: boolean
  mut link?: string
  --- The number of lines that the window shows, if a program wrote `fixed`. It is not whole if the person has dragged the window to another size.
  mut fixed?: number
  --- Whether the output of a console ended with `\r`: what follows replaces its last line, as in a terminal.
  mut returned?: boolean
  --- The folder of the program, if the name of the window cannot show it: a name in a tag is one word.
  mut folder?: string
  --- What the page knows of the body.
  mut updates?: Updates.Updates
  --- The changes of the body, oldest first, and the changes that were undone.
  mut steps?: mut {Updates.Step}
  mut undone?: mut {Updates.Step}
  --- The name of the file whose text the body was last. The name in the tag can be another one, until `Get` or `Put`.
  mut holds?: string
  --- The line that was last run here, and the id of the window where it was run.
  mut ran?: string
  mut asker?: string
  --- The lines that ran from the bar of the tag. In a window of output, the oldest one is the line that made it.
  mut past?: Past.Lines
  --- The lines that ran in the text of a console.
  mut entered?: Past.Lines
  --- Whether `New` made the window without a file. Its tag can have the name of a folder, but it does not show that folder.
  mut blank?: boolean
  --- The order of the entries of a folder (lib/folder.tl).
  mut order?: string
  --- Whether the body has unsaved changes.
  mut changed: boolean
  mut running?: Child.Handle
  --- Whether the program started only now. The tag shows `Stop` after a short time, so that it does not flash for a program that ends at once.
  mut begins?: boolean
  --- Whether the body is still that of the program before. The first output of this one replaces it.
  mut old?: boolean
  --- The key that a program asks for here.
  mut asks?: Host.Ask
  --- The connections that follow `event`.
  followers: mut {Watcher}
  --- The window that shows the output of the last line run from here.
  mut output?: string
  --- The window that started this one, until this one has output and gets a place on the page.
  mut waits?: string
  --- The id of the column in which the window appears, if `win run --column` named one, or N if the column was not there yet.
  mut into?: string
  --- The time when the person ran the line, if the page must then show this window.
  mut goes?: integer
  --- The number of the person's acts (`going.acts`) at the line in a tag that opened this window.
  mut led?: integer
  --- When the person last did something here, as a number that grows.
  mut turn?: integer
  --- Whether the window has no place on the page, because its program works without a window or has not printed anything yet. The app List shows such
  --- windows.
  mut away?: boolean
  --- Whether the window is hidden only until its program has output.
  mut quiet?: boolean
  --- The units that `more` selected, smallest first, for `less`.
  mut grown?: {Units.Unit}
  --- The selection on the page, or the cursor, as the page sent it with the last action: JSON with `start`, `end` and `text`.
  mut selected?: {string: Json.Value}
  --- Whether a program waits for the host to say what is selected.
  mut choosing?: boolean
  --- The times of the comments on the window.
  mut said?: {string}
  --- What the words after the bar of the tag are for (lib/line.tl).
  mut line?: Line.Line
  --- The text that a click or `Look` last searched for, and the number of the match, such as `2 of 5`, while the person types there.
  mut sought?: string
  mut finds?: string
  --- The last text that the page got as an image, and the number of such texts.
  mut imaged?: string
  mut images?: integer
  --- The unit that a Shift-click extends: the first unit that a click or `more` selected, its text, and the number of clicks that select such a unit.
  mut anchor?: Anchor
  --- Whether the page needs the rendered text again, and the times in the text that the page has.
  mut stale?: boolean
  --- How many bytes of a long text that has just opened are rendered. The rest comes a moment later.
  mut reach?: integer
  mut times?: {string}
  --- The last result for each block, and whether some results are not ready yet.
  mut blocks?: {Drawn}
  mut recent?: mut {integer: Drawn}
  --- The last page of the rendered text, the text that it is of, and whether the host has it.
  mut page?: Shown.Page
  mut page_of?: string
  mut told?: boolean
  mut awaits?: boolean
  --- The Markdown at the right of the tag, as a program wrote it. It is not stored, because the program also ends when the page reloads.
  mut status?: string
  --- What the program reported about its work (lib/state.tl), and the start of a report that is not complete yet.
  mut records?: State.Records
  --- The starts of the works whose time a task keeps right in the tag.
  mut clocked?: mut {integer: boolean}
  mut rest?: string
  --- The microphone status, shown beside `status`.
  mut talks?: string
  --- Set while the microphone writes into this window: the button that also sends the words, or an empty string.
  mut listens?: string
  --- Whether the person ran a word here (lib/own.tl).
  mut word?: boolean
  --- The time when the person last typed a line in the text of this console.
  mut typed_at?: integer
  --- Whether the program handles `Stop` itself.
  mut stops?: boolean
  --- Whether the page has colors for the text, and whether new colors are being computed.
  mut colored?: boolean
  mut coloring?: boolean
  --- The language and the text of the colors that the page has. A change of the page's text removes it, because the page then moves the colors.
  mut tinted?: {string}
  --- The person's last position in the text: the selection and the visible part.
  mut where?: string
  --- The headings of the text, and which of their sections are collapsed. `outlined` is whether the page has any.
  mut sections?: Sections
  mut outlined?: boolean
  --- The marks that are drawn on the window.
  mut sheet?: Sheet.Sheet
end

local parts: mut {string: Part} = {}
local columns: mut {Part} = {}
local page_tag = "Back Newcol Tidy List Map Talk Draw | "
--- Speech in progress, and its destination: the body, or the line after the bar.
local record Saying
  window: Part
  in_body: boolean
  --- The text before the spoken words and the text after them.
  before: string
  after: string
  --- The original body, for `Undo`.
  was: string
  --- The last text that the speech produced. If the current text differs, a person or a program changed it, and the speech is discarded.
  mut now: string
  prose: boolean
  names: Heard.Names
end

--- What this program needs to continue, in one record because a Lua function can have only 200 locals.
local record Going
  --- Set when the state has changed since the last time it was stored.
  mut unkept: boolean
  --- Whether the last try to store the state failed.
  mut full: boolean
  --- Wakes the tasks that store the state and that look at the windows. Each change is told to the host, so `tell` calls this. Without a change,
  --- these tasks sleep: an idle machine must not use the processor.
  mut stir: function()
  --- Selects another occurrence of the selection.
  mut nearest: function(window: Part, back: boolean)
  --- What the words in the tag of a window are for, and the changes of it (lib/line.tl).
  mut typing: function(part: Part?): Line.Line
  mut mode: function(part: Part?, takes: boolean)
  mut asks: function(window: Part, comment: boolean, id?: string)
  mut unmode: function(window: Part, takes: boolean)
  mut typed: function(part: Part?)
  mut leaves: function(part: Part?)
  mut seeks: function(window: Part, how: string)
  mut found: function(window: Part, words: string, how?: string)
  --- Stores the state.
  mut keep: function()
  --- The windows as files (lib/acme.tl), and whether a program gives back an event, which then does what it does without that program.
  mut files?: Acme.Served
  mut returns: boolean
  --- Tells the readers of the file `log` what happened to a window.
  mut log: function(window: Part?, op: string, more?: {{Json.Value}})
  mut opens: function(line: string): boolean
  mut notes: function(window: Part, event: {string: Json.Value})
  --- The time when the person last ran a line.
  mut spoke?: integer
  --- The window that the last line of the shell started.
  mut begun: string
  --- Moves the cursor to a window that has its first output.
  mut leads: function(window: Part)
  --- The number of things that the person has done, and that number when they last ran a line in a tag.
  mut acts: integer
  mut asked: integer
  --- The lines that ran from the bar of the page's tag.
  mut past: Past.Lines
  --- Changes the tag of a part, or of the page.
  mut retag: function(part: Part?, tag: string)
  mut recall: function(part: Part?, how: string): (true) | (nil, Failure)
  --- Writes `text` in the place of what the person types in a console, with the cursor `after` bytes before its end.
  mut entry: function(part: Part, text: string, after: integer)
  --- Remembers that `line` ran from the tag of a part, or from the tag of the page.
  mut ran: function(part: Part?, line: string)
  --- The source when this program started.
  source: string
  --- The port at which programs call this one.
  mut port: integer
  --- The Markdown at the right of the page's tag.
  mut status: string
  --- Shows words of the host there for a moment, such as why a command does nothing in an app. Then the status returns.
  mut notice: function(text: string)
  --- The number of the last such words, and the words while they show.
  mut noticed: integer
  mut passing?: string
  --- The last shortcuts without an error, by key.
  mut shortcuts?: {string: string}
  --- The id of the window where the person last did something.
  mut recently: string
  --- Returns that window, or another one if it is gone.
  mut recent: function(): Part?
  --- Returns the window, the column or the page (nil) for a word that the person typed in the tag of `part`. A word for a column is for the column of
  --- a window, and a word for a window is for the last active one.
  mut target: function(part: Part?, word: Words.Word): Part?
  --- Sends the page the shortcuts, and the names of the words of which the person has an own version.
  mut keys: function()
  --- The last text of words.tl without an error.
  mut words: string
  --- The last theme without an error.
  mut theme?: Host.Theme
  --- Sends the theme that `text` sets, or the last one if `text` has an error. Returns the errors.
  mut dress: function(text: string): {string}
  --- The columns in view and their widths.
  view: View
  --- Returns the window of `column` where the person was last, or its first one.
  mut last_in: function(column: Part): Part?
  --- Gives the view the present columns and windows.
  mut follow: function()
  mut measured: function(column: Part): mut {Part}
  mut heights: function(column: Part): {string: number}
  --- `size` of `ctl`, and what `next` and `previous` do with the window.
  mut sized: function(window: Part, how?: string)
  mut raised: function(window: Part)
  mut put_at: function(column: Part, window: Part, at: integer)
  mut puts: function(all: mut {Part}, at: integer, one: Part)
  mut rank: function(all: mut {Part}, one: Part, at: integer)
  --- Moves a window to a place among the other windows of `column`.
  mut placed: function(window: Part, column: Part?, at: integer): (true) | (nil, Failure)
  --- Puts a window into `column` where the person dropped it, `y` points below the first window in view.
  mut dropped: function(window: Part, column: Part?, y: number): (true) | (nil, Failure)
  --- Gives the window before `window`, or the column before a column, the size `size`. Both keep their space.
  mut divided: function(part: Part, size: number): (true) | (nil, Failure)
  mut swaps: function(column: Part, n?: integer): (true) | (nil, Failure)
  mut layout: function(): {Host.Column}
  --- Sends the page the columns, their windows and the view. `id` is the part that an act was on, or that the next message goes to. With `stays`, the
  --- active window can be out of view.
  mut shows: function(id?: string, stays?: boolean)
  mut paged: function(window: Part, its: Shown.Page, more?: boolean)
  mut remarked: function(window: Part, again?: boolean)
  --- Makes `window` the active one here. `named` is the last window that this program made active and told the host.
  mut chooses: function(window: Part)
  mut named: string
  --- If the active window has left the view, makes another one active: `id` if that is a window, or in the first column in view the one where the person
  --- was last.
  mut meets: function(id?: string)
  --- Goes to the next window below or above in `column`, and brings it forward. If the active one is not there, it is the one where the person was last.
  mut scrolls: function(column: Part, by: integer)
  --- The number of jumps before the place where the person is now, and the way to another number.
  mut step: integer
  mut steps: function(by: integer): (true) | (nil, Failure)
  --- The commands that are not in the tag of the page because the host lacks them ([`Able.tag`]).
  mut lacking: {string}
  --- Tells the host what the numbers of the columns and the letters of the windows show, if that changed. `signed` is what it has.
  mut signs: function()
  mut signed: string
  --- Moves the view by `by` columns.
  mut turn: function(by: integer): (true) | (nil, Failure)
  --- Brings a column, or the column of a window, into view.
  mut bring: function(id: string)
  --- The speech in progress.
  mut saying?: Saying
  --- Returns true if a window with this name lists a folder (lib/folder.tl).
  --- Every open window with comments, as JSON ([`Comments.Open`] in lib/comments.tl).
  mut comments: function(): string
  --- Makes, changes or shows a comment.
  mut comment: function(part: Part?, rest: string, field?: boolean): (true) | (nil, Failure)
  --- Shows the comment at the cursor, or the next one.
  mut commented: function(window: Part): (true) | (nil, Failure)
  --- What Enter does in the text of a console, and what the keys `Run`, `Now` and `Comment` do.
  mut enters: function(window: Part)
  mut selects: function(window: Part, rest: string): (true) | (nil, Failure)
  --- The number of the last update of the text that the host had when it wrote the present lines of `ctl`.
  mut shown?: integer
  mut does: function(window: Part, key: string, what: {string: Json.Value}, does: function(part: Part?, line: string): (true) | (nil, Failure)): (true) | (nil, Failure)
  mut lists: function(name: string): boolean
  --- Tells the page the columns to show.
  mut strip: function()
  --- The id of the window whose program makes the present call, or "".
  mut asker: string
  --- Returns the column that a program or a person names by its number or its id.
  mut column: function(word: string): Part?
  --- The ids of the columns that `win run --column N` made, by N.
  mut fresh: mut {string: string}
  --- Applies the reports of a program to its window.
  mut reported: function(window: Part, reports: {string})
  --- Tells the page and the followers of a window that its state changed.
  mut stated: function(window: Part)
  --- The programs of the shell that run, by process id. A window can have none of them, or be gone.
  children: mut {integer: boolean}
  --- Whether the input has ended, so that this program ends too.
  mut over: boolean
  --- Returns the marks that are drawn on a window, as its file has them now.
  mut sheet: function(window: Part): Sheet.Sheet
  --- Returns the name of the file that a window holds, or its name if it holds none.
  mut held: function(window: Part): string
  --- Tells the page these marks and the tool. If the person is `done` with the drawing, tells the followers of the window too.
  mut drawn: function(window: Part, done: boolean)
  --- Takes new versions of files that came with the page: a JSON object with the text of each, by its name.
  mut came: function(text: string): (true) | (nil, Failure)
  --- The last answer of the host to `info`, or nil while it has not come.
  mut info?: string
  --- Prepares a window for the text of another file, `name`.
  mut holds: function(window: Part, name: string)
  --- The completion in progress in a tag, and the function that ends it. `complete` handles a line `complete` of `ctl`.
  mut completing?: Complete.Going
  mut completed: function()
  --- The list below `Go` or `Do` in a tag. `pick` handles its lines of `ctl`, and `picks` follows what the person types.
  mut picking?: Palette.Going
  mut pick: function(part: Part?, text: string): (true) | (nil, Failure)
  mut picks: function(part: Part?)
  mut picking_word: function(line: string): boolean
  --- What the words in the bar of the page are for.
  mut bar: Line.Line
  mut picked: function(id: string)
  mut choices: function(word: string, part?: Part): {Palette.Item}
  mut turns: integer
  --- Returns the commands that have nothing to do in a window now, with a space between them.
  mut none: function(window: Part): string
  mut complete: function(part: Part?, text: string): (true) | (nil, Failure)
  --- Gives the windows of a column with `fixed` their heights, and the others in view the rest. Returns whether a size changed.
  mut fixes: function(column: Part): boolean
  --- The height of a window that shows `lines` lines, and the number of lines in a height.
  mut lined: function(window: Part, lines: number): number
  mut lines_in: function(window: Part, height: number): number
  --- Returns the words after the bar of a window that name the receiver of its text, and that window if it takes text.
  mut linked: function(window: Part): (string, Part?)
  --- Shows the output of the program of a window. The text of a window with `compose` belongs to the person, so there it goes to `+Errors`.
  mut printed: function(window: Part, text: string)
  --- Remembers the receiver of a window with `compose`, before the words after the bar change.
  mut links: function(window: Part)
end
local going: Going = {
  remarked = function(_: Part, _?: boolean)
  end, paged = function(_: Part, _: Shown.Page, _?: boolean)
  end,
  recently = "", recent = function(): Part? return nil end, keys = function() end, target = function(part: Part?, _: Words.Word): Part?
    return part
  end,
  begun = "", acts = 0, asked = -1, past = Past.new(), typing = function(_: Part?): Line.Line
    return Line.new("")
  end, mode = function(_: Part?, _: boolean)
  end, asks = function(_: Part, _: boolean, _?: string) end,
  unmode = function(_: Part?, _: boolean) end, typed = function(_: Part?) end, leaves = function(_: Part?)
  end, seeks = function(_: Part, _: string)
  end, found = function(_: Part, _: string, _?: string) end, retag = function(_: Part?, _: string)
  end, entry = function(_: Part, _: string, _: integer)
  end, ran = function(_: Part?, _: string)
  end,
  recall = function(_: Part?, _: string): (true) | (nil, Failure) return true end,
  fresh = {}, asker = "", children = {}, over = false,
  returns = false, opens = function(_: string): boolean return true end, notes = function(_: Part, _: {string: Json.Value})
  end, log = function(_: Part?, _: string, _?: {{Json.Value}})
  end,
  unkept = false, full = false, stir = function() end, source = Own.source("windows"), port = 0, status = "", notice = function(_: string)
  end, noticed = 0, words = "", view = View.new(2), layout = function(): {Host.Column}
    return {}
  end, shows = function() end, lacking = {}, signs = function() end, signed = "", bring = function(_: string)
  end, turn = function(_: integer): (true) | (nil, Failure) return true end, last_in = function(_: Part): Part?
    return nil
  end, follow = function() end, measured = function(_: Part): mut {Part} return {} end, heights = function(_: Part): {string: number}
    return {}
  end, sized = function(_: Part, _?: string)
  end, raised = function(_: Part)
  end, put_at = function(_: Part, _: Part, _: integer)
  end,
  puts = function(_: mut {Part}, _: integer, _: Part)
  end,
  rank = function(_: mut {Part}, _: Part, _: integer)
  end, placed = function(_: Part, _: Part?, _: integer): (true) | (nil, Failure) return true end,
  dropped = function(_: Part, _: Part?, _: number): (true) | (nil, Failure) return true end, divided = function(_: Part, _: number): (true) | (nil, Failure)
    return true
  end,
  swaps = function(_: Part, _n?: integer): (true) | (nil, Failure) return true end,
  dress = function(_: string): {string} return {} end, keep = function() end, lists = function(_: string): boolean
    return false
  end, strip = function() end, reported = function(_: Part, _: {string})
  end, stated = function(_: Part)
  end,
  came = function(_: string): (true) | (nil, Failure) return true end, sheet = function(window: Part): Sheet.Sheet
    return window.sheet!
  end, held = function(_: Part): string return "" end, drawn = function(_: Part, _: boolean)
  end, holds = function(_: Part, _: string)
  end,
  comments = function(): string return "" end, comment = function(_: Part?, _: string, _?: boolean): (true) | (nil, Failure)
    return true
  end,
  commented = function(_: Part): (true) | (nil, Failure) return true end, selects = function(_: Part, _: string): (true) | (nil, Failure)
    return true
  end, enters = function(_: Part)
  end,
  does = function(_: Part, _: string, _: {string: Json.Value}, _: function(part: Part?, line: string): (true) | (nil, Failure)): (true) | (nil, Failure)
    return true
  end,
  completed = function() end, nearest = function(_: Part, _: boolean) end, column = function(_: string): Part?
    return nil
  end,
  turns = 0, named = "", step = 0, steps = function(_: integer): (true) | (nil, Failure)
    return true
  end, chooses = function(_: Part)
  end, meets = function(_?: string) end, scrolls = function(_: Part, _: integer) end,
  picked = function(_: string) end, choices = function(_: string, _?: Part): {Palette.Item}
    return {}
  end, bar = Line.new(""), picking_word = function(_: string): boolean
    return false
  end, picks = function(_: Part?)
  end, pick = function(_: Part?, _: string): (true) | (nil, Failure) return true end,
  none = function(_: Part): string return "" end,
  leads = function(_: Part) end,
  complete = function(_: Part?, _: string): (true) | (nil, Failure) return true end, fixes = function(_: Part): boolean
    return false
  end,
  lined = function(_: Part, lines: number): number return lines end, lines_in = function(_: Part, height: number): number
    return height
  end,
  linked = function(_: Part): (string, Part?) return "", nil end, links = function(_: Part) end, printed = function(_: Part, _: string)
  end,
}

local function tell(what: Host.Message)
  -- The page can have closed its windows already, and a message would show them again.
  if going.over then return end
  -- The page gets the columns with this part in view first.
  if what.id ~= nil and (what.kind == "focus" or what.kind == "came" or (what.kind == "show" and what.jump == true) or (what.kind == "place" and what.how ~= "before")) then
    going.bring(what.id!)
    local part = parts[what.id!]
    if what.kind ~= "came" and part ~= nil then going.chooses(part) end
  end
  assert(Fs.stdout:write(assert(Json.encode_any(what)) .. "\n"))
  going.stir()
  if what.kind == "came" then going.meets(what.id) end
  if what.kind == "layout" or what.kind == "status" or what.kind == "words" then going.signs() end
end

local function changed(what: Host.Message)
  going.unkept = true
  tell(what)
end

--- Whether the page requested the current action. The cursor moves to a new window only in that case.
local by_person = false

local function focus(window: Part)
  if by_person then tell({ kind = "focus", id = window.id }) end
end

--- Returns the text of a tag before the bar, and the text after it.
local function halves(tag: string): string, string
  local left, right = tag:match("^([^|]*)|(.*)$")
  if left == nil or right == nil then return tag, " " end
  return left, right
end

--- Returns the line after the bar of a tag.
local function after_bar(part: Part): string
  local _, right = halves(part.tag)
  return String.trim(right)
end

local WORDS <const>: {string: boolean} = { Edit = true, View = true, Get = true, Put = true, Stop = true, Del = true, New = true, Sort = true, Delcol = true, Newcol = true, Undo = true, Redo = true, Send = true, Now = true, Tidy = true, Map = true, Talk = true, Look = true, Draw = true }

--- Returns the name of a window: the first word of its tag, unless that word is a command.
local function name_of(part: Part): string
  local word = halves(part.tag):match("^%s*(%S+)") or ""
  return if WORDS[word] == true then "" else word end
end

--- Returns true if the window shows the output of a line and not a file.
local function prints(window: Part): boolean
  return name_of(window):match("^%+") ~= nil or name_of(window):match("/%+[^/]*$") ~= nil
end

--- Returns the index of a word in `words`, or nil.
local function index_of(words: {string}, word: string): integer?
  for i, one in ipairs(words) do
    if one == word then return i end
  end
  return nil
end

--- The commands that this program adds to a tag, in their order.
local OFFERED <const>: {string} = { "Edit", "View", "Get", "Del", "Send", "Now", "Undo", "Redo", "Put", "Stop" }

--- A command in a tag, with its first and last byte.
local record Command
  from: integer
  last: integer
  word: string
end

--- Returns the commands in `tag`: all words before the bar, except the name of a window.
local function commands(tag: string, window: boolean): {Command}
  local out: mut {Command} = {}
  local left = halves(tag)
  for from, word in left:gmatch("()(%S+)") do
    if window and from == (left:find("%S") or 0) and WORDS[word] ~= true then continue end
    out[#out + 1] = { from = from, last = from + #word - 1, word = word }
  end
  return out
end

going.none = function(window: Part): string
  local out: mut {string} = {}
  local draws = window.sheet ~= nil and window.sheet!.tool ~= nil
  if (if draws then #window.sheet!.past else #(window.steps or {}) end) == 0 then
    out[#out + 1] = "Undo"
  end
  if (if draws then #window.sheet!.undone else #(window.undone or {}) end) == 0 then
    out[#out + 1] = "Redo"
  end
  local name = name_of(window)
  if not window.changed and not prints(window) and (window.holds == name or name == "" or going.lists(name)) then
    out[#out + 1] = "Put"
  end
  if window.running == nil then out[#out + 1] = "Stop" end
  return table.concat(out, " ")
end

--- Tells the page which words of a tag are commands, which of them have nothing to do now, and the name of the window.
local function worded(id: string, tag: string, window?: Part)
  local all, dim: mut {{integer}}, mut {{integer}} = {}, {}
  if window ~= nil then window.dim = going.none(window) end
  local none = String.split(if window ~= nil then window.dim or "" else "" end, " ")
  for _, one in ipairs(commands(tag, window ~= nil)) do
    local range = Json.array({ Lines.units(tag, one.from - 1), Lines.units(tag, one.last) })
    all[#all + 1] = range
    if index_of(none, one.word) ~= nil then dim[#dim + 1] = range end
  end
  local first = tag:match("^%s*([^%s|]+)") or ""
  tell({ kind = "words", id = id, name = if WORDS[first] == true then "" else first end, ranges = Json.array(all), dim = Json.array(dim), prints = window ~= nil and prints(window) })
end

local function tagged(part: Part)
  changed({ kind = "tag", id = part.id, text = part.tag })
  -- A completion ends when something else changes the tag.
  if going.completing ~= nil and going.completing!.id == part.id and not going.completing!.body and going.completing!.tag ~= part.tag then
    going.completed()
  end
  worded(part.id, part.tag, if part.windows == nil then part else nil end)
end

--- Returns true if the text belongs to no file and no program, as in +Plan, or if the program leaves it to the person. The person can then write and
--- send it.
local function is_free(window: Part): boolean
  return window.windows == nil and prints(window) and (window.ran == nil or window.compose == true)
end

--- The names of the available views.
local views: mut {string: boolean} = {}
--- How to show each kind of file (~/kinds.tl).
local kinds: {Kinds.Kind} = {}

--- Returns the path of the file `name`, relative to the folder of the file `beside`.
local function place(name: string, beside?: string): string
  if String.starts_with(name, "/") then return name end
  if name == "~" or String.starts_with(name, "~/") then return HOME .. name:sub(2) end
  local folder = if beside == nil or beside == "" then HOME
    elseif String.ends_with(beside, "/") then place(beside) else Fs.dirname(place(beside)) end
  return (folder:gsub("/$", "")) .. "/" .. (name:gsub("^%./", ""))
end

going.lists = function(name: string): boolean
  return name ~= "" and Folder.is(place(name))
end

--- Returns how to show the file `name`: `markdown`, `image`, the name of a view, or "" for its source.
local function kind_of(name: string): string
  if going.lists(name) then return "markdown" end
  local how = Kinds.of(kinds, name)
  return if how == "markdown" or how == "image" or views[how] == true then how else "" end
end

--- Returns true if the window shows an image whose file is not text. The body is then Markdown that shows the image, and not the file.
local function is_picture(window: Part): boolean
  return kind_of(name_of(window)) == "image" and String.starts_with(window.body, "![")
end

--- Updates the commands in the tag of a window to those that apply now. Other words stay. A command that someone removed is added again only after it
--- has stopped applying in between.
local function offer(window: Part)
  --- Returns the place of a command among the others, or nil for another word. Those for a drawing are last.
  local function order_of(word: string): integer?
    local tool = index_of(Sheet.COMMANDS, word)
    return if tool ~= nil then #OFFERED + tool else index_of(OFFERED, word) end
  end
  local out: mut {string} = {}
  local draws = window.sheet ~= nil and window.sheet!.tool ~= nil
  if is_free(window) or (not prints(window) and kind_of(name_of(window)) ~= "" and not going.lists(name_of(window)) and not is_picture(window)) then
    out[#out + 1] = if window.rendered then "Edit" else "View" end
  end
  if not prints(window) then
    out[#out + 1] = "Get"
  end
  out[#out + 1] = "Del"
  if is_free(window) then
    out[#out + 1] = "Send"
    out[#out + 1] = "Now"
  elseif window.cons ~= nil and window.cons!.hold then
    out[#out + 1] = "Send"
  end
  -- Where the person can type, `Undo`, `Redo` and `Put` are always there, so that the tag does not move at each key.
  -- During a drawing, `Undo` and `Redo` are about the marks.
  if draws or not window.rendered or #(window.steps or {}) > 0 then out[#out + 1] = "Undo" end
  if draws or not window.rendered or #(window.undone or {}) > 0 then out[#out + 1] = "Redo" end
  if (not window.rendered or window.changed) and not prints(window) then out[#out + 1] = "Put" end
  -- In a window for a text to an agent, `Stop` would look like one for the agent.
  if window.running ~= nil and window.begins ~= true and window.compose ~= true then
    out[#out + 1] = "Stop"
  end
  if draws then
    for _, word in ipairs(Sheet.COMMANDS) do
      out[#out + 1] = word
    end
  end
  local was = String.split(window.dim or "", " ")
  if window.dim ~= going.none(window) then worded(window.id, window.tag, window) end
  local dim = String.split(window.dim or "", " ")
  local now, lit = table.concat(out, " "), false
  local before: mut {string} = {}
  for _, word in ipairs(String.split(window.offered, " ")) do
    -- A command that has something to do again counts as a new one, so that it comes back if someone removed it.
    if index_of(was, word) ~= nil and index_of(dim, word) == nil then
      lit = true
    else
      before[#before + 1] = word
    end
  end
  if now == window.offered and not lit then return end
  window.offered = now
  local left, right = halves(window.tag)
  local words: mut {string} = {}
  for word in left:gmatch("%S+") do
    -- `Hide` is no longer added, so remove it from stored tags. A tool such as `Text` can also be a word of a program.
    if (index_of(OFFERED, word) == nil and ((word ~= "Hide" and index_of(Sheet.COMMANDS, word) == nil) or index_of(before, word) == nil)) or index_of(out, word) ~= nil then
      words[#words + 1] = word
    end
  end
  for _, word in ipairs(out) do
    if index_of(before, word) == nil and index_of(words, word) == nil then
      -- Insert the command after those that precede it in OFFERED, or directly after the name.
      local after = if name_of(window) == "" then 0 else 1 end
      for i, one in ipairs(words) do
        local order = order_of(one)
        if order ~= nil and order < assert(order_of(word)) then after = i end
      end
      table.insert(words, after + 1, word)
    end
  end
  local tag = table.concat(words, " ") .. " |" .. right
  if tag == window.tag then return end
  window.tag = tag
  tagged(window)
end

local function state(window: Part): Host.State
  return { rendered = window.rendered, running = window.running ~= nil, changed = window.changed, input = window.input == true, free = is_free(window), fits = window.ran ~= nil and window.input ~= true and window.console == nil and window.compose ~= true and window.fixed == nil, console = window.console ~= nil and not (window.cons ~= nil and window.cons!.hold), asks = window.asks, markdown = is_free(window) or kind_of(name_of(window)) == "markdown" }
end

--- The collapsed sections of the windows (lib/sections.tl).
local record Outline
end

--- Returns the headings of a Markdown window.
function Outline.of(window: Part): Sections
  local its = window.sections or Sections.new(window.body, {})
  window.sections = its
  its:follow(window.body)
  return its
end

--- Returns whether the page shows the headings of a window.
function Outline.shows(window: Part): boolean
  return window.windows == nil and (kind_of(name_of(window)) == "markdown" or is_free(window) or (window.rendered and prints(window)))
end

--- Sends the page the headings of a window.
function Outline.sent(window: Part)
  local shows = Outline.shows(window)
  local all: {Host.Section} = {}
  if shows and #window.body <= MOST.colors then all = Outline.of(window):for_page() end
  if #all == 0 and window.outlined ~= true then return end
  window.outlined = #all > 0
  tell({ kind = "sections", id = window.id, sections = Json.array(all), units = Lines.units(window.body, #window.body) })
end

--- Opens the sections that hide the place after `bytes` bytes of a window.
function Outline.open(window: Part, bytes: integer)
  if window.sections ~= nil and Outline.of(window):open(bytes) then
    going.unkept = true
    Outline.sent(window)
  end
end

--- Sends the page the syntax colors of a source text, if its name implies a known language. The colors follow after a short delay, so that several
--- quick changes are colored once. Each position is relative to the previous one, in UTF-16 units. `units` is the length of the text, by which the
--- page recognizes outdated colors.
local function colored(window: Part)
  if window.windows ~= nil or window.coloring == true then return end
  window.coloring = true
  Poll.spawn(function()
    local _, _ = Clock.sleep(Clock.ms(8))
    window.coloring = nil
    local language: Highlight.Language? = if window.compose == true then "markdown" else Highlight.language(name_of(window)) end
    local text = window.body
    if window.rendered or parts[window.id] ~= window then return end
    Outline.sent(window)
    -- A larger text gets no colors.
    if language == nil or #text > MOST.colors then
      if window.colored == true then tell({ kind = "colors", id = window.id }) end
      window.colored, window.tinted = nil, nil
      return
    end
    -- The host keeps the colors while it shows the rendered text.
    local tinted = window.tinted
    if tinted ~= nil and tinted[1] == language and tinted[2] == text then return end
    local _ <close> = Speed.span("color")
    local at: mut {string: mut {integer}} = {}
    local last: mut {string: integer} = {}
    local plain, byte, unit = text:find("[\128-\255]") == nil, 1, 0
    for _, span in ipairs(Highlight.spans(text, language)) do
      local size = span.length
      if plain then
        unit = span.offset - 1
      else
        local gap, own_text = text:sub(byte, span.offset - 1), text:sub(span.offset, span.offset + span.length - 1)
        unit, size = unit + Lines.units(gap, #gap), Lines.units(own_text, #own_text)
      end
      local all = at[span.kind] or {}
      at[span.kind] = all
      all[#all + 1] = unit - (last[span.kind] or 0)
      all[#all + 1] = size
      last[span.kind] = unit
      byte, unit = span.offset + span.length, unit + size
    end
    local out: mut {string: {integer}} = {}
    for kind, all in pairs(at) do
      out[kind] = Json.array(all)
    end
    window.colored, window.tinted = true, { language, text }
    tell({ kind = "colors", id = window.id, colors = out, units = Lines.units(text, #text) })
  end)
end

--- The results of the views, by time zone, view and text: a chart shows times too.
local drawings: mut {string: Drawn} = {}
local made_count = 0
--- The blocks that still need a view, by window and position. A newer text replaces an older one.
local record Wanted
  window: string
  at: integer
  name: string
  text: string
end
local asked_for: mut {string: Wanted} = {}
local calls: Channel.Queue<true>? = nil

--- Returns the result of the view `name` for `text`, the block number `at` of the window. If the result is not ready, returns the last one, unless it
--- contains an input that the person can type in.
local function block_of(window: Part, at: integer, name: string, text: string): Drawn?
  local known = drawings[Shown.zone.name .. "\n" .. name .. "\n" .. text]
  if known ~= nil then return known end
  asked_for[window.id .. " " .. tostring(at)] = { window = window.id, at = at, name = name, text = text }
  if calls ~= nil then local _, _ = calls!:try_send(true) end
  local before = (window.recent or {})[at]
  return if before ~= nil and #before.fields == 0 then before else nil end
end

--- Sends the host what changed in the rendered text of the window since the last time. With `more`, the rest of the text comes later.
going.paged = function(window: Part, its: Shown.Page, more?: boolean)
  local change = Shown.change(its, if window.told == true then window.page else nil end)
  window.page, window.page_of, window.told = its, if more ~= true then window.body else nil end, true
  if change ~= nil then
    tell({ kind = "html", id = window.id, from = change.from, gone = change.gone, ahead = change.ahead, blocks = change.blocks })
  end
  going.remarked(window)
end

--- Sends the page the rendered text, or the syntax colors of a source text. With `reach`, sends only about that many bytes of the text now, and the
--- rest in larger steps, so that the start of a long text shows at once.
local function drawn(window: Part, reach?: integer)
  window.stale, window.reach = nil, nil
  if not window.rendered then
    window.awaits = false
    going.remarked(window)
    colored(window)
    return
  end
  local _ <close> = Speed.span("render")
  local kind = if prints(window) then "markdown" else kind_of(name_of(window)) end
  if kind == "image" and not is_picture(window) then
    -- The image is the text of the window, which can have unsaved changes.
    if window.imaged ~= window.body then
      window.imaged, window.images = window.body, (window.images or 0) + 1
    end
    window.awaits, window.blocks, window.times = false, nil, nil
    return going.paged(window, Shown.entire('<p><img data-file="' .. window.id .. '/body.svg" data-stamp="' .. tostring(window.images) .. '" alt="' .. Html.raw(Html.escape(name_of(window))) .. '"></p>', window.body))
  end
  if views[kind] == true then
    local one = block_of(window, 1, kind, window.body)
    window.awaits = one == nil
    if one == nil then return end
    window.blocks, window.times = { one }, nil
    return going.paged(window, Shown.entire('<form class="block" data-block="1" data-view="' .. kind .. '">' .. one.html .. "</form>", window.body))
  end
  local blocks: mut {Drawn} = {}
  local at, missing = 0, false
  local first = State.first(window.records or {})
  local whole = if first ~= nil and first.state == "working" then Shown.settled(window.body) else window.body end
  local start = if reach ~= nil and #whole > reach then whole:sub(1, reach):match("^.*\n\n") else nil end
  -- A view gets no part of its block.
  if start ~= nil then
    local _, fences = start:gsub("\n```", "")
    if fences % 2 == 1 then start = start:match("^(.*\n)```") end
  end
  if start ~= nil then whole = start end
  local its = Shown.page(whole, { views = views, view = function(name: string, text: string): string
    at = at + 1
    local one = block_of(window, at, name, text)
    if one == nil then
      missing = true
      return ""
    end
    blocks[#blocks + 1] = one
    return '<form class="block" data-block="' .. tostring(at) .. '" data-view="' .. name .. '">' .. one.html .. "</form>"
  end, image = function(address: string): Shown.Image?
    local path = place(address:gsub("%%(%x%x)", function(hex: string): string
      return string.char(tonumber(hex, 16) or 0)
    end), name_of(window))
    if kind_of(path) ~= "image" then return nil end
    local there = Fs.stat(path)
    if there == nil then return nil end
    return { path = path, stamp = tostring(there.mtime_ns) }
  end }, window.page)
  -- The page keeps the old text until all blocks are ready, which prevents a flash.
  window.awaits = missing
  if missing then return end
  window.blocks = blocks
  window.times = its.times
  Outline.sent(window)
  if start == nil or reach == nil then return going.paged(window, its) end
  going.paged(window, its, true)
  -- What reads the values of the forms waits for the whole text.
  window.stale, window.reach, window.awaits = true, reach, true
  Poll.spawn(function()
    -- The page shows this part first.
    if Clock.sleep(Clock.ms(1)) ~= nil and window.reach == reach then drawn(window, reach * 4) end
  end)
end
--- Sends the page the rendered text, unless the page already has it. With `later`, marks the text as changed and sends it a moment later.
local function caught_up(window: Part, later?: boolean)
  if later == true then window.tinted = nil end
  if later ~= true then
    if window.stale == true then drawn(window) end
  elseif window.stale ~= true then
    window.stale = true
    Poll.spawn(function()
      if Clock.sleep(Clock.ms(30)) ~= nil and window.stale == true then drawn(window) end
    end)
  end
end

--- Tells the page the text of the times in the windows, or only of the time `one`.
local function told_times(one?: string)
  local out: mut {string: string} = {}
  for _, window in pairs(parts) do
    for _, time in ipairs(window.times or {}) do
      if not window.rendered then break end
      if one == nil or one == time then out[time] = Shown.short(time) end
    end
    for _, time in ipairs(window.said or {}) do
      if one == nil or one == time then out[time] = Shown.short(time) end
    end
  end
  if next(out) ~= nil then tell({ kind = "times", times = out }) end
end

--- Tells the page the status at the right of a window's tag.
local function told_status(window: Part)
  local status, talks = window.finds or window.status or "", window.talks or ""
  -- During speech, there is space only for its buttons.
  local sends = window.listens
  if sends ~= nil then
    status = ""
    if talks ~= Heard.STATES["writing"] then
      talks = String.trim(talks .. " [■](!Talk \"Stop\") " .. sends)
    end
  end
  local first = State.first(window.records or {})
  -- While a word is completed, the matches have the whole place.
  if going.completing ~= nil and going.completing!.id == window.id then
    tell({ kind = "status", id = window.id, html = Complete.list(going.completing!), work = if first ~= nil then first.state else "" end, says = "", listens = false })
    return
  end
  local worked = if first ~= nil and sends == nil then State.worked(first, Clock.now_ns()) else nil end
  local right: mut {string} = {}
  for _, one in ipairs({ status, talks, worked or "" }) do
    if one ~= "" then right[#right + 1] = one end
  end
  tell({ kind = "status", id = window.id, html = Shown.line(table.concat(right, " · ")), work = if first ~= nil then first.state else "" end, says = if first ~= nil and sends == nil then State.told(first) else "" end, listens = sends ~= nil })
end

--- Tells the page the state of a window if that state changed.
local function stated(window: Part)
  changed({ kind = "state", id = window.id, state = state(window) })
  drawn(window, window.reach)
  offer(window)
end

--- Records that the body changes to `body`. Continuous typing by the person counts as one change until the end of a line.
local function remember(window: Part, body: string, person: boolean)
  local its = Updates.difference(window.body, body)
  local at, was, now = its.at, its.was, its.now
  if was == now then return end
  local steps = window.steps or {}
  window.steps, window.undone = steps, nil
  local time = if person then Clock.monotonic_ns() else 0 end
  local last = steps[#steps]
  local before, joined = window.body, false
  if last ~= nil and person and last.typed > 0 and time - last.typed < Clock.seconds(1) and last.now:sub(-1) ~= "\n" then
    local past = last.at + #last.now
    -- A letter next to an equal letter can count as inserted on either side of it.
    joined = at <= past + 1 and at + #was >= last.at - 1
    if joined then before = before:sub(1, last.at - 1) .. last.was .. before:sub(past) end
  end
  if joined then
    table.remove(steps)
    its = Updates.difference(before, body)
    at, was, now = its.at, its.was, its.now
  end
  if was ~= now then steps[#steps + 1] = { at = at, was = was, now = now, typed = time } end
  local bytes = 0
  for _, one in ipairs(steps) do
    bytes = bytes + #one.was + #one.now
  end
  while #steps > 1 and (#steps > MOST.steps or bytes > MOST.steps_bytes) do
    local first = table.remove(steps, 1)!
    bytes = bytes - #first.was - #first.now
  end
end

--- Sends the page the body of a window, or only `more`, the text that is new at its end. `anew` says that it is the output of another run.
local function sent_body(window: Part, more?: string, anew?: boolean)
  local updates = window.updates or Updates.new()
  window.updates, window.tinted = updates, nil
  if more ~= nil then
    updates:took(window.body, { at = #window.body - #more + 1, was = "", now = more })
  end
  tell({ kind = if more ~= nil then "more" else "body" end, id = window.id, text = more or window.body, n = updates:sent(window.body), anew = anew })
  if window.sheet ~= nil then window.sheet!:follow(window.body) end
  if window.sections ~= nil then window.sections!:follow(window.body) end
  -- The page of a rendered text comes later, and then its marks.
  if not window.rendered then going.remarked(window) end
end

--- A window whose program takes the lines that the person types in the text.
local record Console
end

--- Returns the start of the typed text of a console after its body changes to `body`.
function Console.start(window: Part, body: string): integer
  local its = Updates.difference(window.body, body)
  return Cons.after(assert(window.console), its.at, #its.was, #its.now)
end

--- Moves the start of the typed text of a console, before its body changes to `body`.
function Console.moved(window: Part, body: string)
  if window.console == nil then return end
  if window.cons ~= nil then
    local its = Updates.difference(window.body, body)
    window.console = Console.start(window, body)
    window.cons!:moved(its.at, #its.was, #its.now)
    return
  end
  -- A line that ended was typed or printed before, also if `Undo` returns it.
  window.console = math.max(Console.start(window, body), #(body:match("^.*\n") or ""))
end

local function set_body(window: Part, body: string, anew?: boolean, reach?: integer)
  -- The field of the page has no other line breaks, and its text must be that of the console.
  if window.console ~= nil then body = body:gsub("\r\n?", "\n") end
  Console.moved(window, body)
  window.body, window.old, going.unkept = body, nil, true
  sent_body(window, nil, anew)
  drawn(window, reach)
  -- As in a tag, a completion ends when something else changes the line.
  local its = going.completing
  if its ~= nil and its.id == window.id and its.body and body:sub((window.console or #body) + 1) ~= its.tag then
    going.completed()
  end
end

--- Changes the text of a console: `now` replaces `was` at the byte `at`. `sent` is whether it is a text for the program, and not one from it. The page
--- does not get the change yet.
function Console.puts(window: Part, at: integer, was: string, now: string, sent?: boolean)
  if was == now then return end
  local its: Updates.Change = { at = at, was = was, now = now }
  window.body = window.body:sub(1, at - 1) .. now .. window.body:sub(at + #was)
  if sent ~= true then
    window.console = assert(window.console) + #now - #was
    if window.cons ~= nil then
      for _, one in ipairs(window.cons!.sent) do
        one.at = one.at + #now - #was
      end
    end
  end
  assert(window.updates):took(window.body, its)
  if not (Updates.shifted(window.steps or {}, its, false) and Updates.shifted(window.undone or {}, its, true)) then
    window.steps, window.undone = nil, nil
    offer(window)
  end
  going.unkept = true
end

--- Adds output to a console, before the text that the person types.
function Console.adds(window: Part, said: string)
  local start, updates = assert(window.console), window.updates or Updates.new()
  window.updates = updates
  said = (if window.returned == true then "\r" else "" end) .. said
  -- A `\r` at the end can be the first half of a line break.
  window.returned = String.ends_with(said, "\r")
  said = said:gsub("\r+$", ""):gsub("\r+\n", "\n")
  -- The command `clear` prints this.
  local cleared = said:match("^.*\27%[2J(.*)$")
  said = cleared or said
  -- The first byte that goes, and the number of bytes from there.
  local from, count = 1, if cleared ~= nil then start else 0 end
  if cleared == nil and said:find("^[^\n]*\r") ~= nil then
    from = #(window.body:sub(1, start):match("^.*\n") or "") + 1
    count = start - from + 1
  end
  said = said:gsub("[^\n]*\r", "")
  if #said > MOST.body // 2 then said = String.as_utf8(said:sub(-MOST.body // 2)) end
  Console.puts(window, from, window.body:sub(from, from + count - 1), "")
  start = assert(window.console)
  if start + #said > MOST.body then
    local kept = window.body:sub(1, start):sub(-MOST.body // 2):gsub("^[\x80-\xBF]+", "")
    Console.puts(window, 1, window.body:sub(1, start - #kept), "")
    start = assert(window.console)
    count = 1
  end
  Console.puts(window, start + 1, "", said)
  if count > 0 or assert(window.console) < #window.body then
    sent_body(window)
  elseif said ~= "" then
    sent_body(window, said)
  end
end

--- Returns what was sent to the program of a window. If no program reads there yet, the window becomes a console, with the output point at the end of
--- its text.
function Console.of(window: Part): Cons
  if window.cons == nil then
    local file = window.running == nil and Fs.basename(window.holds or "+"):sub(1, 1) ~= "+"
    window.cons, window.console = Cons.new(file, window.rendered), #window.body
    window.updates = window.updates or Updates.new()
    window.old, window.rendered = nil, false
    stated(window)
    offer(window)
  end
  return window.cons!
end

--- Makes a window that shows a file that again, if no program uses its console now.
function Console.rests(window: Part, cons: Cons)
  if cons.readers > 0 or cons.hold or not cons.guest or window.cons ~= cons then return end
  window.cons, window.console, window.rendered = nil, nil, cons.rendered
  cons:close()
  stated(window)
  offer(window)
  sent_body(window)
end

--- Returns why a window has no file `cons`: its program reads its lines from the port, until step 3.
function Console.taken(window: Part): Failure?
  if window.console == nil or window.cons ~= nil then return nil end
  return Failure.new("the program of this window does not read cons. Append a line to body, and the program gets it")
end

--- Ends the console of a program that reads `cons`, whose window is a plain text again.
function Console.ends(window: Part)
  local cons = window.cons
  if cons == nil then return end
  window.cons, window.console = nil, nil
  cons:close()
end

--- Sends a text to the program that reads `cons`. It goes in before the draft of the person.
function Console.sends(window: Part, text: string)
  if text == "" then return end
  local cons, said = assert(window.cons), String.as_utf8(text):gsub("\r\n?", "\n")
  -- The answer, and the next text, start on a line of their own.
  if not String.ends_with(said, "\n") then said = said .. "\n" end
  local at = cons:draft(assert(window.console))
  Console.puts(window, at + 1, "", said, true)
  cons:send(at + #said, cons.hold)
  if at + #said == #window.body then sent_body(window, said) else sent_body(window) end
end

--- Sends the host the ranges of the texts that a program marked, and of the words with open comments, after a change of the text or of them.
going.remarked = function(window: Part, again?: boolean)
  -- While the page of the new text is not ready, its marks are not either.
  if window.rendered and (window.page == nil or window.page_of ~= window.body) then return end
  local comments: mut {Marked.Range} = {}
  local none: {Drawing.Mark} = {}
  for _, one in ipairs(if window.sheet ~= nil then window.sheet!.marks else none end) do
    if one.kind == "comment" and one.closed ~= true and one.on.past > one.on.from then
      comments[#comments + 1] = { from = one.on.from, past = one.on.past }
    end
  end
  local marks, old = window.marks or "", window.placed
  if marks == "" and #comments == 0 and again ~= true and (old == nil or #old.its == 0) then
    return
  end
  local its = Marked.places(marks, comments, window.body, if window.rendered then window.page!.read else nil end)
  local same = old ~= nil and old.body == window.body and #old.its == #its
  if old ~= nil and same then
    for n, one in ipairs(its) do
      same = same and old.its[n]!.from == one.from and old.its[n]!.to == one.to
    end
  end
  if same and again ~= true then return end
  -- A host loses a mark whose words it saw change, so it gets them again after each change.
  window.placed = { body = window.body, its = its }
  changed({ kind = "marks", id = window.id, marked = Json.array(its), units = Lines.units(window.body, #window.body) })
end

local function add_output(window: Part, text: string)
  if window.old == true then
    set_body(window, String.as_utf8(text), true)
    return
  end
  local first = window.body == ""
  local said = String.as_utf8(text)
  if window.console ~= nil then
    Console.adds(window, said)
    return
  end
  -- The person can undo what a program adds to their own text.
  if window.compose == true and #window.body + #said <= MOST.body then
    remember(window, window.body .. said, false)
  end
  if #window.body + #said > MOST.body then
    set_body(window, String.as_utf8((window.body .. said):sub(-MOST.body // 2)))
  else
    window.body = window.body .. said
    going.unkept = true
    sent_body(window, said)
    -- Fast output is drawn only a few times each second.
    if window.compose == true then
      drawn(window)
      colored(window)
      offer(window)
    elseif first then
      drawn(window)
    elseif window.rendered then
      caught_up(window, true)
    elseif Outline.shows(window) then
      colored(window)
    end
  end
end

--- The sizes in pixels that the page last reported: of the page, of the windows of a column, and of the tag and the full text of a window.
local record Sizes
  record Window
    tag: number
    text: number
    --- The height that a window in view has now, until the next layout, and its maximum height, if it has one.
    mut high?: number
    most?: number
  end
  mut page: number
  columns: mut {string: number}
  windows: mut {string: Window}
end
local sizes: Sizes = { page = 0, columns = {}, windows = {} }

--- Returns the columns and their windows, and which columns are in view.
going.layout = function(): {Host.Column}
  local out: mut {Host.Column} = {}
  for i, column in ipairs(columns) do
    local windows: mut {Host.Row} = {}
    local given = going.view.given[column.id]
    for n, window in ipairs(column.windows or {}) do
      windows[n] = { id = window.id, size = window.size, seen = going.view:shows(column.id, n), letter = Lines.letter(n), how = if given ~= nil and given!.id == window.id and given!.how ~= "share" then given!.how else nil end }
    end
    out[#out + 1] = { id = column.id, name = column.name, size = going.view:width_of(i), windows = Json.array(windows), seen = going.view:has(i) }
  end
  return Json.array(out)
end

going.signs = function()
  local all: mut {Signs.Column} = {}
  for i, column in ipairs(columns) do
    local windows: mut {Signs.Window} = {}
    for n, one in ipairs(column.windows or {}) do
      local first = State.first(one.records or {})
      windows[n] = { id = one.id, name = name_of(one), state = if first ~= nil then first.state else "" end }
    end
    all[i] = { id = column.id, windows = windows }
  end
  local signs = Signs.of(all)
  local now = assert(Json.encode_any(signs))
  if now == going.signed then return end
  going.signed = now
  tell({ kind = "signs", signs = signs })
end

--- The connections that follow the page, and therefore all windows.
local watchers: mut {Watcher} = {}

--- Tells these connections that a window opened or closed, or that a program started.
local function listed()
  for _, one in ipairs(watchers) do
    local _, _ = one.queue:try_send('{"kind":"windows"}')
  end
  going.log(nil, "move")
end

going.shows = function(id?: string, stays?: boolean)
  for _, one in pairs(sizes.windows) do
    one.high = nil
  end
  for _, column in ipairs(columns) do
    local _ = going.fixes(column)
  end
  changed({ kind = "layout", id = id, columns = going.layout() })
  if stays ~= true then going.meets() end
end

going.follow = function()
  local ids: mut {string} = {}
  for i, column in ipairs(columns) do
    ids[i] = column.id
  end
  going.view:lay(ids)
  local rows: mut {string: {string}} = {}
  for _, column in ipairs(columns) do
    local its: mut {string} = {}
    for n, one in ipairs(column.windows or {}) do
      its[n] = one.id
    end
    rows[column.id] = its
  end
  going.view:fill(rows, going.recently)
end

--- Sends the page the columns after a change of them, as `going.shows` does.
local function laid(id?: string, stays?: boolean)
  going.follow()
  going.shows(id, stays)
  listed()
end

going.last_in = function(column: Part): Part?
  local last = column.windows![1]
  for _, one in ipairs(column.windows!) do
    if (one.turn or 0) > (last!.turn or 0) then last = one end
  end
  return last
end

going.turn = function(by: integer): (true) | (nil, Failure)
  if going.view:turn(by) then going.shows() end
  return true
end

going.bring = function(id: string)
  for i, column in ipairs(columns) do
    local its, moved = column.id == id, false
    for _, one in ipairs(column.windows or {}) do
      if one.id == id then its, moved = true, going.view:reveal(column.id, id) end
    end
    if its and going.view:show(i) then moved = true end
    if moved then going.shows(id, true) end
  end
end

local function tag_height(window: Part): number
  local room = sizes.windows[window.id]
  return if room ~= nil then math.max(room.tag, MOST.tag) else MOST.tag end
end

--- Returns the index of `part` in `all`, or 0.
local function index_of_part(all: {Part}, part: Part): integer
  for i, one in ipairs(all) do
    if one == part then return i end
  end
  return 0
end

--- Returns the windows of `column` that are in view. The others are only letters in a bar.
local function seen_in(column: Part): {Part}
  -- A window can have come or gone since the last layout.
  if #(going.view.windows[column.id] or {}) ~= #(column.windows or {}) then going.follow() end
  local out: mut {Part} = {}
  for n, one in ipairs(column.windows or {}) do
    if going.view:shows(column.id, n) then out[#out + 1] = one end
  end
  return out
end

--- Sets the shares of the windows of `column` to their heights in pixels. A window out of view keeps its share in relation to the others.
local function in_pixels(column: Part)
  local windows, sum = seen_in(column), 0.0
  for _, one in ipairs(windows) do
    sum = sum + one.size
  end
  local height = sizes.columns[column.id] or 800
  for _, one in ipairs(column.windows or {}) do
    one.size = if sum > 0 then (one.size / sum) * height else height / #windows end
  end
end

going.lined = function(window: Part, lines: number): number
  local its = (going.theme or {}).sizes or {}
  -- A host has 14 points above a text and below it, and a line between two windows.
  return tag_height(window) + lines * (its.mono_size or 14) * (its.spacing or 1.4) + 29
end
going.lines_in = function(window: Part, height: number): number
  return math.max((height - going.lined(window, 0)) / (going.lined(window, 1) - going.lined(window, 0)), 1)
end

going.fixes = function(column: Part): boolean
  -- On a phone, each window fills the page. After a click on a handle, the person has chosen the heights.
  local given = going.view.given[column.id]
  if going.view.single or (given ~= nil and given!.how ~= "share") then return false end
  local fixed, others, rest, count = 0.0, 0, 0.0, 0
  local windows = seen_in(column)
  for _, one in ipairs(windows) do
    if one.fixed ~= nil then
      fixed, count = fixed + going.lined(one, one.fixed!), count + 1
    else
      others = others + 1
    end
  end
  if count == 0 or others == 0 then return false end
  in_pixels(column)
  for _, one in ipairs(windows) do
    if one.fixed == nil then rest = rest + one.size end
  end
  local room = sizes.columns[column.id] or 800
  -- The others keep at least their tags.
  local part, moved = math.max(math.min(1, (room - others * MOST.tag) / fixed), 0.1), false
  for _, one in ipairs(windows) do
    local size = if one.fixed ~= nil then going.lined(one, one.fixed!) * part elseif rest > 0 then (one.size / rest) * (room - fixed * part) else (room - fixed * part) / others end
    moved = moved or math.abs(size - one.size) > 1
    one.size = size
  end
  return moved
end

--- Enlarges `window` as Acme does: it takes lines from the windows below and above, the nearest first, and at most half of each.
local function grow(column: Part, window: Part)
  in_pixels(column)
  local windows, at = seen_in(column), 0
  for i, one in ipairs(windows) do
    if one == window then at = i end
  end
  local lines = math.max(window.size - tag_height(window), 0) / MOST.line
  local wanted = math.max(5, lines / 2) * MOST.line
  for k = 1, #windows do
    for _, i in ipairs({ at + k, at - k }) do
      local other = windows[i]
      if other ~= nil and wanted > 0 then
        local given = math.min(wanted, math.max(other.size - tag_height(other), 0) / 2)
        other.size, window.size, wanted = other.size - given, window.size + given, wanted - given
      end
    end
  end
end

--- Puts a new `window` into `column` by the rules of Acme. It uses the largest blank space below a text if that space is large enough. Otherwise it
--- halves the window `from`, where the person is. If `from` is much smaller than the largest window, it halves the largest one.
local function put_in(column: Part, window: Part, from?: Part)
  local all = assert(column.windows)
  if #all == 0 then
    all[1] = window
    return
  end
  in_pixels(column)
  local windows = seen_in(column)
  local function body(one: Part): number return one.size - tag_height(one) end
  local function blank(one: Part): number
    local room = sizes.windows[one.id]
    return if room ~= nil then body(one) - room.text else 0 end
  end
  local big, empty, own = 1, 1, 0
  for i, one in ipairs(windows) do
    -- For equal sizes, use the lower window.
    if body(one) >= body(assert(windows[big])) then big = i end
    if blank(one) >= blank(assert(windows[empty])) then empty = i end
    if one == from then own = i end
  end
  local largest, free = assert(windows[big]), blank(assert(windows[empty]))
  local at, share = big, 0.0
  if free > 15 * MOST.line or (free > 3 * MOST.line and free > body(largest) / 2) then
    at, share = empty, assert(windows[empty]).size - free
  else
    local here = windows[own]
    if here ~= nil and here.size > (largest.size * 2) / 3 then at = own end
  end
  -- In a full column, another window leaves the view for the new one. It is not the one where the person is.
  if not going.view.single and own > 0 and #windows >= going.view.rows then at, share = own, 0 end
  local before = assert(windows[at])
  if body(before) <= 3 * MOST.line then grow(column, before) end
  if share == 0 then share = before.size / 2 end
  -- The window above keeps no more space than its text needs, and the new window has at least two lines.
  local room = sizes.windows[before.id]
  if room ~= nil then share = math.min(share, tag_height(before) + room.text) end
  share = math.max(math.min(share, before.size - MOST.tag - 2 * MOST.line), math.min(tag_height(before), before.size / 2))
  window.size, before.size = before.size - share, share
  table.insert(all, index_of_part(all, before) + 1, window)
  if window.size < MOST.tag + 2 * MOST.line then grow(column, window) end
end

--- Puts `window` at the place `at` of `column`, or at its end. It gets half of the space of the window there.
going.put_at = function(column: Part, window: Part, at: integer)
  local all = assert(column.windows)
  local there = all[at] or all[#all]
  if there == nil then
    put_in(column, window)
    return
  end
  in_pixels(column)
  if there.size < 2 * MOST.tag + 4 * MOST.line then grow(column, there) end
  there.size = there.size / 2
  window.size = there.size
  table.insert(all, math.min(at, #all + 1), window)
end

--- Moves `one` to the place `at` among the others of `all`.
going.rank = function(all: mut {Part}, one: Part, at: integer)
  table.remove(all, index_of_part(all, one))
  table.insert(all, math.max(1, math.min(at, #all + 1)), one)
end

--- Puts `one` into the place `at` of `all`, instead of the part there.
going.puts = function(all: mut {Part}, at: integer, one: Part)
  table.remove(all, at)
  table.insert(all, at, one)
end

--- Exchanges `column` and the column with the number `n`.
going.swaps = function(column: Part, n?: integer): (true) | (nil, Failure)
  local other = if n ~= nil then columns[n] else nil end
  if n == nil or other == nil then
    return nil, Failure.new("Swap: write the number of a column that is there, such as Swap 1")
  end
  local here = index_of_part(columns, column)
  going.puts(columns, here, other)
  going.puts(columns, n, column)
  laid()
  return true
end

--- Removes `part` from `all`. The next part gets its space, or the previous one if there is no next part.
local function take(all: mut {Part}, part: Part)
  for i, one in ipairs(all) do
    if one == part then
      table.remove(all, i)
      -- The widths belong to the places on the page. A window from outside the view takes the place of this one.
      if part.windows ~= nil or (not going.view.single and #all >= going.view.rows) then return end
      local heir = all[i] or all[i - 1]
      if heir ~= nil then heir.size = heir.size + part.size end
      return
    end
  end
end

local function column_of(window: Part): Part
  if window.waits ~= nil then
    local from = parts[window.waits!]
    if from ~= nil then return if from.windows ~= nil then from else column_of(from) end end
    return assert(columns[#columns])
  end
  for _, column in ipairs(columns) do
    for _, one in ipairs(column.windows or {}) do
      if one == window then return column end
    end
  end
  error("the window has no column")
end

going.placed = function(window: Part, column: Part?, at: integer): (true) | (nil, Failure)
  if column == nil or window.waits ~= nil then
    return nil, Failure.new("move: write the id of a column and a place in it")
  end
  local from = column_of(window)
  if from == column then
    going.rank(assert(from.windows), window, at)
  else
    take(assert(from.windows), window)
    going.put_at(column, window, math.max(at, 1))
  end
  -- The person drags in the map, and goes back to the active window after that.
  laid(window.id, true)
  return true
end

--- Returns the heights of the windows of `column` in view as they show, by id: some are only as high as their text. The page reports them after each
--- layout. Before that, they are the shares.
going.heights = function(column: Part): {string: number}
  in_pixels(column)
  local shown, known: mut {string: number}, boolean = {}, true
  for _, one in ipairs(seen_in(column)) do
    local high = if sizes.windows[one.id] ~= nil then sizes.windows[one.id]!.high else nil end
    if high == nil then known = false else shown[one.id] = high end
  end
  if known then return shown end
  local shares: mut {string: number} = {}
  for _, one in ipairs(seen_in(column)) do
    shares[one.id] = one.size
  end
  return shares
end

--- Returns the windows of `column` in view, with their heights as sizes.
going.measured = function(column: Part): mut {Part}
  local heights = going.heights(column)
  local all: mut {Part} = {}
  for i, one in ipairs(seen_in(column)) do
    one.size = heights[one.id] or one.size
    all[i] = one
  end
  return all
end

going.dropped = function(window: Part, column: Part?, y: number): (true) | (nil, Failure)
  if column == nil or window.waits ~= nil then
    -- The host shows the window at its new place already.
    going.shows()
    return nil, Failure.new("drop: write the id of a column and a height in it")
  end
  local from, view = column_of(window), going.view
  local all = assert(from.windows)
  if from == column and #all == 1 then
    going.shows(window.id)
    return true
  end
  local left = going.measured(from)
  local into: mut {Part} = if from == column then left else going.measured(column) end
  for i, one in ipairs(left) do
    if one == window then
      table.remove(left, i)
      -- The window before it gets its space.
      local heir = left[math.max(i - 1, 1)]
      if heir ~= nil then heir.size = heir.size + window.size end
      break
    end
  end
  table.remove(all, index_of_part(all, window))
  local now: mut {number} = {}
  for i, one in ipairs(into) do
    now[i] = one.size
  end
  local first, start = left[1], into[1]
  local new = View.dropped(now, window.size, y, sizes.columns[column.id] or 800)
  local at = new.at
  table.insert(into, at, window)
  for i, one in ipairs(into) do
    one.size = new.sizes[i]!
  end
  local its = assert(column.windows)
  table.insert(its, if #into == 1 then #its + 1 elseif at == 1 then index_of_part(its, into[2]!) else index_of_part(its, into[at - 1]!) + 1 end, window)
  going.follow()
  -- Each column shows its windows from the same one on, and the view moves only as far as the window needs.
  if first ~= nil then view.tops[from.id] = first.id end
  if start ~= nil then view.tops[column.id] = start.id end
  local _ = view:reveal(column.id, window.id)
  view.given[from.id], view.given[column.id] = nil, nil
  going.shows(window.id)
  listed()
  return true
end

going.divided = function(part: Part, size: number): (true) | (nil, Failure)
  local done = false
  if part.windows ~= nil then
    done = going.view:divide(index_of_part(columns, part), size)
  elseif part.waits == nil then
    local column = column_of(part)
    local all = going.measured(column)
    for i, one in ipairs(all) do
      if one == part and i > 1 then
        local above = all[i - 1]!
        local both = above.size + one.size
        above.size = View.divided(both, size)
        one.size = both - above.size
        for _, its in ipairs({ above, one }) do
          if its.fixed ~= nil then its.fixed = going.lines_in(its, its.size) end
        end
        going.view.given[column.id], done = nil, true
      end
    end
  end
  going.shows(part.id)
  if not done then return nil, Failure.new("divide: nothing is in view before that part") end
  return true
end

going.sized = function(window: Part, how?: string)
  -- On a phone, each window fills the page.
  if going.view.single or window.waits ~= nil then return end
  local column = column_of(window)
  local _ = going.view:reveal(column.id, window.id)
  local now = going.view:give(column.id, window.id, how, going.heights(column), sizes.columns[column.id] or 800)
  for _, one in ipairs(seen_in(column)) do
    one.size = now[one.id] or one.size
  end
  going.shows(window.id)
end

--- Brings a window forward, after a scroll to it.
going.raised = function(window: Part)
  if going.view.single or window.waits ~= nil then
    -- The page waits for a layout.
    going.shows(window.id)
    return
  end
  local column = column_of(window)
  local was = going.heights(column)
  local came = going.view:reveal(column.id, window.id)
  local now, n: mut {number}, integer = {}, 1
  for i, one in ipairs(seen_in(column)) do
    now[i] = was[one.id] or one.size
    if one == window then n = i end
  end
  local its = sizes.windows[window.id]
  local new = View.raised(now, n, came, if its ~= nil and its.most ~= nil then its.most! else math.huge end, sizes.columns[column.id] or 800)
  for i, one in ipairs(seen_in(column)) do
    one.size = new[i]!
  end
  going.view.given[column.id] = nil
  going.shows(window.id)
end

going.column = function(word: string): Part?
  local n, known = math.tointeger(tonumber(word)), parts[word]
  if n ~= nil then return columns[n] end
  for _, one in ipairs(columns) do
    if one.name == word then return one end
  end
  return if known ~= nil and known.windows ~= nil then known else nil end
end

--- The last position in each closed file, by name, and the position of each step in the person's jumps.
local places: mut {string: string} = {}
local trail: mut {integer: {string: Json.Value}} = {}

--- Returns how much of a text that opens is rendered first: all of it, if the page then goes to an earlier position in it.
local function begins_with(window: Part): integer?
  local where = window.where or places[name_of(window)]
  local at = if where ~= nil then Json.decode_object(where) else nil end
  if at == nil then return MOST.first end
  local top = Json.number_of(at["top"]) or 0
  return if top == 0 and Json.object_of(at["held"]) == nil and #(Json.array_of(at["closed"]) or {}) == 0 then MOST.first else nil end
end

--- Sends the page the full state of a new part.
local function told(part: Part)
  local where = part.where or places[name_of(part)]
  local at = if where ~= nil then Json.decode_object(where) else nil end
  tagged(part)
  if part.windows == nil then
    changed({ kind = "state", id = part.id, state = state(part) })
    -- Send the position before the text, which then appears at that position.
    if at ~= nil then
      tell({ kind = "place", id = part.id, data = assert(Json.encode(at)), how = "before" })
    end
    local closed: mut {integer} = {}
    if at ~= nil and at["closed"] ~= nil then
      for _, one in ipairs(Json.array_of(at["closed"]!) or {}) do
        closed[#closed + 1] = Json.integer_of(one) or 0
      end
    end
    if #closed > 0 and part.sections == nil then part.sections = Sections.new(part.body, closed) end
    Outline.sent(part)
    sent_body(part)
    part.told, part.placed = false, nil
    drawn(part)
    going.remarked(part, true)
    local sheet = going.sheet(part)
    if #sheet.marks > 0 or sheet.tool ~= nil then going.drawn(part, false) end
  end
end

--- Makes a column. If `apart` is true, the caller puts it on the page.
local function new_column(apart?: boolean): Part
  local column: Part = { id = Ids.new(), tag = Settings.now().column!.tag! .. " | ", size = 1, offered = "", windows = {}, body = "", rendered = false, changed = false, followers = {} }
  parts[column.id] = column
  if apart == true then return column end
  columns[#columns + 1] = column
  laid()
  told(column)
  return column
end

--- Returns the column in view at the place `n`, or the last one in view if `n` is greater.
local function in_view(n: integer): Part
  if #columns == 0 then return new_column() end
  return assert(columns[math.max(1, math.min(going.view:at() - 1 + math.min(n, going.view:fits()), #columns))])
end

--- The column where the person last did something, or the first one in view if that one is out of view.
local active = ""
going.chooses = function(window: Part)
  if window.windows ~= nil then return end
  active = column_of(window).id
  if going.recently ~= window.id then going.log(window, "focus") end
  going.recently, going.turns = window.id, going.turns + 1
  window.turn = going.turns
end

going.meets = function(id?: string)
  local last = parts[going.recently]
  if last == nil or last.waits ~= nil then return end
  local next_one: Part?
  for i, column in ipairs(columns) do
    if not going.view:has(i) then continue end
    local its = going.last_in(column)
    local first: Part?
    for n, one in ipairs(column.windows or {}) do
      if not going.view:shows(column.id, n) then continue end
      if one == last then return end
      if first == nil or one == its then first = one end
      if one.id == id then next_one = one end
    end
    next_one = next_one or first
  end
  if next_one == nil then return end
  going.chooses(next_one)
  going.named = next_one.id
  tell({ kind = "active", id = next_one.id })
end

going.scrolls = function(column: Part, by: integer)
  local last = parts[going.recently]
  local n = 0
  for i, one in ipairs(column.windows or {}) do
    if one == last then n = i end
  end
  local to = if n > 0 then column.windows![n + by] else going.last_in(column) end
  if to == nil then
    -- The page waits for a layout.
    going.shows(column.id)
    return
  end
  going.chooses(to)
  going.raised(to)
  going.named = to.id
  tell({ kind = "active", id = to.id })
end

local function active_column(): Part
  for n = 1, going.view:fits() do
    if in_view(n).id == active then return in_view(n) end
  end
  return in_view(1)
end

--- Returns the column for the output of a program that the window or the column `from` started: that of `from`. Without it, or if it was closed, returns the last
--- column in view. If there is only one column, adds a second one, unless the page is too narrow.
local function output_column(from?: Part): Part
  -- On a phone, one window fills the page, so another column takes no space there.
  if #columns == 1 and (sizes.page <= 600 or sizes.page >= 700) then return new_column() end
  if from == nil or parts[from.id] ~= from then return in_view(#columns) end
  return if from.windows ~= nil then from else column_of(from) end
end

local function made_window(tag: string): Part
  local window: Part = { id = Ids.new(), tag = tag, size = 1, offered = "", body = "", rendered = false, changed = false, followers = {} }
  parts[window.id] = window
  return window
end

local function new_window(column: Part, tag: string, from?: Part): Part
  local window = made_window(tag)
  put_in(column, window, from)
  laid()
  told(window)
  offer(window)
  going.log(window, "new")
  return window
end

--- Moves the cursor to a window that has its first output, if the person typed its line in a tag and has done nothing since.
going.leads = function(window: Part)
  if window.waits ~= nil then return end
  local led = window.led
  window.led = nil
  if led ~= nil and led == going.acts then tell({ kind = "focus", id = window.id }) end
end

--- Puts a hidden window on the page.
local function appear(window: Part)
  if window.waits == nil or parts[window.id] ~= window then return end
  local from = parts[window.waits!]
  window.waits = nil
  if window.away == true then
    window.away = nil
    listed()
  end
  local named: Part? = nil
  if window.into ~= nil then
    named = parts[window.into!] or parts[going.fresh[window.into!] or ""]
    if named == nil and tonumber(window.into!) ~= nil then
      named = new_column()
      going.fresh[window.into!] = named.id
    end
  end
  window.into = nil
  if named ~= nil and #named.windows! > 0 then
    -- A stack of programs, such as agents: the new one gets the same share as the others on average, and they keep their proportions.
    local windows, sum = named.windows!, 0.0
    for _, one in ipairs(windows) do
      sum = sum + one.size
    end
    window.size = sum / #windows
    windows[#windows + 1] = window
  else
    put_in(named or output_column(from), window, from)
  end
  laid()
  told(window)
  -- The program can have reported something before.
  told_status(window)
  offer(window)
  if window.led == going.acts then
    going.leads(window)
  elseif Clock.monotonic_ns() - (window.goes or -Clock.seconds(5)) < Clock.seconds(5) then
    tell({ kind = "came", id = window.id })
  end
  window.goes = nil
  going.log(window, "new")
end

--- Returns the folder of a window, which its name implies, as in Acme. Commands run in that folder, and relative names start there.
local function folder_of(part: Part): string
  local name = name_of(part)
  if name == "" then return HOME end
  local path = place(name)
  if String.ends_with(path, "/") and path ~= "/" then return (path:gsub("/+$", "")) end
  return Fs.dirname(path)
end

--- Returns the form of `path` for a tag, with `~` for the home folder.
local function short(path: string): string
  return if String.starts_with(path, HOME .. "/") and path ~= HOME .. "/" then path:sub(#HOME + 2) else path end
end

--- Returns the form of `path` that a window in the folder `from` uses.
local function seen_from(path: string, from: string): string
  return if String.starts_with(path, from .. "/") and path ~= from .. "/" then path:sub(#from + 2) else path end
end

--- Finds the window `name`, such as `+ls`, of the folder `folder`. The search ignores case. If several windows have the name, the one whose program
--- runs or takes lines is first.
local function called_so(name: string, folder: string): Part?
  local path = place(name, folder .. "/"):lower()
  local found: Part? = nil
  for _, one in pairs(parts) do
    if one.windows == nil and prints(one) and place(name_of(one)):lower() == path then
      if one.input == true or one.console ~= nil or one.compose == true or one.running ~= nil then
        return one
      end
      found = one
    end
  end
  return found
end

--- Adds an error message to the window `+Errors` of the folder that `from` works in.
local function trouble(from: Part, text: string)
  local folder = folder_of(from)
  local window = called_so("+Errors", folder) or
    new_window(output_column(from), short(folder .. "/+Errors") .. " | ", from)
  appear(window)
  add_output(window, text .. "\n")
end

going.printed = function(window: Part, text: string)
  if window.compose == true then
    trouble(window, (text:gsub("\n$", "")))
  else
    add_output(window, text)
  end
  going.leads(window)
end

--- Returns the content of a file, or the entries of a folder, sorted by `order` (lib/folder.tl).
local function got(name: string, order?: string): (string) | (nil, Failure)
  local path = place(name)
  if Folder.is(path) then return Folder.text(path, order) end
  local there, why = Fs.status(path)
  if there == nil then return nil, why end
  if there.is_dir then return Folder.text(path .. "/", order) end
  if Acme.waits(path) then
    return nil, Failure.new(name .. ": a window cannot show this file. Read it with a command, such as cat")
  end
  local data, unread = Fs.read(path)
  if data == nil then return nil, unread end
  if String.as_utf8(data) ~= data then
    if kind_of(path) == "image" then
      return "![" .. Fs.basename(path) .. "](<" .. Fs.basename(path) .. ">)\n"
    end
    return nil, Failure.new(name .. ": the file is not text")
  end
  return data
end

function going.holds(window: Part, name: string)
  window.holds, window.rendered, window.asks, window.sections = name, kind_of(name) ~= "", nil, nil
end

local function get(window: Part): (true) | (nil, Failure)
  local name = name_of(window)
  if name == "" then
    return nil, Failure.new("Get: the tag contains no file name. Type one at its start")
  end
  local there, _ = Fs.status(place(name))
  if there ~= nil and there.is_dir and not String.ends_with(name, "/") then
    window.tag = name .. "/" .. (window.tag:match("^%s*%S+(.*)$") or " | ")
    tagged(window)
    name = name .. "/"
  end
  local data, why = got(name, window.order)
  if data == nil then return nil, why end
  local lists = going.lists(name)
  local was = window.holds
  local other = was == nil or place(was) ~= place(name)
  -- Record the old text, so that the person can undo the loss of unsaved changes. A list has none, unless the window had a text before it.
  if not lists or (other and was ~= nil) or window.changed or window.blank == true or #(window.steps or {}) > 0 then
    remember(window, data, false)
  else
    window.undone = nil
  end
  window.changed, window.blank = false, nil
  if other then
    if was ~= nil then
      local steps = window.steps or {}
      -- Two files can have the same text.
      if data == window.body then
        steps[#steps + 1] = { at = 1, was = "", now = "", typed = 0 }
        window.undone = nil
      end
      window.steps = steps
      local step = steps[#steps]!
      step.from, step.to = was, name
    end
    going.holds(window, name)
    -- The words that come and go, such as `Undo`, can be missing in a tag that a program wrote. `offer` adds them again.
    local left = halves(window.tag) .. " "
    local words: mut {string} = {}
    for _, word in ipairs(String.split(window.offered, " ")) do
      if index_of({ "Stop", "Undo", "Redo", "Put" }, word) == nil or left:find(" " .. word .. " ", 1, true) ~= nil then
        words[#words + 1] = word
      end
    end
    window.offered = table.concat(words, " ")
  end
  window.holds = name
  -- The name in the tag can have changed from that of a file.
  if lists and not window.rendered then
    window.rendered = true
    stated(window)
  end
  if data ~= window.body then
    set_body(window, data, nil, if other or window.body == "" then begins_with(window) else nil end)
  elseif is_picture(window) then
    drawn(window)
  end
  if other then
    stated(window)
    tell({ kind = "top", id = window.id })
  end
  offer(window)
  going.log(window, "get")
  return true
end

local function put(window: Part): (true) | (nil, Failure)
  local name = name_of(window)
  if name == "" then
    return nil, Failure.new("Put: the tag contains no file name. Type one at its start")
  end
  if is_picture(window) then
    return nil, Failure.new("Put: the window shows the image " .. name .. ", and its text is not the image. Change the name to one that ends in .md")
  end
  if going.lists(name) then
    return nil, Failure.new("Put: " .. name .. " lists a folder. Write the name of the file after it in the tag")
  end
  local path = place(name)
  local made, why = Fs.mkdirs(Fs.dirname(path))
  if made == nil then return nil, why end
  local ok, unwritten = Fs.write(path, window.body)
  if ok == nil then return nil, unwritten end
  local marks = going.sheet(window).marks
  window.changed, window.blank, window.holds = false, nil, name
  stated(window)
  going.log(window, "put")
  -- Under a new name, the text keeps its marks and comments, as with `cp`.
  local sheet = going.sheet(window)
  if #marks > 0 and #sheet.marks == 0 then return sheet:set(marks, false) end
  return true
end

local function stop(window: Part)
  local handle = window.running
  if handle ~= nil then local _, _ = sys.kill(-handle.pid, sys.SIGINT) end
end

going.log = function(window: Part?, op: string, more?: {{Json.Value}})
  if going.files == nil then return end
  going.files!.log(if window ~= nil then window.id else "" end, op, if window ~= nil then name_of(window) else "" end, more)
end

--- Returns whether a line of `ctl` needs its window on the page.
going.opens = function(line: string): boolean
  local word = line:match("^%S+") or ""
  return word ~= "plumb" and word ~= "open" and word:find("^start") == nil and word ~= "hide" and word ~= "leaves" and word ~= "del"
end

--- Tells the readers of the file `event` of all windows what others can need of an event of one window.
going.notes = function(window: Part, event: {string: Json.Value})
  local kind, how = event["kind"], Json.string_of(event["how"])
  if kind == "ended" then
    if parts[window.id] == window then going.log(window, "state") end
  elseif kind == "body" and (how == "undo" or how == "redo") then
    going.log(window, how, { { "was", event["was"]! }, { "now", event["now"]! } })
  end
  if kind == "comment" or kind == "drawing" then
    going.log(window, "comment")
  elseif kind == "body" and window.sheet ~= nil and #window.sheet!.marks > 0 then
    -- The place of a comment can have changed.
    going.log(window, "comment")
  end
end

--- Returns the name of the window `part` relative to the folder of the window `asker`, or its id.
local function called_by(part: Part, asker?: string): string
  local from = if asker ~= nil then parts[asker] else nil end
  if name_of(part) == "" then return part.id end
  return seen_from(place(name_of(part)), if from ~= nil then folder_of(from) else HOME end)
end

--- Sends an event of a window to its followers. Returns true if the program of that window is one of them. A follower of all windows also receives
--- the id as `window`, and the `name`.
local function happened(window: Part, event: {string: Json.Value}): boolean
  going.notes(window, event)
  local line = assert(Json.encode(event))
  local own = false
  for _, one in ipairs(window.followers) do
    local took, _ = one.queue:try_send(line)
    own = own or (took == true and one.asker == window.id)
  end
  -- Only the program that asked receives the name of a key.
  if event["kind"] ~= "typed" then
    for _, one in ipairs(watchers) do
      local whole: mut {string: Json.Value} = { window = window.id, name = called_by(window, one.asker) }
      for name, value in pairs(event) do
        whole[name] = value
      end
      if one.asker ~= window.id then local _, _ = one.queue:try_send(assert(Json.encode(whole))) end
    end
  end
  return own
end

--- Returns the position of a window with its collapsed sections, to store it.
function Outline.place(window: Part): string
  local at = if window.where ~= nil then Json.decode_object(window.where!) else nil end
  local out: mut {string: Json.Value} = {}
  for name, value in pairs(at or {}) do
    out[name] = value
  end
  if window.sections ~= nil then out["closed"] = Json.array(Outline.of(window).closed) end
  return assert(Json.encode(out))
end

local function close(window: Part)
  local was = going.recently == window.id
  stop(window)
  happened(window, { kind = "ended" })
  Console.ends(window)
  if window.waits == nil then take(assert(column_of(window).windows), window) end
  parts[window.id], sizes.windows[window.id] = nil, nil
  going.log(window, "del")
  if window.away == true then listed() end
  for _, one in ipairs(window.followers) do
    one.queue:close()
  end
  local name = name_of(window)
  if name ~= "" and not prints(window) then places[name] = Outline.place(window) end
  -- The marks on the output of a program go with it.
  if prints(window) and window.sheet ~= nil then window.sheet!:forget() end
  laid()
  if not was then return end
  -- The previous window becomes active again, at the position that the person left.
  local came, latest = 0, 0
  for n, one in pairs(trail) do
    local to = trail[n + 1]
    if to == nil or parts[Json.string_of(one["id"]) or ""] == nil then continue end
    latest = math.max(latest, n)
    if Json.string_of(to["id"]) == window.id then came = math.max(came, n) end
  end
  local at = trail[if came > 0 then came else latest end]
  if at ~= nil and parts[Json.string_of(at["id"]) or ""] ~= nil then
    tell({ kind = "place", id = Json.string_of(at["id"]) or "", data = assert(Json.encode(at)), how = "lost" })
  end
end

--- Removes a window from the page, for a program that works without one. The app List has a button that shows the window.
local function hide(window: Part, quiet?: boolean)
  if window.waits == nil then
    local column = column_of(window)
    take(assert(column.windows), window)
    window.waits = column.id
    laid()
  end
  window.away, window.quiet, going.unkept = true, quiet == true, true
  -- The page has stopped the microphone with the window.
  window.talks, window.listens = nil, nil
  listed()
end

--- Returns true if the window shows the output of a program that has ended, and nobody changed that output.
local function is_over(window: Part): boolean
  return window.windows == nil and prints(window) and window.running == nil and window.input ~= true and window.console == nil and window.compose ~= true and #(window.steps or {}) == 0 and (window.ran ~= nil or Fs.basename(name_of(window)) == "+Errors")
end

--- Finds a window by its id, its name or the file that it shows.
local function window_of(name: string, beside_name?: string): Part?
  local known = parts[name]
  if known ~= nil and known.windows == nil then return known end
  local path = place(name, beside_name)
  if Fs.basename(path):sub(1, 1) == "+" then return called_so(path, HOME) end
  local found: Part? = nil
  for _, one in pairs(parts) do
    if one.windows == nil and name_of(one) ~= "" and place(name_of(one)) == path then
      -- A window of a folder comes before one that `New` opened in it.
      if one.blank ~= true then return one end
      found = one
    end
  end
  return found
end

--- Returns true if the text `name` is Markdown.
local function is_markdown(name: string): boolean
  return kind_of(name) == "markdown" or Fs.basename(name):sub(1, 1) == "+"
end

--- Splits an address into its name, its lines and its fragment (fragment.tl).
local function address_of(address: string): string, string, string
  local head, fragment = address:match("^(.-)(#:~:text=.+)$")
  -- A compiler error adds a column after the line, as in main.tl:12:5.
  local whole = (head or address):gsub(":$", ""):gsub("^(.+:%d+):%d+$", "%1")
  local name, lines = whole:match("^(.+):(%d[%d,]*)$")
  return name or whole, lines or "", fragment or ""
end

--- Returns `text` with the current addresses in it. The fragment of an address identifies the text if its lines have moved.
local function fresh(text: string, beside_name: string): string
  return (text:gsub("%[[^%]\n]*%]%(<%./([^>\n]+#:~:text=[^>\n]+)>%)", function(address: string): string
    local name, lines, fragment = address_of(address)
    local window = window_of(name, beside_name)
    local file, _ = got(place(name, beside_name))
    local body = if window ~= nil then window.body else file or "" end
    local found = Fragment.find(body, fragment, Lines.start(body, math.tointeger(tonumber(lines:match("^%d+") or "")) or 1), is_markdown(place(name, beside_name)))
    if found ~= nil then lines = Lines.between(body, found.from, found.to) end
    return "[" .. name .. ":" .. lines .. "](<./" .. name .. ":" .. lines .. fragment .. ">)"
  end))
end

--- Scrolls the page to new text in a body and highlights it: `bytes` bytes from the byte `at`, or the position of a deletion.
local function light(window: Part, at: integer, bytes: integer)
  caught_up(window)
  Outline.open(window, at - 1)
  tell({ kind = "light", id = window.id, from = Lines.units(window.body, at - 1), to = Lines.units(window.body, at - 1 + bytes) })
end

--- Shows a window and the part of it that `lines`, such as `5` or `5,7`, and `fragment` identify.
local function show(window: Part, lines: string, fragment: string)
  if lines == "" and fragment == "" then
    focus(window)
    return
  end
  local body = window.body
  local first = math.tointeger(tonumber(lines:match("^%d+") or "")) or 1
  local last = math.tointeger(tonumber(lines:match(",(%d+)") or "")) or first
  local from, to = Lines.start(body, first), 0
  to = math.max((body:find("\n", Lines.start(body, last), true) or (#body + 1)) - 1, from)
  if fragment ~= "" then
    local found = Fragment.find(body, fragment, from, is_markdown(name_of(window)))
    if found ~= nil then
      from, to = found.from, found.to
    elseif by_person then
      trouble(window, name_of(window) .. (if lines ~= "" then ":" .. lines else "" end) .. ": the text no longer contains the words of that address")
    end
  end
  caught_up(window)
  Outline.open(window, from - 1)
  tell({ kind = "show", id = window.id, from = Lines.units(body, from - 1), to = Lines.units(body, to), jump = by_person })
end

--- Returns the kind of text in a window, which decides what a sentence is there.
local function sort_of(window: Part): Units.Kind
  local kind = Units.kind(name_of(window))
  return if window.rendered or (kind == "output" and (is_free(window) or window.input == true)) then "prose" else kind end
end

--- Returns the numbers in `rest`.
local function numbers(rest: string): {integer}
  local out: mut {integer} = {}
  for word in rest:gmatch("%d+") do
    out[#out + 1] = math.tointeger(tonumber(word)) or 0
  end
  return out
end

--- Selects a part of a text on the page.
local function selects(window: Part, unit: Units.Unit)
  caught_up(window)
  Outline.open(window, unit.from - 1)
  if by_person then
    -- The next tap can come before the page has the answer.
    window.selected = { text = window.body:sub(unit.from, unit.past - 1), start = Lines.units(window.body, unit.from - 1), ["end"] = Lines.units(window.body, unit.past - 1) }
  end
  tell({ kind = "select", id = window.id, from = Lines.units(window.body, unit.from - 1), to = Lines.units(window.body, unit.past - 1), mine = by_person })
end

--- Stores `unit`, which COUNT clicks select, as the anchor of the next Shift-click.
local function anchored(window: Part, unit: Units.Unit, count: integer)
  window.anchor = { unit = unit, text = window.body:sub(unit.from, unit.past - 1), count = count }
end

--- `reach AT` extends the selection from the anchor to the unit of the same kind at AT, and includes that unit.
local function reach(window: Part, rest: string): (true) | (nil, Failure)
  local at = numbers(rest)[1]
  if at == nil then
    return nil, Failure.new("reach: the position is missing. Write a line such as `reach 120`")
  end
  local body, anchor, kind = window.body, window.anchor, sort_of(window)
  local byte = Lines.byte(body, at) + 1
  local unit: Units.Unit? = nil
  -- The text can have changed since the anchor was set.
  if anchor ~= nil and body:sub(anchor.unit.from, anchor.unit.past - 1) == anchor.text then
    unit = Units.reach(body, kind, anchor.unit, byte, anchor.count, window.rendered)
  else
    local count = if anchor ~= nil then anchor.count else 2 end
    unit = Units.click(body, kind, byte, count, window.rendered)
    if unit ~= nil then anchored(window, unit, count) end
  end
  if unit == nil then return true end
  window.grown = { unit }
  selects(window, unit)
  return true
end

--- `select AT COUNT [TO]` selects what COUNT clicks at AT select, extended to the same kind of unit at TO. With `only` at the end, COUNT 3 is always a
--- sentence and 4 a paragraph, as for a click with Option. The page gives positions in UTF-16 units.
local function click(window: Part, rest: string): (true) | (nil, Failure)
  local all = numbers(rest)
  local at, times, to = all[1], all[2], all[3]
  if at == nil then
    return nil, Failure.new("select: the position is missing. Write a line such as `select 120 2`")
  end
  local body, kind = window.body, sort_of(window)
  local unit = (if String.ends_with(rest, " only") then Units.only else Units.click end)(body, kind, Lines.byte(body, at) + 1, times or 2, window.rendered)
  if unit == nil then return true end
  anchored(window, unit, times or 2)
  if to ~= nil then
    unit = Units.reach(body, kind, unit, Lines.byte(body, to) + 1, times or 2, window.rendered)
  end
  window.grown = { unit }
  selects(window, unit)
  return true
end

--- `more START END` selects the next larger unit around the selection. `less` returns to the previous one. With `as_click`, the unit is the one that one
--- more click selects, and nothing stays selected if there is no larger one.
local function larger(window: Part, rest: string, as_click?: boolean): (true) | (nil, Failure)
  local all = numbers(rest)
  local start, after = all[1], all[2]
  if start == nil then
    return nil, Failure.new("more: the position is missing. Write a line such as `more 120 125`")
  end
  local from, past = Lines.byte(window.body, start) + 1, Lines.byte(window.body, after or start) + 1
  local grown: mut {Units.Unit} = {}
  local last = if window.grown ~= nil then window.grown![#window.grown!] else nil end
  if last ~= nil and last.from == from and last.past == past then
    grown = { table.unpack(window.grown!) }
  else
    grown[1] = { from = from, past = past, level = 2 }
  end
  local unit = (if as_click == true then Units.wider else Units.larger end)(window.body, sort_of(window), from, past, window.rendered)
  if unit == nil then
    if as_click == true then selects(window, { from = past, past = past, level = 2 }) end
    return true
  end
  grown[#grown + 1] = unit
  window.grown = grown
  anchored(window, unit, unit.level)
  selects(window, unit)
  return true
end
local function smaller(window: Part)
  local grown = { table.unpack(window.grown or {}) }
  if #grown < 2 then return end
  table.remove(grown)
  window.grown = grown
  local unit = assert(grown[#grown])
  anchored(window, unit, unit.level)
  selects(window, unit)
end

--- Opens `address` in a window beside `from`, or shows the window that already has it. An address is a name, a name with lines such as `home.md:5,7`,
--- or either with a fragment. If `begin` is true, the file can be missing.
local function open(from: Part, address: string, begin?: boolean): (true) | (nil, Failure)
  local name, lines, fragment = address_of(address)
  -- The folder of a program can have a space, but the name of a window cannot.
  if from.folder ~= nil and name:find("^[/~]") == nil and (Fs.stat(from.folder! .. "/" .. address) ~= nil or Fs.stat(from.folder! .. "/" .. name) ~= nil) then
    return nil, Failure.new(from.folder! .. "/" .. name .. ": a window cannot show this file, because the name of its folder has a space or a |")
  end
  --- Returns whether `one` is the name of a file or of a window.
  local function exists(one: string): boolean
    return Fs.stat(place(one, name_of(from))) ~= nil or window_of(one, name_of(from)) ~= nil
  end
  if exists(address) then
    -- The name itself can contain colons.
    name, lines, fragment = address, "", ""
  elseif begin ~= true and not exists(name) then
    -- The address can be the start of a line that a program printed.
    local found = Lines.address(address, exists)
    if found ~= nil then name, lines, fragment = address_of(found) end
  end
  if Docs.holds(name) then
    local person = by_person
    local ready, why = Docs.ready()
    by_person = person
    if ready == nil then return nil, why end
  end
  -- A fault in a module of an app names its file relative to the folder where the app started ([`Own.base`]).
  if begin ~= true and from.ran ~= nil and (String.starts_with(name, "apps/") or String.starts_with(name, "lib/")) and not exists(name) and Fs.stat(Own.path(name)) ~= nil then
    name = Own.path(name)
  end
  -- The name of a folder ends with a slash, so that its window shows links and works in the folder.
  local there, _ = Fs.status(place(name, name_of(from)))
  if there ~= nil and there.is_dir and not String.ends_with(name, "/") then name = name .. "/" end
  local path = place(name, name_of(from))
  local shown = window_of(name, name_of(from))
  if shown ~= nil and not (shown.blank == true and String.ends_with(name, "/")) then
    appear(shown)
    if (begin == true or not by_person or going.asker ~= "") and not prints(shown) and not shown.changed then
      local ok, unread = get(shown)
      -- `new` also shows the window of a file that is gone.
      if ok == nil and begin ~= true then return nil, unread end
    end
    local column = column_of(shown)
    in_pixels(column)
    if shown.size - tag_height(shown) < 2 * MOST.line then
      grow(column, shown)
      laid()
    end
    show(shown, lines, fragment)
    going.begun = shown.id
    return true
  end
  local called = short(path)
  local data, why = got(called)
  local begins = data == nil and Fs.lstat(path) == nil and not Folder.is(path)
  if begins and begin ~= true then
    return nil, Failure.new(called .. ": there is no such file. To create it, run the line: New " .. called)
  end
  if data == nil and not begins then return nil, why end
  local window = new_window(if from.windows ~= nil then from else column_of(from) end, called .. " | ", if from.windows == nil then from else nil end)
  window.rendered = not begins and kind_of(called) ~= ""
  -- The file does not exist until the first `Put`.
  window.changed, window.holds = begins, called
  stated(window)
  set_body(window, data or "", nil, begins_with(window))
  show(window, lines, fragment)
  going.begun = window.id
  return true
end

--- Opens a window for each file in `names`, including files that do not exist yet. If there are no names, opens an empty window in the folder of `from`,
--- whose tag starts with that folder.
---
--- `names` can also be JSON: the `names`, and the `folder` to which they belong, because a shell can be in another folder than its window.
local function begin(from: Part, names: string): (true) | (nil, Failure)
  local all: mut {string} = {}
  local folder = folder_of(from)
  if names:sub(1, 1) == "{" then
    local what, why = Json.decode_object(names)
    if what == nil then return nil, why end
    local there = Json.string_of(what["folder"]) or ""
    -- A tag cannot name a folder with a space, so an empty window belongs to the folder of the window then.
    local moved = there ~= "" and there ~= folder and (there:find("%s") == nil or #(Json.array_of(what["names"]) or {}) > 0)
    if moved then folder = there end
    for _, value in ipairs(Json.array_of(what["names"]) or {}) do
      local name = Json.string_of(value) or ""
      if moved and name:find("^[/~]") == nil then
        name = Lines.path(folder .. "/" .. name) .. (if String.ends_with(name, "/") then "/" else "" end)
      end
      if name:find("%s") ~= nil then
        return nil, Failure.new(name .. ": the name of a window cannot have a space")
      end
      all[#all + 1] = name
    end
  else
    for name in names:gmatch("%S+") do
      all[#all + 1] = name
    end
  end
  if #all == 0 then
    local window = new_window(if from.windows ~= nil then from else column_of(from) end, (if folder == HOME then "" else short((folder:gsub("/$", "")) .. "/") end) .. " | ", if from.windows == nil then from else nil end)
    window.blank = true
    focus(window)
    going.begun = window.id
    return true
  end
  for _, name in ipairs(all) do
    local ok, why = open(from, name:gsub("^%./", ""), true)
    if ok == nil then return nil, why end
  end
  return true
end

--- Stores a file that the person pasted or dropped, in the folder of a window, and opens it in a new window. `text` is JSON with the `name`, the `data`
--- in base64, and the id of the `window`.
local function dropped(text: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(text)
  if what == nil then return nil, why end
  local from = parts[Json.string_of(what["window"]) or ""] or active_column()
  --- Stores the file. Returns its path.
  local function stored(): (string) | (nil, Failure)
    -- A name in a tag is one word. macOS puts a narrow space into the names of screenshots.
    local name = (Json.string_of(what["name"]) or ""):gsub("\u{202f}", "-"):gsub("\u{a0}", "-"):gsub("[%s/|:#<>]+", "-")
    if name == "" then name = "pasted" end
    if what["fault"] ~= nil then
      return nil, Failure.new(name .. ": the browser cannot read it: " .. (Json.string_of(what["fault"]) or "") .. ". Drop files, not folders")
    end
    local data, invalid = Codec.unbase64(Json.string_of(what["data"]) or "")
    if data == nil then return nil, invalid end
    local folder = folder_of(from):gsub("/$", "")
    local made, unmade = Fs.mkdirs(folder .. "/")
    if made == nil then return nil, unmade end
    local first, kind = name:match("^(.+)(%.[^.]*)$")
    local path, n = folder .. "/" .. name, 1
    while Fs.lstat(path) ~= nil do
      n = n + 1
      path = folder .. "/" .. (first or name) .. "-" .. tostring(n) .. (kind or "")
    end
    local ok, unwritten = Fs.write(path, data)
    if ok == nil then return nil, unwritten end
    return path
  end
  local path, unstored = stored()
  if path == nil then
    trouble(from, tostring(unstored))
    return nil, unstored
  end
  local ok, unopened = open(from, path)
  if ok == nil then
    trouble(from, "The file is stored, but the page cannot show it. " .. tostring(unopened))
    return nil, unopened
  end
  return true
end

--- Returns `name`, with a number if a program runs in another window with that name, or takes lines there. So each program has a different name.
local function free_name(name: string): string
  local free, count = name, 1
  while true do
    local there = called_so(free, HOME)
    if there == nil or (there.input ~= true and there.console == nil and there.compose ~= true and there.running == nil) then
      return free
    end
    count = count + 1
    free = name .. tostring(count)
  end
end

--- Returns the variables of a line of the shell in the folder `cwd`, for the window `id`.
local function shell_env(cwd: string, id: string, from: string): mut {string: string}
  local env = Env.all()
  env["PWD"], env["WINDOWID"], env["winid"], env["FROMID"], env["WINDOWS"], env["COMMANDS"] = cwd, id, id, from, tostring(going.port), Own.commands()
  return env
end

--- Keeps the time in the tag of a window right while its program works.
local function clocked(window: Part)
  local now = State.first(window.records or {})
  local since = if now ~= nil then now.since else nil end
  if since == nil then return end
  -- A task can sleep for an hour, so each work gets its own.
  local all = window.clocked or {}
  if all[since] == true then return end
  window.clocked, all[since] = all, true
  Poll.spawn(function()
    local woke = false
    while parts[window.id] == window do
      local first = State.first(window.records or {})
      if first == nil or first.since ~= since then break end
      if woke then told_status(window) end
      woke = true
      local text, left = State.worked(first, Clock.now_ns())
      if text == nil or Clock.sleep(left) == nil then break end
    end
    all[since] = nil
  end)
end

going.stated = function(window: Part)
  local first = State.first(window.records or {})
  told_status(window)
  clocked(window)
  going.log(window, "state")
  happened(window, { kind = "state", state = if first ~= nil then first.state else "" end, text = if first ~= nil then State.words(first) else "" end })
end

going.reported = function(window: Part, reports: {string})
  local records: State.Records = window.records or {}
  local moved = false
  for _, report in ipairs(reports) do
    moved = State.apply(records, report) or moved
  end
  if not moved then return end
  window.records = records
  local first = State.first(records)
  -- A program that waits for the person needs a place on the page.
  if first ~= nil and first.state == "blocked" then appear(window) end
  going.stated(window)
end

--- Runs `line` in the shell. The output gets its own window. Up in the tag of that window brings back the line, so that the person can run it again.
---
--- `cd DIR && ls` runs `ls` in the folder DIR, so that its window belongs to that folder. With `again`, the line starts again in its own window `from`.
local function shell(from: Part, typed: string, apart?: boolean, values?: {string: Json.Value}, input?: string, again?: boolean)
  local line, cwd, cwd_before = typed, from.folder or folder_of(from), from.folder or folder_of(from)
  while again ~= true do
    local to, rest = Lines.moved(line)
    if to == nil then break end
    local path = Lines.path(place(to, cwd .. "/"))
    local there, _ = Fs.status(path)
    -- The shell reports a folder that is missing.
    if there == nil or not there.is_dir then break end
    line, cwd_before, cwd = rest, cwd, path
  end
  local moves = cwd ~= (from.folder or folder_of(from))
  -- A word needs no window, unless it prints something.
  local quiet = Own.word(line:match("^%S+") or "")
  local called = short(((if cwd:find("[%s|]") ~= nil then folder_of(from) else cwd end):gsub("/$", "")) .. "/+" .. (line:match("^[%w_.-]+") or "sh"))
  -- Reuse a window whose program has ended if it ran the same line, or a line with the same first word.
  local known: Part? = nil
  for _, one in pairs(parts) do
    if name_of(one) ~= called or not is_over(one) then
      continue
    end
    if one.ran == line then
      known = one
      break
    elseif apart ~= true then
      known = one
    end
  end
  local window = if from.windows == nil and prints(from) and apart ~= true and not moves and not quiet and (again == true or from.compose ~= true) then from
    elseif known ~= nil then known
    else made_window(free_name(called) .. " | ") end
  if window ~= from and window ~= known then window.waits = from.waits or from.id end
  local was = window.ran
  --- Gives the window the name of its new line when the first output comes, if its name came from the last line. A line without output, such as one
  --- that opens a file here, leaves the name.
  local function rename()
    if window ~= from or was == nil or was == line or name_of(window) == called then return end
    local old, base = "+" .. (was:match("^[%w_.-]+") or "sh"), Fs.basename(name_of(window))
    if base ~= old and not (String.starts_with(base, old) and base:sub(#old + 1):find("^%d+$") ~= nil) then
      return
    end
    if "+" .. (line:match("^[%w_.-]+") or "sh") == old then return end
    local name, count = called, 1
    while called_so(name, HOME) ~= nil do
      count = count + 1
      name = called .. tostring(count)
    end
    window.tag = window.tag:gsub("^%s*%S+", (name:gsub("%%", "%%%%")), 1)
    tagged(window)
  end
  if again ~= true then going.ran(window, if window == from then typed else line end) end
  if window ~= from then from.output = window.id end
  if window.running ~= nil then stop(window) end
  going.begun = window.id
  -- If the person ran the line and output follows soon, the page scrolls to it.
  if by_person then going.spoke = Clock.monotonic_ns() end
  if by_person and window ~= from then
    window.goes = Clock.monotonic_ns()
    window.led = if going.asker == "" and going.asked == going.acts then going.acts else nil end
    if window.waits == nil then tell({ kind = "came", id = window.id }) end
  end
  -- A line that starts again keeps the window where the person ran it.
  window.asker = if again == true then window.asker or from.id elseif from.windows == nil then from.id else "" end
  window.word = if quiet and by_person then true else nil end
  local env = shell_env(cwd, window.id, if window.asker ~= "" then window.asker! else from.id end)
  if line ~= typed then env["OLDPWD"] = cwd_before end
  -- The values of the window's forms are variables of the shell.
  for name, value in pairs(values or {}) do
    local word = name:gsub("[^%w_]", "_")
    if word:find("^[%a_]") ~= nil then env[word] = tostring(value) end
  end
  -- A shell takes longer to start than most apps, so a line that is only an app and its words starts without one.
  local argv, there: mut {string}, string = { assert(Proc.executable()) }, cwd
  local plain = Own.plain(line, Words.has(line:match("^%S+") or ""))
  -- The folder of a new file can be missing. A word does not need it, and the shell reports it for the others.
  if plain ~= nil and (quiet or Fs.stat(cwd) ~= nil) then
    local program = Own.app(plain[1]!)
    there = Own.base(program)
    argv[#argv + 1] = program
    for i = 2, #plain do
      argv[#argv + 1] = plain[i]!
    end
    env["PWD"], env["OLDPWD"], env["FROM"] = there, cwd, if Fs.stat(cwd) ~= nil then cwd else "" end
  else
    argv = { argv[1]!, "sh", "-c", assert(env["COMMANDS"]) .. Lines.listing(line) }
  end
  local started = Clock.monotonic_ns()
  local handle, why = Child.start(argv,
    { cwd = there, env = env, stdin = if input == nil then "null" else nil end, input = input, stdout = "stream", stderr = "stdout", timeout_ns = Child.FOREVER })
  -- A program that takes lines keeps its text when it restarts, as an agent keeps its transcript.
  Console.ends(window)
  if window.ran ~= line then
    window.input, window.console, window.folder, window.compose, window.link, window.fixed = nil, nil, nil, nil, nil, nil
  end
  if window.console == nil then
    window.folder = if cwd:find("[%s|]") ~= nil then cwd else nil end
  end
  window.ran = line
  if window.input ~= true and window.console == nil and window.compose ~= true then
    window.steps, window.undone = nil, nil
    if window.rendered or window.body == "" then set_body(window, "") else window.old = true end
  end
  if handle == nil then
    appear(window)
    going.printed(window, tostring(why) .. "\n")
    return
  end
  going.children[handle.pid] = true
  window.running, window.rendered, window.begins = handle, false, true
  if window.records ~= nil then
    window.records = nil
    told_status(window)
  end
  window.rest = nil
  stated(window)
  listed()
  going.log(window, "state")
  Poll.spawn(function()
    if Clock.sleep(Clock.ms(300)) ~= nil and window.running == handle and window.begins == true then
      window.begins = nil
      if parts[window.id] == window then stated(window) end
      -- The old text does not stay under a program that works for longer.
      if Clock.sleep(Clock.ms(700)) ~= nil and window.running == handle and window.old == true then
        set_body(window, "")
      end
    end
  end)
  -- The window of a running command stays hidden, but the person can find it in List and stop it. The window appears when the command prints or
  -- draws something.
  Poll.spawn(function()
    if Clock.sleep(Clock.seconds(1)) ~= nil and window.running == handle and window.waits ~= nil and window.away ~= true then
      hide(window, true)
    end
  end)
  Poll.spawn(function()
    local out = assert(handle.stdout_stream)
    local first, came = true, false
    while true do
      local data = out:read(65536)
      if data == nil or data == false then break end
      if not came then
        came = true
        Speed.took("output", line, started, false)
      end
      if parts[window.id] ~= nil and window.running == handle then
        local parsed = State.read(window.rest or "", data)
        window.rest = parsed.rest
        if parsed.text ~= "" then
          if first then rename() end
          first = false
          if window.away ~= true or window.quiet == true then appear(window) end
          going.printed(window, parsed.text)
        end
        going.reported(window, parsed.reports)
      end
    end
    local result = handle:wait()
    going.children[handle.pid] = nil
    -- A program that `Stop` or `Del` ended (130), or that ends with this one, has not failed.
    local status = if result ~= nil then Child.shell_status(result) else 1 end
    Speed.took("command", line, started, status ~= 0 and status ~= 130 and not going.over)
    if window.running ~= handle then return end
    window.running, window.asks, window.stops, window.begins = nil, nil, nil, nil
    Console.ends(window)
    if parts[window.id] == nil then return end
    if window.old == true then set_body(window, "") end
    -- The start of a report that did not come is output.
    if #(window.rest or "") > 0 and #window.rest! < 7 then
      appear(window)
      going.printed(window, window.rest!)
    end
    if window.records ~= nil then State.ended(window.records!) end
    -- A result stays until the person has seen it, so its window stays too.
    local left = #(window.records or {}) > 0
    if left then appear(window) end
    if window.status ~= nil or window.records ~= nil then
      window.status = nil
      told_status(window)
    end
    happened(window, { kind = "ended" })
    if status ~= 0 and not ((window.input == true or window.console ~= nil or window.compose == true) and status == 130) then
      appear(window)
      going.printed(window, "exit " .. tostring(status) .. "\n")
    end
    if window.waits ~= nil then
      -- The command had no output, so remove its hidden window.
      parts[window.id] = nil
      if window.away == true then listed() end
      going.unkept = true
      going.stir()
      return
    end
    if window ~= from and window.body == "" and status == 0 and window.input ~= true and window.console == nil and window.compose ~= true and #window.followers == 0 and not left then
      -- The old output is removed, and there is no new output.
      close(window)
      return
    end
    stated(window)
  end)
end

--- A press that waits for the plumber.
local record Press
  text: string
  window: string
  person: boolean
  --- The name at the mouse.
  word?: string
  --- The byte of the text that was clicked, if the page can search for the text instead.
  at?: integer
  --- The whole line that was clicked, in the output of a program.
  line?: string
end
local presses: Channel.Queue<Press>? = nil

local function plumb(from: Part, rest: string, at?: integer, word?: string, line?: string)
  local _, _ = assert(presses):try_send({ text = rest, window = from.waits or from.id, person = by_person, at = at, word = word, line = line })
end

--- Returns the selection of the page in a window, or an empty range at the cursor or the end. A program does not use the selection of the person.
local function dot_of(window: Part): Edit.Range
  local none: {string: Json.Value} = {}
  local its = if by_person then window.selected or none else none end
  local start = Json.integer_of(its["start"])
  if start == nil then return { from = #window.body + 1, past = #window.body + 1 } end
  local from = Lines.byte(window.body, start) + 1
  return { from = from, past = math.max(from, Lines.byte(window.body, Json.integer_of(its["end"]) or start) + 1) }
end

--- Selects the bytes `at` on the page and scrolls to them.
local function shows(window: Part, at: Edit.Range)
  caught_up(window)
  Outline.open(window, at.from - 1)
  tell({ kind = "show", id = window.id, from = Lines.units(window.body, at.from - 1), to = Lines.units(window.body, at.past - 1), jump = by_person })
end

--- Returns a pattern for the words of `text`. Between two words it allows any space, and also the signs of Markdown if `rendered` is true. Returns nil
--- if there are too many words for a pattern.
local function pattern_of(text: string, rendered: boolean): string?
  local words: mut {string} = {}
  for word in text:gmatch("%S+") do
    words[#words + 1] = (word:gsub("%p", "%%%0"))
  end
  if #words == 0 or #words > 50 then return nil end
  return table.concat(words, if rendered then "[%s*_`~>]+" else "%s+" end)
end

--- Returns true if the whole of `found` is a match of `text`.
local function matches_at(found: string, text: string): boolean
  local pattern = pattern_of(text:lower(), true)
  return pattern ~= nil and found:lower():find("^" .. pattern .. "$") ~= nil
end

--- Returns the places of `text` in a window. If `text` has no capital letters, the search ignores case.
local function matches(window: Part, text: string): {Edit.Range}
  -- The target of a link does not show in a rendered text.
  local body = if window.rendered then window.body:gsub("%]%b()", function(link: string): string return "]" .. (" "):rep(#link - 1) end) else window.body end
  if text == text:lower() then body = body:lower() end
  local pattern = pattern_of(text, window.rendered)
  local out: mut {Edit.Range} = {}
  if text == "" then return out end
  local at = 1
  while true do
    local from, to = body:find(pattern or text, at, pattern == nil)
    if from == nil or to == nil then break end
    out[#out + 1] = { from = from, past = to + 1 }
    at = to + 1
  end
  return out
end

--- Selects the next occurrence of `text` after the byte `at`, or the first one if there is none after it. Returns false if the text does not occur
--- at any other position than `at`.
local function search(window: Part, text: string, at: integer): boolean
  local all = matches(window, text)
  local its = all[1]
  for _, one in ipairs(all) do
    if one.from > at then
      its = one
      break
    end
  end
  if its == nil then return false end
  window.sought = text
  shows(window, its)
  return its.from > at or its.past - 1 <= at
end

--- Highlights all matches of the words and selects one: the first from the start of the search, the `next` one after the selection, or the `last` one before
--- it. The status shows its number. Without words, no match is highlighted.
going.found = function(window: Part, words: string, how?: string)
  local body, all = window.body, matches(window, words)
  local ranges: mut {{integer}} = {}
  local byte, unit = 1, 0
  for i, one in ipairs(all) do
    if i > MOST.matches then break end
    local range: mut {integer} = {}
    for _, at in ipairs({ one.from, one.past }) do
      local gap = body:sub(byte, at - 1)
      unit = unit + Lines.units(gap, #gap)
      byte = at
      range[#range + 1] = unit
    end
    ranges[i] = range
  end
  tell({ kind = "finds", id = window.id, ranges = Json.array(ranges) })
  window.finds = if words == "" then nil else "no match" end
  if #all > 0 then
    local dot = dot_of(window)
    local n = if how == "last" then #all else 1 end
    local start = if how == "next" then dot.past else Lines.byte(body, going.typing(window).from) + 1 end
    for i, one in ipairs(all) do
      if how == "last" then
        if one.past <= dot.from then n = i end
      elseif one.from >= start then
        n = i
        break
      end
    end
    window.sought, window.finds = words, tostring(n) .. " of " .. tostring(#all)
    local its = assert(all[n])
    caught_up(window)
    Outline.open(window, its.from - 1)
    tell({ kind = "show", id = window.id, from = Lines.units(body, its.from - 1), to = Lines.units(body, its.past - 1) })
  end
  told_status(window)
end

--- Searches for the words after `Look` in the tag.
going.seeks = function(window: Part, how: string)
  going.found(window, Line.words(after_bar(window)) or "", how)
end

going.typing = function(part: Part?): Line.Line
  if part == nil then return going.bar end
  local line = part.line or Line.new(after_bar(part))
  part.line = line
  return line
end

--- Tells the host what the words in the tag are for. If `takes` is true, the cursor goes to the tag, or back to the text.
going.mode = function(part: Part?, takes: boolean)
  local line = going.typing(part)
  local how: string? = line.how
  if how == "list" then
    local now = going.picking
    if now == nil or now.id ~= (if part ~= nil then part.id else "page" end) then how = nil end
  elseif how == "words" and part ~= nil then
    local held = Json.string_of((part.selected or {})["text"]) or ""
    -- If nothing is selected and the program takes lines, they go to the program.
    if line.comment or held ~= "" or part.input ~= true then how = "comment" end
  end
  tell({ kind = "mode", id = if part ~= nil then part.id else "page" end, how = how, jump = takes })
end

--- Begins to take words for the text.
going.asks = function(window: Part, comment: boolean, id?: string)
  local line = going.typing(window)
  if line.how == "look" then going.found(window, "") end
  line:ask(after_bar(window), comment, id)
end

--- Ends the search or the words, and brings back the line from before. If `takes` is true, the cursor goes to the text.
going.unmode = function(window: Part, takes: boolean)
  local line = going.typing(window)
  local sought = line.how == "look"
  going.retag(window, String.trim((halves(window.tag))) .. " | " .. line:back())
  if sought then going.found(window, "") end
  going.mode(window, takes)
end

--- The person has changed the tag of a part, or of the page.
going.typed = function(part: Part?)
  local window = if part ~= nil and part.windows == nil then part else nil end
  local _, now = halves(if part ~= nil then part.tag else page_tag end)
  local change = going.typing(part):typed(now, window == nil or window.input == true)
  if window == nil or change == nil then return end
  if change == "end" then
    going.found(window, "")
  elseif change == "search" then
    going.seeks(window, "")
  end
  -- The host answers a new search with the place where it begins (`find AT`), and the search goes from there.
  if change ~= "search" then going.mode(window, false) end
end

--- The cursor has left the tag of a part, or of the page.
going.leaves = function(part: Part?)
  local id = if part ~= nil then part.id else "page" end
  local now, line = going.completing, going.typing(part)
  if now ~= nil and now.id == id and not now.body then going.completed() end
  if line.how == "list" then
    local _, _ = going.pick(part, "gone")
    return
  end
  if part == nil or part.windows ~= nil then return end
  if line.how == "look" then going.found(part, "") end
  -- The words of speech can still come.
  if part.listens ~= nil then return end
  local back = line:leave(after_bar(part))
  if back ~= nil then
    going.retag(part, String.trim((halves(part.tag))) .. " | " .. back)
    going.mode(part, false)
  end
end

--- Selects the next occurrence of the selection, or of the word at the cursor, or the previous one if `back` is true. If the selection is a match of
--- the last search, uses the words of that search.
going.nearest = function(window: Part, back: boolean)
  local line = going.typing(window)
  if line.how == "look" and not line.away then
    return going.seeks(window, if back then "last" else "next" end)
  end
  local dot, sought = dot_of(window), window.sought or ""
  local text = window.body:sub(dot.from, dot.past - 1)
  if text ~= "" and sought ~= "" and matches_at(text, sought) then text = sought end
  if text == "" then text = Units.name(window.body, dot.from) end
  if text == "" then return end
  if not back then
    search(window, text, dot.past - 1)
    return
  end
  local all = matches(window, text)
  local its = all[#all]
  for _, one in ipairs(all) do
    if one.past <= dot.from then its = one end
  end
  if its == nil then return end
  window.sought = text
  shows(window, its)
end

--- Replaces the bytes `at` of a window with `text`. The person can undo it, and sees where it is. A program that changes its own window only draws.
local function put_text(window: Part, body: string, at: Edit.Range)
  if going.asker ~= window.id then
    remember(window, body, false)
  else
    -- Earlier changes do not fit this text any more.
    window.steps, window.undone = nil, nil
  end
  if not prints(window) then window.changed = true end
  set_body(window, body)
  offer(window)
  happened(window, { kind = "body", typed = by_person })
  if by_person and at.past > at.from then
    shows(window, at)
  elseif going.asker ~= window.id then
    light(window, at.from, at.past - at.from)
  end
end

--- Runs a line of the shell that starts with `|`, `<` or `>`, as Acme does. The text `at` is the input of the line after `|` and `>`. The output of
--- the line after `|` and `<` replaces the text. If the line fails, the text stays.
local function piped(window: Part, line: string, at: Edit.Range): (true) | (nil, Failure)
  local how, rest = line:sub(1, 1), String.trim(line:sub(2))
  if rest == "" then
    return nil, Failure.new(how .. ": write a command after it, such as " .. how .. "sort")
  end
  local old = window.body:sub(at.from, at.past - 1)
  if how == ">" then
    shell(window, rest, prints(window), nil, old)
    return true
  end
  local cwd = window.folder or folder_of(window)
  local env = shell_env(cwd, window.id, window.id)
  local handle, why = Child.start({ assert(Proc.executable()), "sh", "-c", assert(env["COMMANDS"]) .. rest },
    { cwd = cwd, env = env, input = if how == "|" then old else "" end, stdout = "capture", stderr = "capture", timeout_ns = Child.FOREVER })
  if handle == nil then return nil, why end
  going.children[handle.pid] = true
  if window.running == nil then window.running = handle end
  stated(window)
  local person = by_person
  Poll.spawn(function()
    local result, lost = handle:wait()
    going.children[handle.pid] = nil
    if window.running == handle then window.running = nil end
    if parts[window.id] == nil then return end
    stated(window)
    by_person, going.asker = person, ""
    local status = if result ~= nil then Child.shell_status(result) else 1 end
    if result == nil or status ~= 0 then
      trouble(window, line .. ": " .. (if result == nil then tostring(lost) else String.as_utf8(result.stderr or "") .. "exit " .. tostring(status) end))
      return
    end
    if (result.stderr or "") ~= "" then trouble(window, String.as_utf8(result.stderr or "")) end
    if window.body:sub(at.from, at.past - 1) ~= old then
      trouble(window, line .. ": the text changed while the line ran, so the output was discarded")
      return
    end
    local new = String.as_utf8(result.stdout or "")
    -- A command ends its output with a line break, which a part of a line does not have.
    if old:sub(-1) ~= "\n" and at.past <= #window.body + 1 then new = new:gsub("\n$", "") end
    put_text(window, window.body:sub(1, at.from - 1) .. new .. window.body:sub(at.past), { from = at.from, past = at.from + #new })
  end)
  return true
end

--- Runs `words`, the text after `Edit`, on the text of a window.
local function edited(window: Part, words: string): (true) | (nil, Failure)
  local its, why = Edit.run(window.body, words, dot_of(window))
  if its == nil then return nil, why end
  if its.selects ~= nil then
    shows(window, its.selects!)
    return true
  end
  if its.line ~= nil and its.at ~= nil then return piped(window, its.line!, its.at!) end
  local first = assert(its.changes[1])
  put_text(window, Edit.apply(window.body, its.changes), { from = first.from, past = first.from + #first.text })
  return true
end

--- Returns the words of a command for the text of a window: a line that starts with `|`, `<` or `>`, or the text after `Edit`. Returns nil for any
--- other line.
local function text_command(line: string): string?
  return if line:find("^[|<>]") ~= nil then line else line:match("^Edit%s+(.+)$") end
end

--- Runs all views in one program, which is generated here with a `require` for each view. The file `~/views/NAME.tl` draws the blocks NAME. The
--- program starts with the first block, and restarts if a view changes.
local function viewing()
  local ROOT <const> = HOME .. "/.views"
  local running: Child.Handle? = nil
  local each: (function(): string?)? = nil
  local stamp = ""
  --- The error of each view that does not compile, by name.
  local broken: mut {string: string} = {}
  local function start(): (true) | (nil, string)
    assert(Fs.mkdirs(ROOT))
    for _, name in ipairs({ "lib", "views" }) do
      if Fs.lstat(ROOT .. "/" .. name) ~= nil then assert(Fs.remove(ROOT .. "/" .. name)) end
      assert(Fs.symlink(Own.path(name), ROOT .. "/" .. name))
    end
    local all: mut {string} = {}
    for name in pairs(views) do
      if broken[name] == nil then
        all[#all + 1] = "  " .. name .. ' = require("views.' .. name .. '"),\n'
      end
    end
    table.sort(all)
    assert(Fs.write(ROOT .. "/main.tl", 'local Views = require("lib.views")\nViews.serve({\n' .. table.concat(all) .. "})\n"))
    local handle, why = Child.start({ assert(Proc.executable()), "main.tl" }, { cwd = ROOT, stdin = "stream", stdout = "stream", stderr = "stdout", timeout_ns = Child.FOREVER })
    if handle == nil then return nil, tostring(why) end
    running, each = handle, Stream.lines(assert(handle.stdout_stream), 64 << 20):each()
    return true
  end
  local function ended()
    if running ~= nil then local _, _ = sys.kill(running!.pid, sys.SIGKILL) end
    running, each = nil, nil
  end
  --- Returns the result for one block, or the error.
  local function answer(name: string, text: string): ({string: Json.Value}) | (nil, string)
    for try = 1, 20 do
      if broken[name] ~= nil then return nil, broken[name] or "" end
      if running == nil then
        local ok, why = start()
        if ok == nil then return nil, why end
      end
      local handle, next_line = assert(running), assert(each)
      local _, _ = assert(handle.stdin_stream):write(assert(Json.encode({ name = name, text = text, zone = Shown.zone.name })) .. "\n")
      local slow = false
      local late = Poll.spawn(function()
        if Clock.sleep(Clock.seconds(10)) ~= nil then
          slow = true
          local _, _ = sys.kill(handle.pid, sys.SIGKILL)
        end
      end)
      local printed: mut {string} = {}
      while true do
        local line = next_line()
        if line == nil then break end
        local got_it, _ = Json.decode_object(line)
        if got_it ~= nil then
          late:cancel()
          return got_it
        end
        printed[#printed + 1] = line
      end
      late:cancel()
      ended()
      local said = table.concat(printed, "\n")
      if slow then return nil, "views/" .. name .. ".tl: the view was stopped after 10 seconds" end
      -- Leave out the view that does not compile, so that the others can draw.
      local found = false
      for bad in said:gmatch("views/([%w_]+)%.tl:%d") do
        if broken[bad] == nil then
          broken[bad], found = said, true
        end
      end
      -- One that ended without a word was stopped with the last page, and starts again.
      if not found and (said ~= "" or try > 1) then return nil, said end
    end
    return nil, "the program of the views did not start"
  end
  --- Reads the names of the views, and a value that changes if a view changes.
  local function look()
    local folder = Own.path("views")
    local names, _ = Fs.list(folder)
    local now: mut {string} = {}
    local there: mut {string: boolean} = {}
    for _, file in ipairs(names or {}) do
      local name = file:match("^([%a_][%w_]*)%.tl$")
      local text = if name ~= nil then Fs.read(folder .. "/" .. file) else nil end
      if name ~= nil and text ~= nil then
        there[name] = true
        now[#now + 1] = name .. "\n" .. text
      end
    end
    local parts_text, _ = Fs.read(Own.path("lib/parts.tl"))
    local all = table.concat(now, "\n") .. (parts_text or "")
    if all == stamp then return end
    local first = stamp == ""
    stamp, views, drawings, made_count, broken = all, there, {}, 0, {}
    going.stir()
    ended()
    if first then return end
    for _, one in pairs(parts) do
      if one.windows == nil then
        one.recent, one.page = nil, nil
        if one.rendered then drawn(one) end
      end
    end
  end
  look()
  local looking = Poll.spawn(function()
    Own.follow({ "views", "lib/parts.tl" }, look)
  end)
  local queue: Channel.Queue<true> = Channel.new({ capacity = 1, overflow = "drop_newest" })
  calls = queue
  -- Draw the blocks that appeared before this program ran.
  for _, one in pairs(parts) do
    if one.windows == nil and one.rendered then drawn(one) end
  end
  while true do
    local key, one = next(asked_for)
    if key == nil or one == nil then
      local more = queue:receive()
      if more == nil or more == false then break end
      continue
    end
    asked_for[key] = nil
    -- The zone can change before the answer is there.
    local its_key = Shown.zone.name .. "\n" .. one.name .. "\n" .. one.text
    local got_it, why = answer(one.name, one.text)
    local fault = if got_it == nil then why elseif got_it["error"] ~= nil then Json.string_of(got_it["error"]) or "" else nil end
    local its: Drawn = { html = "", values = {}, fields = {}, text = one.text }
    if fault ~= nil or got_it == nil then
      its = { html = '<pre class="fault">' .. Html.raw(Html.escape(tostring(fault))) .. "</pre><pre>" .. Html.raw(Html.escape(one.text)) .. "</pre>", values = {}, fields = {}, text = one.text }
    else
      local fields: mut {{string: Json.Value}} = {}
      for i, field in ipairs(Json.array_of(got_it["fields"]) or {}) do
        fields[i] = Json.object_of(field) or {}
      end
      its = { html = Json.string_of(got_it["html"]) or "", values = Json.object_of(got_it["values"]) or {}, fields = fields, text = one.text }
    end
    made_count = made_count + 1
    if made_count > 1000 then drawings, made_count = {}, 1 end
    drawings[its_key] = its
    local window = parts[one.window]
    if window ~= nil then
      local recent = window.recent or {}
      recent[one.at] = its
      window.recent = recent
      drawn(window)
    end
  end
  looking:cancel()
  ended()
end

--- Runs the plumber, which decides what each press means. The person's own version has priority over the original.
local function plumbing()
  local OWN <const>, FIRST <const> = Own.path("apps/plumb/main.tl"), Own.CAME .. "/apps/plumb/main.tl"
  local running: Child.Handle? = nil
  local lines: (function(): string?)? = nil
  local source = ""
  --- Sends `line` to the plumber at `path`, whose source is `now`, and returns its answer. Returns nil and the output of the plumber if there is no
  --- answer.
  local function said(path: string, now: string, line: string): (string) | (nil, string)
    if running == nil or source ~= now then
      if running ~= nil then local _, _ = sys.kill(running!.pid, sys.SIGKILL) end
      local handle, why = Child.start({ assert(Proc.executable()), path }, { cwd = Own.base(path), stdin = "stream", stdout = "stream", stderr = "stdout", timeout_ns = Child.FOREVER })
      if handle == nil then return nil, tostring(why) end
      running, source, lines = handle, now, Stream.lines(assert(handle.stdout_stream)):each()
    end
    local handle, each = assert(running), assert(lines)
    if line == "" then return "" end
    local _, _ = assert(handle.stdin_stream):write(line .. "\n")
    local late = Poll.spawn(function()
      if Clock.sleep(Clock.seconds(10)) ~= nil then
        local _, _ = sys.kill(handle.pid, sys.SIGKILL)
      end
    end)
    local printed: mut {string} = {}
    while true do
      local one = each()
      if one == nil then break end
      if one:match("^open ") ~= nil or one:match("^browse ") ~= nil or one:match("^run ") ~= nil or one == "" then
        late:cancel()
        return one
      end
      printed[#printed + 1] = one
    end
    late:cancel()
    running, lines = nil, nil
    return nil, table.concat(printed, "\n")
  end
  local function own(): string?
    local text, _ = Fs.read(OWN)
    return text
  end
  local first = assert(Fs.read(FIRST))
  -- Start the plumber before the first press, so that this press does not wait for the start.
  local _, _ = said(if own() ~= nil then OWN else FIRST end, own() or first, "")
  while true do
    local press = assert(presses):receive()
    if press == nil or press == false then break end
    local from = parts[press.window] or active_column()
    local line = assert(Json.encode({ text = press.text, word = press.word or press.text, window = from.id, name = name_of(from), folder = from.folder or folder_of(from) }))
    local mine = own()
    local answer, why = said(if mine ~= nil then OWN else FIRST end, mine or first, line)
    if answer == nil and mine ~= nil then
      trouble(from, why .. "\nThe original plumber handled this press instead of yours.")
      answer, why = said(FIRST, first, line)
    end
    by_person = press.person
    local verb, what = (answer or ("open " .. press.text)):match("^(%a+) (.+)$")
    local ok, unopened: true?, Failure? = true, nil
    if verb == "open" and what ~= nil then
      ok, unopened = open(from, what)
    elseif verb == "browse" and what ~= nil then
      tell({ kind = "browse", text = what })
    elseif verb == "run" and what ~= nil then
      shell(from, what)
    end
    if ok == nil and press.line ~= nil then
      -- A click on the text of a line such as `plan.md:8:- a map` goes to that place too.
      local place_there = Lines.address(press.line!, function(name: string): boolean
        local its, _ = Fs.status(place(name, name_of(from)))
        return its ~= nil and not its.is_dir
      end, true)
      if place_there ~= nil then
        ok, unopened = open(from, place_there)
      end
    end
    if ok == nil and (press.at == nil or (not search(from, press.text, press.at!) and press.text:find(":%d") ~= nil)) then
      trouble(from, tostring(unopened))
    end
  end
end

--- Sets the line after the bar of a tag.
local function set_line(window: Part, line: string)
  -- The words of a comment on the text stay in the tag, and the line comes back after them.
  if window.compose == true and going.typing(window).how ~= nil then
    going.typing(window).kept = line
    going.stir()
    return
  end
  local left = halves(window.tag)
  window.tag = left .. "| " .. line
  going.typing(window):put(line)
  tagged(window)
end

--- Queues `event` for the program of `window`, and restarts that program if it has ended.
local function wake(window: Part, event: {string: Json.Value})
  -- The program can belong to another window, and it has then already received the event.
  if window.ran == nil then return end
  local waiting = window.waiting or {}
  local line = assert(Json.encode(event))
  waiting[#waiting + 1] = line
  window.waiting = waiting
  if window.running == nil then shell(window, window.ran or "", nil, nil, nil, true) end
end

--- Sends the program of a console a line. `typed` says whether it is a part of the text already.
function Console.enters(window: Part, line: string, typed: boolean)
  local event: {string: Json.Value} = { kind = "line", text = line, typed = typed }
  if by_person then
    going.spoke = Clock.monotonic_ns()
    window.typed_at = going.spoke
  end
  window.entered = window.entered or Past.new()
  for one in line:gmatch("[^\n]+") do
    -- A line above the last one runs again with its prompt.
    Past.add(window.entered!, String.trim(if typed then one else one:gsub("^[$>] ", "") end))
  end
  if window.cons ~= nil then
    if not typed then Console.sends(window, line) end
    return
  end
  if not happened(window, event) then wake(window, event) end
end

--- Handles the change that the person made in a console, which now has the body `body`. `lines` is the number of lines that Enter or a paste ended. Without
--- it, only one line break is Enter: a longer text can be one that the browser returned after an undo, and must not run.
function Console.typed(window: Part, body: string, lines?: integer)
  local count = lines or if Updates.difference(window.body, body).now == "\n" then 1 else 0 end
  local start = Console.start(window, body)
  Console.moved(window, body)
  window.body = body
  local past = assert(window.console)
  local cons = window.cons
  if cons ~= nil then
    start = cons:draft(past)
    past = #(body:match("^.*\n") or "")
    if cons.hold then return end
  end
  if count == 0 or past <= start then return end
  local text = body:sub(start + 1, past - 1)
  if cons ~= nil then
    window.steps, window.undone = nil, nil
    Console.enters(window, text, true)
    cons:send(past, false)
    return
  end
  local _, breaks = text:gsub("\n", "")
  for _ = count, breaks do
    text = text:gsub("^[^\n]*\n", "")
  end
  -- `Undo` cannot take back a line that runs.
  window.steps, window.undone = nil, nil
  Console.enters(window, text, true)
end

--- Formats a selection for a program: the address, the selected text as a quote, and the person's `words` about it, if there are any.
local function quoted_of(window: Part, what: {string: Json.Value}): string
  local words, chosen = Json.string_of(what["words"]) or "", String.trim(Json.string_of(what["text"]) or "")
  local folder = folder_of(window)
  local name = if name_of(window) == "" then window.id else seen_from(place(name_of(window)), folder) end
  local start, past = Json.integer_of(what["start"]), Json.integer_of(what["end"])
  local out = "[" .. name .. "](<./" .. name .. ">)\n"
  if start ~= nil and past ~= nil then
    local from, to = Lines.byte(window.body, start) + 1, Lines.byte(window.body, past)
    local lines = Lines.between(window.body, from, to)
    out = "[" .. name .. ":" .. lines .. "](<./" .. name .. ":" .. lines .. Fragment.make(window.body, from, to, is_markdown(name)) .. ">)\n"
  end
  if chosen ~= "" then
    out = out .. "\n> " .. chosen:gsub("\n+", "\n> ") .. "\n"
  end
  if words ~= "" then out = out .. "\n" .. words .. "\n" end
  return out
end

--- Returns the names that a person can say in a window: its files, the windows, the commands, and names in the visible texts.
local function said_names(window: Part): Heard.Names
  local names: mut {string: string} = {}
  local _ = Heard.own(names, going.words)
  for _, one in pairs(parts) do
    Heard.add(names, (halves(one.tag)))
  end
  local files, _ = Fs.list(folder_of(window))
  for _, name in ipairs(files or {}) do
    Heard.add(names, name)
  end
  Heard.add(names, window.body:sub(-MOST.said))
  for _, one in pairs(parts) do
    if one ~= window and one.windows == nil then Heard.add(names, one.body:sub(-MOST.said)) end
  end
  return names
end

--- `talk WHERE` starts speech input in the window. WHERE is JSON from the page:
--- - `body`: whether typed text would go into the body
--- - `start` and `end`: the selection there
--- - `fresh`: whether the line after the bar has not run yet
---
--- Without WHERE, the page must start to listen.
local function talk(window: Part, rest: string): (true) | (nil, Failure)
  if rest == "" then
    tell({ kind = "talk", id = window.id })
    return true
  end
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local in_body, sends, asking = what["body"] == true, "", going.typing(window).how == "words"
  if in_body then
    if is_free(window) then sends = "[↑](!Send \"Send\")" end
  else
    sends = if asking then "[+](!Enter \"Comment\")" elseif window.input == true then "[↑](!Enter \"Send\")" else "[►](!Enter \"Run\")" end
  end
  window.talks, window.listens = Heard.STATES["starting"], sends
  told_status(window)
  if in_body then
    local body = window.body
    local start, past = Lines.byte(body, Json.integer_of(what["start"]) or 0), Lines.byte(body, Json.integer_of(what["end"]) or 0)
    going.saying = { window = window, in_body = true, before = body:sub(1, start), after = body:sub(past + 1), was = body, now = body, prose = is_free(window) or is_markdown(name_of(window)), names = said_names(window) }
    return true
  end
  local line = if what["fresh"] == true then after_bar(window) else "" end
  going.saying = { window = window, in_body = false, before = line, after = "", was = "", now = after_bar(window), prose = asking or window.input == true, names = said_names(window) }
  return true
end

--- Ends the speech in a window.
local function unheard(window: Part)
  local one = going.saying
  if one ~= nil and one.window == window then
    going.saying = nil
    if one.in_body and window.body == one.now and one.now ~= one.was then
      -- The speech so far is one change for `Undo`.
      window.body = one.was
      remember(window, one.now, false)
      window.body = one.now
      if not prints(window) then window.changed = true end
      stated(window)
    end
  end
  window.talks, window.listens = nil, nil
end

--- `heard WORDS` receives the speech recognized so far as JSON: `text`, and `last` if it is complete.
local function words_came(window: Part, rest: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local one, last = going.saying, what["last"] == true
  if one == nil or one.window ~= window then
    -- An action of the page can wait for the last words.
    if last then tell({ kind = "hush", how = "now" }) end
    return true
  end
  if one.now ~= (if one.in_body then window.body else after_bar(window) end) then
    unheard(window)
    told_status(window)
    tell({ kind = "hush", how = "now" })
    return true
  end
  local text = Heard.mend(String.trim(String.as_utf8(Json.string_of(what["text"]) or "")), one.names, one.prose)
  local gap = if text ~= "" and one.before ~= "" and one.before:find("%s$") == nil then " " else "" end
  local tail = if text ~= "" and one.after:find("^[%w\128-\255]") ~= nil then " " else "" end
  local whole = if text == "" then (if one.in_body then one.was else one.now end) else one.before .. gap .. text .. tail .. one.after end
  one.now = whole
  if one.in_body then
    if last then
      -- The whole speech is one change for `Undo`.
      window.body = one.was
      remember(window, whole, false)
      if whole ~= one.was and not prints(window) then window.changed = true end
    end
    if window.body ~= whole or last then set_body(window, whole) end
    if last then
      stated(window)
      colored(window)
      happened(window, { kind = "body", typed = true })
    end
  elseif whole ~= after_bar(window) then
    set_line(window, whole)
  end
  local past = #one.before + #gap + #text
  if not last then
    -- The line stands at the end of the tag.
    local all, ahead = if one.in_body then whole else window.tag end, if one.in_body then 0 else #window.tag - #whole end
    if one.in_body then Outline.open(window, past) end
    tell({ kind = "spoken", id = window.id, body = one.in_body, from = Lines.units(all, ahead + past - #text), to = Lines.units(all, ahead + past) })
  end
  if last then
    going.saying = nil
    window.talks = if text ~= "" and not one.in_body then window.listens else nil end
    window.listens = nil
    if one.in_body then Outline.open(window, past) end
    -- `said` moves the cursor. The status, which says that the speech is over, comes after it, so that a later selection of the person stays.
    tell({ kind = "said", id = window.id, body = one.in_body, to = Lines.units(whole, past) })
    told_status(window)
  end
  return true
end

--- Undoes the last change of the body, or redoes it if `again` is true.
local function undo(window: Part, again: boolean): (true) | (nil, Failure)
  local from, to = window.steps or {}, window.undone or {}
  if again then from, to = to, from end
  local step = table.remove(from)
  if step == nil then return true end
  local old, new = step.now, step.was
  if again then old, new = new, old end
  if window.body:sub(step.at, step.at + #old - 1) ~= old then
    -- A program replaced the text.
    window.steps, window.undone = nil, nil
    offer(window)
    return nil, Failure.new((if again then "Redo" else "Undo" end) .. ": a program has changed that text since")
  end
  to[#to + 1] = { at = step.at, was = step.was, now = step.now, typed = 0, from = step.from, to = step.to }
  window.steps, window.undone = if again then to else from end, if again then from else to end
  local name = if again then step.to else step.from end
  if name ~= nil then
    window.tag = name .. (window.tag:match("^%s*%S+(.*)$") or " | ")
    tagged(window)
    going.holds(window, name)
  end
  set_body(window, window.body:sub(1, step.at - 1) .. new .. window.body:sub(step.at + #old))
  if not prints(window) then
    local saved = if name_of(window) ~= "" then got(name_of(window), window.order) else nil end
    window.changed = saved ~= window.body
  end
  stated(window)
  light(window, step.at, #new)
  happened(window, { kind = "body", how = if again then "redo" else "undo" end, was = old, now = new })
  return true
end

--- The window whose program the person last talked to.
local spoken = ""

going.linked = function(window: Part): (string, Part?)
  -- During a search or a comment, the words in the tag are others. The line from before comes back.
  local named = if window.compose == true and going.typing(window).how ~= nil then going.typing(window).kept else after_bar(window) end
  local there = if named ~= "" then window_of(named, name_of(window)) else nil end
  return named, if there ~= nil and there.input == true then there else nil end
end

going.links = function(window: Part)
  if window.compose ~= true then return end
  local named, there = going.linked(window)
  if there ~= nil then window.link = named end
end

--- Returns the window whose program receives a text of `window`: the one named in the line of its tag, else the one that the person last talked
--- to, else the last one that takes lines. A window with `compose` sends only to the one that its tag names.
local function reader(window: Part): Part?
  local _, there = going.linked(window)
  if there ~= nil then return there end
  if window.compose == true then return nil end
  local last = parts[spoken]
  if last ~= nil and last.input == true then return last end
  local found: Part? = nil
  for _, column in ipairs(columns) do
    for _, one in ipairs(column.windows or {}) do
      if one.input == true then found = one end
    end
  end
  return found
end

--- Shows the receiver at the right of each tag that contains `Send`.
local function addressed()
  for _, one in pairs(parts) do
    if one.windows ~= nil or (one.ran ~= nil and one.compose ~= true) or (not is_free(one) and (" " .. halves(one.tag) .. " "):find(" Send ", 1, true) == nil) then
      continue
    end
    local to = reader(one)
    local named = going.linked(one)
    local status = if to ~= nil then "to [" .. called_by(to, one.id) .. "](<" .. called_by(to, one.id) .. ">)" elseif one.compose == true and named ~= "" then "`" .. named:gsub("`", "") .. "` takes no text" else "" end
    if status ~= (one.status or "") then
      one.status = status
      told_status(one)
    end
  end
end

--- Sends a text to the program that reads the person's input, such as an agent:
--- - what the person has selected
--- - otherwise the line after the bar, if the program of this window takes lines, or the whole text
---
--- A text that belongs only to the person loses these words in the same step. What the person types before the page knows that belongs to the next message
--- (lib/updates.tl). If `now` is true, the program must stop its current work and handle this text first.
local function send(from: Part, now: boolean): (true) | (nil, Failure)
  local held = if by_person then from.selected else nil end
  local what = if held ~= nil and String.trim(Json.string_of(held["text"]) or "") ~= "" then held else nil end
  local takes = from.input == true and what == nil
  local text = if what ~= nil then quoted_of(from, what) elseif takes then after_bar(from) else fresh(from.body, name_of(from)) end
  --- The remaining text of a window that belongs only to the person, and the position of the cursor after a selection.
  local left, at = "", 0
  if what ~= nil then
    local dot = dot_of(from)
    at = dot.past
    if is_free(from) then
      text = fresh(from.body:sub(dot.from, dot.past - 1), name_of(from))
      left, at = from.body:sub(1, dot.from - 1) .. from.body:sub(dot.past), dot.from
    end
  end
  text = String.trim(text)
  if text == "" then return true end
  local to = if takes then from else reader(from) end
  if to == nil and from.compose == true then
    local named = going.linked(from)
    return nil, Failure.new("Send: " .. (if named ~= "" then named .. " takes no text. Write" else "write" end) .. " the name of an agent after the bar, or press Tab there")
  end
  if to == nil then
    return nil, Failure.new("Send: there is no agent to receive this. Type Claude, Gemini or Agent in a tag, and press Enter")
  end
  local event: mut {string: Json.Value} = { kind = "line", text = text }
  if now then event["now"] = true end
  if not takes then event["of"] = called_by(from, to.id) end
  if is_free(from) then
    remember(from, left, false)
    set_body(from, left)
    offer(from)
  elseif what == nil and not takes then
    event["text"] = "[" .. called_by(from, to.id) .. "](<" .. called_by(from, to.id) .. ">)\n\n" .. text
  end
  if what ~= nil then
    -- Nothing is selected any more, and the cursor is where the selection was.
    from.selected = nil
    tell({ kind = "select", id = from.id, from = Lines.units(from.body, at - 1), to = Lines.units(from.body, at - 1) })
  end
  if not happened(to, event) then wake(to, event) end
  tell({ kind = "latest", id = to.id })
  return true
end

--- The `ctl` commands of a window, by their first word.
local WINDOW <const>: {string: function(window: Part, rest: string): (true) | (nil, Failure)} = {
  talk = talk,
  heard = words_came,
  -- `hears STATE` says how the speech goes ([`lib.heard.STATES`]), and `talks TEXT` why there is none.
  hears = function(window: Part, rest: string): (true) | (nil, Failure)
    local words = Heard.STATES[rest]
    if words == nil then
      return nil, Failure.new("hears: `" .. rest .. "` is no state of a speech")
    end
    window.talks = words
    told_status(window)
    return true
  end,
  talks = function(window: Part, rest: string): (true) | (nil, Failure)
    window.talks = if rest == "" then nil else rest end
    told_status(window)
    return true
  end,
  -- `quiet` ends the speech in the window. The words that came stay.
  quiet = function(window: Part): (true) | (nil, Failure)
    unheard(window)
    told_status(window)
    return true
  end,
  -- `level N...` moves the sound wave in the tag. Each number is between 0 and 1.
  level = function(window: Part, rest: string): (true) | (nil, Failure)
    local levels: mut {number} = {}
    for word in rest:gmatch("%S+") do
      local level = tonumber(word)
      if level == nil then return nil, Failure.new("level: `" .. word .. "` is not a number") end
      levels[#levels + 1] = level
    end
    tell({ kind = "level", id = window.id, levels = levels })
    return true
  end,
  hush = function(_: Part): (true) | (nil, Failure)
    tell({ kind = "hush" })
    return true
  end,
  map = function(_: Part, _: string): (true) | (nil, Failure)
    tell({ kind = "map" })
    return true
  end,
  edit = function(window: Part, rest: string): (true) | (nil, Failure)
    if rest ~= "" then return edited(window, rest) end
    window.rendered = false
    stated(window)
    return true
  end,
  select = click,
  reach = reach,
  -- `tap AT` is a tap of a finger on the selection, or the second of two quick taps. On the selection, it selects the next larger unit, and otherwise the
  -- word at AT.
  tap = function(window: Part, rest: string): (true) | (nil, Failure)
    local at, its = numbers(rest)[1], window.selected or {}
    if at == nil then
      return nil, Failure.new("tap: the position is missing. Write a line such as `tap 120`")
    end
    local from, past = Json.integer_of(its["start"]) or 0, Json.integer_of(its["end"]) or 0
    if from < past and at >= from and at <= past then
      return larger(window, ("%d %d"):format(from, past), true)
    end
    if String.trim(window.body) == "" then
      -- The page waits for an answer to each tap.
      selects(window, { from = 1, past = 1, level = 2 })
      return true
    end
    return click(window, ("%d 2"):format(at))
  end,
  -- `fold AT` collapses the section of the heading at a position, or opens it, and `fold AT all` does so with all of its level.
  fold = function(window: Part, rest: string): (true) | (nil, Failure)
    Outline.of(window):turn(Lines.byte(window.body, numbers(rest)[1] or 0) + 1, String.ends_with(rest, " all"))
    going.unkept = true
    Outline.sent(window)
    return true
  end,
  -- `reveal AT` opens the sections that hide a position.
  reveal = function(window: Part, rest: string): (true) | (nil, Failure)
    Outline.open(window, Lines.byte(window.body, numbers(rest)[1] or 0))
    return true
  end,
  more = larger,
  less = function(window: Part): (true) | (nil, Failure)
    smaller(window)
    return true
  end,
  -- `dot WHAT` is the same as `held WHAT`, from a host whose active window this program has named. What the host wrote for the last window meanwhile
  -- made that one active again here. If the program has named another window since, the `dot` of that one comes too.
  dot = function(window: Part, rest: string): (true) | (nil, Failure)
    local ok, why = going.selects(window, rest)
    if ok == nil then return nil, why end
    if going.named == window.id then going.chooses(window) end
    return true
  end,
  -- `held WHAT` reports the selection of the page.
  held = function(window: Part, rest: string): (true) | (nil, Failure)
    return going.selects(window, rest)
  end,
  -- `find AT` begins a search from the first word after AT. The words are those after `Look` in the tag, now or as soon as the host has written them.
  find = function(window: Part, rest: string): (true) | (nil, Failure)
    local line = after_bar(window)
    going.typing(window):look(line, numbers(rest)[1] or 0)
    going.mode(window, false)
    if Line.words(line) ~= nil then going.seeks(window, "") end
    return true
  end,
  -- `words WHAT` begins to take the words in the tag for the text. WHAT is JSON: `comment`, if they are a comment in any case, and the `id` of the comment
  -- that they answer.
  words = function(window: Part, rest: string): (true) | (nil, Failure)
    local what, why = Json.decode_object(rest)
    if what == nil then return nil, why end
    going.asks(window, what["comment"] == true, Json.string_of(what["id"]))
    going.mode(window, false)
    return true
  end,
  -- `look AT` follows the word at a position, or the selection if it contains the position. The plumber decides what the word means. If it names no
  -- file, the page goes to its next occurrence. `look AT again` is another click at the same spot of the page, which now shows another part of the
  -- text: it goes to the next occurrence of the word that was searched for. Without AT, only looks for the next occurrence of the selection.
  look = function(window: Part, rest: string): (true) | (nil, Failure)
    local dot = dot_of(window)
    local text = window.body:sub(dot.from, dot.past - 1)
    local sought = window.sought or ""
    local same = text ~= "" and (text:lower() == sought:lower() or (sought ~= "" and matches_at(text, sought)))
    if rest == "" or (rest:find("again", 1, true) ~= nil and same) then
      going.nearest(window, false)
      return true
    end
    local at = Lines.byte(window.body, numbers(rest)[1] or 0) + 1
    local line = if prints(window) then window.body:match("[ \t]*([^\n]*)", Lines.start(window.body, Lines.at(window.body, at))) else nil end
    if at >= dot.from and at < dot.past then
      plumb(window, String.trim(text), dot.past - 1, nil, line)
      return true
    end
    local name = Units.name(window.body, at)
    if name ~= "" then plumb(window, name, at, Units.dotted(window.body, at), line) end
    return true
  end,
  -- `next` and `previous` select another occurrence of the selection.
  next = function(window: Part): (true) | (nil, Failure)
    going.nearest(window, false)
    return true
  end,
  previous = function(window: Part): (true) | (nil, Failure)
    going.nearest(window, true)
    return true
  end,
  -- For the apps in mac/ and ios/: a click on a time shows the full time in its place. Another click shows the time since then. The page shows it in a
  -- box (times.js).
  whole = function(_: Part, rest: string): (true) | (nil, Failure)
    Shown.whole[rest] = Shown.whole[rest] ~= true
    told_times(rest)
    return true
  end,
  view = function(window: Part): (true) | (nil, Failure)
    window.rendered = true
    stated(window)
    return true
  end,
  get = function(window: Part): (true) | (nil, Failure) return get(window) end,
  put = function(window: Part): (true) | (nil, Failure) return put(window) end,
  undo = function(window: Part): (true) | (nil, Failure) return undo(window, false) end,
  redo = function(window: Part): (true) | (nil, Failure) return undo(window, true) end,
  stop = function(window: Part): (true) | (nil, Failure)
    -- A program that wrote `stops` handles the event itself and continues to run.
    if window.stops ~= true or not happened(window, { kind = "stop" }) then stop(window) end
    return true
  end,
  del = function(window: Part): (true) | (nil, Failure)
    close(window)
    return true
  end,
  -- `sort COLUMN` sorts the files in the window of a folder.
  sort = function(window: Part, rest: string): (true) | (nil, Failure)
    if not going.lists(name_of(window)) then
      return nil, Failure.new("Sort: this window does not show a folder")
    end
    local order = Folder.turned(window.order or "name", rest)
    if order == nil then
      return nil, Failure.new("Sort: there is no column " .. rest .. ". Write size, changed or name")
    end
    window.order = order
    return get(window)
  end,
  -- `seen` reports that the person went to the window, which showed a result.
  seen = function(window: Part): (true) | (nil, Failure)
    if State.seen(window.records or {}, window.running ~= nil) then
      going.stated(window)
      going.log(window, "state")
    end
    return true
  end,
  hide = function(window: Part): (true) | (nil, Failure)
    hide(window)
    return true
  end,
  -- `drop ID Y` is the end of a drag of the window by its handle: into the column ID, Y points below the first window in view there.
  drop = function(window: Part, rest: string): (true) | (nil, Failure)
    local into, y = rest:match("^(%w+) (%S+)$")
    return going.dropped(window, going.column(into or ""), tonumber(y) or 0)
  end,
  -- `divide SIZE` gives the window above SIZE points of the space of both.
  divide = function(window: Part, rest: string): (true) | (nil, Failure)
    return going.divided(window, tonumber(rest) or 0)
  end,
  -- `move N` moves the window to the column with the number or the id N. The number after the last column makes a new one, which stays out of view if
  -- the page is full. `move ID N` moves it to the place N, from 1, among the other windows of that column.
  move = function(window: Part, rest: string): (true) | (nil, Failure)
    local into, rank = rest:match("^(%w+) (%d+)$")
    if into ~= nil and rank ~= nil then
      return going.placed(window, going.column(into), math.tointeger(tonumber(rank)) or 0)
    end
    local spot, named = Lines.spot(rest), going.column(rest)
    local n, at = spot.column, spot.at
    if named ~= nil then at = nil end
    local column = named or (if n == nil then column_of(window) else columns[n] end)
    -- A letter after the last window means the end, but `to` is a word.
    if named == nil and ((n == nil and at == nil) or (at ~= nil and at > 26 and (column == nil or at > #column.windows!))) then
      return nil, Failure.new("Move: write a place, such as 3 for a column, b for a window, or 3b for both")
    end
    local from = column_of(window)
    local to = column or new_column()
    if to == from then
      if at == nil then return true end
      -- In its own column, a window keeps its size.
      local all = assert(to.windows)
      going.rank(all, window, if index_of_part(all, window) < at then at - 1 else at end)
    else
      take(assert(from.windows), window)
      if at == nil then put_in(to, window) else going.put_at(to, window, at) end
    end
    laid()
    return true
  end,
  swap = function(window: Part, rest: string): (true) | (nil, Failure)
    local spot = Lines.spot(rest)
    local n, at = spot.column, spot.at
    local from = column_of(window)
    if n ~= nil and at == nil then return going.swaps(from, n) end
    local to = if n ~= nil then columns[n] else from end
    local other = if to ~= nil and at ~= nil then to.windows![at] else nil end
    if other == nil then
      return nil, Failure.new("Swap: write the place of a window, such as 3b, or the number of a column")
    end
    -- Each takes the place and the size of the other one.
    local mine, its = assert(from.windows), assert(assert(to).windows)
    local here, there = index_of_part(mine, window), index_of_part(its, other)
    going.puts(mine, here, other)
    going.puts(its, there, window)
    window.size, other.size = other.size, window.size
    laid()
    return true
  end,
  show = function(window: Part): (true) | (nil, Failure)
    appear(window)
    grow(column_of(window), window)
    laid()
    tell({ kind = "came", id = window.id })
    focus(window)
    return true
  end,
  new = begin,
  -- Scrolls to the start of the text. The page does not follow the output then.
  top = function(window: Part): (true) | (nil, Failure)
    tell({ kind = "top", id = window.id })
    return true
  end,
  -- `clean` and `dirty` say whether the text has unsaved changes.
  clean = function(window: Part): (true) | (nil, Failure)
    window.changed = false
    stated(window)
    offer(window)
    return true
  end,
  dirty = function(window: Part): (true) | (nil, Failure)
    window.changed = true
    stated(window)
    offer(window)
    return true
  end,
  -- Puts the cursor at the end of the tag, or of the text of a console, if the person started the program of this window just now.
  cursor = function(window: Part): (true) | (nil, Failure)
    if Clock.monotonic_ns() - (going.spoke or -Clock.seconds(5)) < Clock.seconds(5) then
      tell({ kind = if window.compose == true then "focus" else "cursor" end, id = window.id })
    end
    return true
  end,
  open = function(window: Part, rest: string): (true) | (nil, Failure)
    return open(window, rest)
  end,
  plumb = function(from: Part, rest: string): (true) | (nil, Failure)
    -- A page of the documentation that opens soon after the person ran a line is an answer to that line, so `Back` returns from it.
    if Docs.holds(rest) and Clock.monotonic_ns() - (going.spoke or -Clock.seconds(5)) < Clock.seconds(5) then
      by_person = true
    end
    plumb(from, rest)
    return true
  end,
  send = function(window: Part): (true) | (nil, Failure)
    local cons = window.cons
    if cons ~= nil and cons.hold then
      local at = cons:draft(assert(window.console))
      if String.trim(window.body:sub(at + 1)) == "" then return true end
      if not String.ends_with(window.body, "\n") then
        Console.puts(window, #window.body + 1, "", "\n", true)
        sent_body(window, "\n")
      end
      window.steps, window.undone = nil, nil
      cons:send(#window.body, true)
      return true
    end
    return send(window, false)
  end,
  now = function(window: Part): (true) | (nil, Failure)
    return send(window, true)
  end,
  line = function(window: Part, rest: string): (true) | (nil, Failure)
    set_line(window, rest)
    return true
  end,
  -- `hidden HOST BEGINS PROMPT` makes the page ask for the key for HOST, which must match the pattern BEGINS. The browser keeps the key, and this
  -- program never receives it. `typed key:HOST` tells the followers of this window the name of the key, which they send to HOST in place of the key.
  hidden = function(window: Part, rest: string): (true) | (nil, Failure)
    local host, begins, words = rest:match("^(%S+) (%S+) (.*)$")
    local prompt = (words or "") .. ". The key goes only to " .. (host or "")
    window.asks = if host ~= nil and begins ~= nil then { host = host, begins = begins, prompt = prompt, wrong = "This is not a valid key. " .. prompt } else nil end
    stated(window)
    return true
  end,
  typed = function(window: Part, rest: string): (true) | (nil, Failure)
    window.asks = nil
    stated(window)
    happened(window, { kind = "typed", text = rest })
    return true
  end,
  stops = function(window: Part): (true) | (nil, Failure)
    window.stops = true
    return true
  end,
  -- The program of this window takes the lines that are typed here.
  input = function(window: Part): (true) | (nil, Failure)
    window.input = true
    stated(window)
    return true
  end,
  -- The program of this window takes the lines that are typed in its text.
  console = function(window: Part): (true) | (nil, Failure)
    window.console = window.console or #window.body
    stated(window)
    return true
  end,
  -- The program of this window leaves the text to the person, who sends it to the window that the line after the bar names.
  compose = function(window: Part): (true) | (nil, Failure)
    window.compose = true
    -- The output of the program before is no text of the person.
    if window.old == true then set_body(window, "") end
    stated(window)
    colored(window)
    return true
  end,
  -- `fixed LINES` keeps the window that many lines high.
  fixed = function(window: Part, rest: string): (true) | (nil, Failure)
    local lines = tonumber(rest)
    if lines == nil or not (lines >= 1 and lines <= 100) then
      return nil, Failure.new("fixed: write a number of lines from 1 to 100, such as fixed 3")
    end
    window.fixed = lines
    stated(window)
    if window.waits == nil then going.shows(window.id, true) end
    return true
  end,
  -- `folder PATH` names the folder of the program, for one with a space in its name. Without a path, the name of the window shows the folder again.
  folder = function(window: Part, rest: string): (true) | (nil, Failure)
    -- The slash at the end keeps a space before it.
    window.folder = if rest ~= "" then (rest:gsub("(.)/$", "%1")) else nil end
    going.unkept = true
    return true
  end,
}
local COLUMN <const>: {string: function(column: Part, rest: string): (true) | (nil, Failure)} = {
  talk = function(_: Part): (true) | (nil, Failure)
    tell({ kind = "talk", id = "page" })
    return true
  end,
  draw = function(_: Part): (true) | (nil, Failure)
    tell({ kind = "drawing", id = "page" })
    return true
  end,
  map = function(_: Part, _: string): (true) | (nil, Failure)
    tell({ kind = "map" })
    return true
  end,
  plumb = function(from: Part, rest: string): (true) | (nil, Failure)
    plumb(from, rest)
    return true
  end,
  -- `move N` moves the column to the place N, from 1, among the other columns.
  move = function(column: Part, rest: string): (true) | (nil, Failure)
    local at = math.tointeger(tonumber(rest))
    if at == nil or at < 1 then
      return nil, Failure.new("move: write the new number of the column")
    end
    going.rank(columns, column, at)
    laid(column.id, true)
    return true
  end,
  -- `name NAME` gives the column a name, which the files of the windows use (lib/acme.tl).
  name = function(column: Part, rest: string): (true) | (nil, Failure)
    column.name, going.unkept = rest, true
    return true
  end,
  -- `divide SIZE` gives the column at the left SIZE points of the width of both.
  divide = function(column: Part, rest: string): (true) | (nil, Failure)
    return going.divided(column, tonumber(rest) or 0)
  end,
  -- `first` makes the column the first one in view, or as near to that as it can be. A host has moved there itself.
  first = function(column: Part): (true) | (nil, Failure)
    local _ = going.view:turn(index_of_part(columns, column) - going.view:at())
    going.shows(column.id)
    return true
  end,
  -- `next` and `previous` go to the window below or above, after a scroll over the column.
  next = function(column: Part): (true) | (nil, Failure)
    going.scrolls(column, 1)
    return true
  end,
  previous = function(column: Part): (true) | (nil, Failure)
    going.scrolls(column, -1)
    return true
  end,
  -- `show` brings the column into view.
  show = function(column: Part): (true) | (nil, Failure)
    tell({ kind = "came", id = column.id })
    return true
  end,
  new = begin,
  open = function(column: Part, rest: string): (true) | (nil, Failure)
    return open(column, rest)
  end,
  swap = function(column: Part, rest: string): (true) | (nil, Failure)
    local spot = Lines.spot(rest)
    return going.swaps(column, if spot.at == nil then spot.column else nil end)
  end,
  sort = function(column: Part): (true) | (nil, Failure)
    table.sort(assert(column.windows), function(a: Part, b: Part): boolean
      return name_of(a) < name_of(b)
    end)
    laid()
    return true
  end,
  delcol = function(column: Part): (true) | (nil, Failure)
    -- The windows move below those of the column that gets the space. If this is the only column, its windows close.
    local at = index_of_part(columns, column)
    local heir = columns[at + 1] or columns[at - 1]
    if heir == nil then
      for _, window in ipairs({ table.unpack(column.windows or {}) }) do
        close(window)
      end
    else
      in_pixels(heir)
      in_pixels(column)
      local windows = assert(heir.windows)
      for _, window in ipairs(column.windows or {}) do
        windows[#windows + 1] = window
      end
      for _, one in pairs(parts) do
        if one.waits == column.id then one.waits = heir.id end
      end
      active = heir.id
    end
    take(columns, column)
    parts[column.id] = nil
    laid()
    return true
  end,
}

--- Returns true if a word in a tag is the name of a file to open. A word that starts with `./` is a program to run.
local function is_file(word: string, folder: string): boolean
  if word:find("%s") ~= nil or String.starts_with(word, "./") then return false end
  -- In `cat<*.md`, the shell reads the `*`.
  if word:find("*", 1, true) ~= nil and word:find("[<>|;&$]") ~= nil then return false end
  return got(short(place((word:gsub(":%d+$", ""):gsub(":%d+,%d+$", "")), folder))) ~= nil
end

--- Shows the window `word`, such as +Plan or sub/+Plan, relative to the folder of `from`, and creates it if it is missing. Returns false if `word`
--- is not such a name.
local function goes_to(word: string, from: Part): boolean
  if word:match("^[^%s|]*%+[%w_.-]+$") == nil or Fs.basename(word):sub(1, 1) ~= "+" then
    return false
  end
  local folder = folder_of(from)
  local there = window_of(word, folder .. "/")
  if there ~= nil then appear(there) end
  local window = there or new_window(output_column(from), short(place(word, folder .. "/")) .. " | ", if from.windows == nil then from else nil end)
  focus(window)
  going.begun = window.id
  return true
end

--- Shows the position of the step `n` again. If its window was closed, opens the file.
local function went(n: integer): (true) | (nil, Failure)
  local at = trail[n]
  if at == nil then return true end
  local id, name = Json.string_of(at["id"]) or "", Json.string_of(at["name"]) or ""
  local window = parts[id]
  if window == nil and name ~= "" then
    window = window_of(name)
    if window == nil and Fs.basename(name):sub(1, 1) ~= "+" then
      by_person = false
      local ok, why = open(active_column(), place(name))
      if ok == nil then return nil, why end
      window = window_of(name)
    end
  end
  if window ~= nil then
    caught_up(window)
    local held = if at["held"] ~= nil then Json.object_of(at["held"]!) else nil end
    local start = if held ~= nil then Json.integer_of(held["start"]) else nil end
    if start ~= nil then Outline.open(window, Lines.byte(window.body, start)) end
    tell({ kind = "place", id = window.id, data = assert(Json.encode(at)), how = "back" })
  end
  return true
end

going.steps = function(steps: integer): (true) | (nil, Failure)
  -- Only the last places are kept.
  local by = steps
  while by ~= 0 and trail[going.step + by + 1] == nil do
    by = by - (if by > 0 then 1 else -1 end)
  end
  if by == 0 then return true end
  going.step = going.step + by
  going.unkept = true
  return went(going.step + 1)
end

--- Runs one `ctl` command.
local type Does = function(Part?, string): (true) | (nil, Failure)

--- `enter WHAT` handles Enter in a tag. WHAT is JSON:
--- - `tag`: the text of the tag as the host shows it
--- - `from` and `to`: the selection in that text
--- - `here`: for `key`, whether the cursor is in the tag
--- - `fresh`: whether the line after the bar was typed since the last Enter
--- - `lines`: the selected words of a rendered text as the person sees them, if a line break in them is not one of the text
--- - `body`: for Enter in the text of a console, only this
---
--- With `comment`, the line is a comment in any case.
local function enter(part: Part?, what: {string: Json.Value}, does: Does, comment?: boolean): (true) | (nil, Failure)
  if what["body"] == true then
    if part ~= nil then going.enters(part) end
    return true
  end
  -- The positions are those in `tag`, which the host shows. The program can have added a word such as `Stop` since then, and at the place of the cursor there
  -- can be another command now. So a place before the bar is one in that tag, and a place after it moves with the bar.
  local now = if part ~= nil then part.tag else page_tag end
  local is_window = part ~= nil and part.windows == nil
  local tag = Json.string_of(what["tag"]) or now
  local from, to = Lines.byte(tag, Json.integer_of(what["from"]) or 0), Lines.byte(tag, Json.integer_of(what["to"]) or 0)
  local bar = tag:find("|", 1, true) or (#tag + 1)
  if from >= bar then
    local moved = (now:find("|", 1, true) or (#now + 1)) - bar
    tag, from, to, bar = now, from + moved, to + moved, bar + moved
  end
  local line = String.trim(tag:sub(bar + 1))
  if part ~= nil and part.talks ~= nil then
    unheard(part)
    told_status(part)
  end
  local mode = if part ~= nil and is_window then going.typing(part) else nil end
  if mode ~= nil and mode.how == "look" and comment ~= true and from >= bar then
    going.seeks(assert(part), if what["back"] == true then "last" else "next" end)
    return true
  end
  local asking = mode ~= nil and mode.how == "words"
  local held = if is_window then assert(part).selected else nil end
  local text_held = if held ~= nil then Json.string_of(held["text"]) or "" else "" end
  -- A line that Up has just brought back counts as typed, also before the page has shown it.
  local past = if part ~= nil then part.past else going.past end
  local fresh_line = what["fresh"] == true or (past ~= nil and Past.shows(past, line))
  --- Remembers the line, and empties the bar if the person has just typed the line there. Other words stay, as they can be there for clicks.
  local function used()
    going.ran(part, line)
    -- After a command, the name of the receiver comes back.
    if fresh_line then
      going.retag(part, String.trim((halves(now))) .. " | " .. (if part ~= nil and part.compose == true then part.link or "" else "" end))
    end
  end
  --- The words were not for the text, or have gone to the program.
  local function done()
    if not asking then return end
    local _ = assert(mode):back()
    going.mode(assert(part), false)
  end
  --- Makes a comment of the line on the selection. If the words are missing, the tag waits for them.
  local function give(): (true) | (nil, Failure)
    local window = assert(part)
    if line == "" or (not asking and not fresh_line) then
      going.asks(window, true)
      going.retag(window, String.trim((halves(now))) .. " | ")
      going.mode(window, true)
      return true
    end
    local id = if asking then going.typing(window).answers else nil end
    local its: mut {string: Json.Value} = if id ~= nil then { words = line, id = id } else { words = line, text = text_held } end
    for _, place_of in ipairs({ "start", "end" }) do
      local at = if held ~= nil then held[place_of] else nil end
      if at ~= nil then its[place_of] = at end
    end
    -- After an error, the words stay in the tag.
    local ok, unmade = going.comment(window, assert(Json.encode(its)))
    if ok == nil then return nil, unmade end
    -- After a comment, nothing is selected, and the cursor returns to the text.
    local last = dot_of(window).past - 1
    window.selected = nil
    tell({ kind = "select", id = window.id, from = Lines.units(window.body, last), to = Lines.units(window.body, last) })
    if not asking then
      going.typing(window).kept = if window.compose == true then window.link or "" else "" end
    end
    going.unmode(window, true)
    return true
  end
  if comment == true then return give() end
  local chosen = String.trim(tag:sub(from + 1, to))
  -- After Cmd+K, the whole line is selected. That is the line, and not a part of it.
  if chosen == line and from >= bar then chosen = "" end
  if chosen ~= "" and to < bar then return does(part, "press " .. chosen) end
  for _, one in ipairs(commands(tag, is_window)) do
    if from >= one.from - 1 and from <= one.last then return does(part, "press " .. one.word) end
  end
  if chosen == "" and (from < bar or line == "") then return true end
  if chosen == "" and part ~= nil and is_window and (part.input ~= true or text_held ~= "") then
    -- A command for the text is not a comment on it. `Edit` can also be the first word of a comment.
    local words = text_command(line)
    if words ~= nil and (line:sub(1, 4) ~= "Edit" or text_held == "" or Edit.is_command(words)) then
      done()
      used()
      return edited(part, words)
    end
  end
  if chosen == "" and part ~= nil and is_window then
    -- Words that the person typed over a selection in the body are a comment on it (`asking`). A line that they typed in the tag itself runs. If the
    -- program takes lines, words typed in the body without a selection go to the program.
    if asking and (text_held ~= "" or assert(mode).comment or part.input ~= true) then
      return give()
    end
  end
  -- The name of the receiver stays, and the person goes on in the text. A word such as `Move 3` is a command here too.
  -- A host empties the line at once at Enter, so the program sends the tag again.
  if chosen == "" and part ~= nil and is_window and not asking and is_free(part) and (part.compose == true or select(2, going.linked(part)) ~= nil) and Words.of(line) == nil then
    going.completed()
    tagged(part)
    focus(part)
    return true
  end
  done()
  if chosen == "" then used() end
  going.asked = going.acts
  return does(part, "run " .. if chosen ~= "" then chosen else line end)
end

--- Returns the values of the forms in a window by name, or nil if a view has not read the text yet.
local function values_in(window: Part): {string: Json.Value}?
  local out: mut {string: Json.Value} = {}
  if not window.rendered then return out end
  if window.awaits == true then return nil end
  for _, one in ipairs(window.blocks or {}) do
    for name, value in pairs(one.values) do
      out[name] = value
    end
  end
  return out
end

--- Returns the position in `body` of the text of the drawn block number `at`.
local function place_of(body: string, at: integer): integer?
  local count, from = 0, 1
  local fence, start, its = "", 1, false
  while from <= #body do
    local last = body:find("\n", from, true) or (#body + 1)
    local line = body:sub(from, last - 1)
    if fence == "" then
      local marks, name = line:match("^%s*(```+)%s*([%w_+.-]*)")
      if marks == nil then marks, name = line:match("^%s*(~~~+)%s*([%w_+.-]*)") end
      if marks ~= nil then
        fence, start = marks, last + 1
        its = views[name or ""] == true
        if its then count = count + 1 end
      end
    elseif String.starts_with(String.trim(line), fence) and String.trim(line):gsub(fence:sub(1, 1), "") == "" then
      if its and count == at then return start end
      fence = ""
    end
    from = last + 1
  end
  if fence ~= "" and its and count == at then return start end
  return nil
end

--- `change WHAT` updates the text of a block after the person changed a part of it. WHAT is JSON: the number of the `block`, the first byte `from` in
--- its text, the old text `was`, the new text `now`, and the `name` of the part. The name identifies the part if the text has changed in the
--- meantime.
local function change(window: Part, rest: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local at, from = Json.integer_of(what["block"]) or 0, Json.integer_of(what["from"]) or 1
  local was, now = Json.string_of(what["was"]) or "", (Json.string_of(what["now"]) or ""):gsub("[\r\n]+", " ")
  local start = if not prints(window) and views[kind_of(name_of(window))] == true then 1 else place_of(window.body, at) end
  if start == nil then return nil, Failure.new("the text of that part has changed. Try again") end
  -- The text can have changed since the page got this block, so the name of the part and its last known place count first.
  local its = (window.blocks or {})[at]
  local none: {{string: Json.Value}} = {}
  -- If the text has changed in another way, nothing tells where an empty part is now.
  local known = its ~= nil and window.body:sub(start, start + #its.text - 1) == its.text
  local page_from, page_was, best = from, was, -1.0
  for _, field in ipairs(if its ~= nil then its.fields else none end) do
    local first, old = Json.integer_of(field["from"]) or 1, Json.string_of(field["was"]) or ""
    if field["name"] == what["name"] and (known or old ~= "") and window.body:sub(start + first - 1, start + first + #old - 2) == old then
      -- Several parts can have one name. The best one has the same text, and then the nearest place in the text that was drawn.
      local fits = (if old == page_was then 1 else 0 end) + 1 / (1 + math.abs((Json.integer_of(field["drawn"]) or first) - page_from))
      if fits > best then from, was, best = first, old, fits end
    end
  end
  if best < 0 and (was == "" or window.body:sub(start + from - 1, start + from + #was - 2) ~= was) then
    caught_up(window, true)
    return true
  end
  local body = window.body:sub(1, start + from - 2) .. now .. window.body:sub(start + from + #was - 1)
  -- The page can have the block as it was before this change. The person's next change in it must still find its place.
  local blocks = window.blocks
  local block = if blocks ~= nil then blocks[at] else nil end
  if blocks ~= nil and block ~= nil then
    local fields: mut {{string: Json.Value}} = {}
    for i, field in ipairs(block.fields) do
      local first = Json.integer_of(field["from"]) or 1
      fields[i] = { name = Json.string_of(field["name"]) or "", drawn = Json.integer_of(field["drawn"]) or first, from = if first > from then first + #now - #was else first end, was = if first == from then now else Json.string_of(field["was"]) or "" end }
    end
    local all: mut {Drawn} = {}
    for i, one in ipairs(blocks) do
      all[i] = if i == at then { html = one.html, values = one.values, fields = fields, text = if known then one.text:sub(1, from - 1) .. now .. one.text:sub(from + #was) else one.text end } else one end
    end
    window.blocks = all
  end
  if body == window.body then
    caught_up(window, true)
    return true
  end
  remember(window, body, true)
  window.body = body
  changed({ kind = "body", id = window.id, text = body })
  -- The page takes a new form only after it has heard that this change came, and a press waits for the new values.
  window.awaits = true
  caught_up(window, true)
  if not prints(window) then window.changed = true end
  offer(window)
  happened(window, { kind = "body", typed = true })
  return true
end

--- Returns all windows: first those on the page, then the hidden ones.
local function ordered(): {Part}
  local out: mut {Part} = {}
  for _, column in ipairs(columns) do
    for _, one in ipairs(column.windows or {}) do
      out[#out + 1] = one
    end
  end
  for _, one in pairs(parts) do
    if one.windows == nil and one.away == true then out[#out + 1] = one end
  end
  return out
end

--- Runs one line of the `ctl` of `part`, or of the page if `part` is nil.
local function control(part: Part?, line: string): (true) | (nil, Failure)
  local word, rest = line:match("^(%S+)%s*(.-)%s*$")
  if word == nil or rest == nil then return true end
  if word == "change" and part ~= nil and part.windows == nil then return change(part, rest) end
  if word == "start" and part ~= nil then
    -- Run a line of the shell in its own window, even if the program of this window takes typed lines.
    shell(part, rest, true)
    return true
  end
  -- `start-in N LINE` does the same, and the window appears in the column with the number or the id N. The number after the last column makes a new one.
  if word == "start-in" and part ~= nil then
    local wanted, what = rest:match("^(%S+)%s+(.+)$")
    local at = math.tointeger(tonumber(wanted or ""))
    if wanted == nil or what == nil or (going.column(wanted) == nil and (at == nil or at < 1)) then
      return nil, Failure.new("--column needs the number or the id of a column, and a line, such as win run --column 3 Claude")
    end
    shell(part, what, true)
    local window = assert(parts[going.begun])
    if window.waits ~= nil then
      -- The column of a number that is not there yet is made for the first window that needs it.
      local column = going.column(wanted)
      if column == nil then
        local shared = false
        for _, one in pairs(parts) do
          shared = shared or (one ~= window and one.waits ~= nil and one.into == wanted)
        end
        if not shared then going.fresh[wanted] = nil end
      end
      window.into = if column ~= nil then column.id else wanted end
      return true
    end
    -- The window of an earlier run of this line is on the page already.
    return control(window, "move " .. wanted)
  end
  if word == "size" and part ~= nil and part.windows ~= nil then
    going.view:most(index_of_part(columns, part))
    going.shows()
    return true
  end
  if word == "focus" and part ~= nil and part.windows == nil then
    tell({ kind = "focus", id = part.id })
    return true
  end
  if word == "size" and part ~= nil and part.windows == nil then
    if rest ~= "" and rest ~= "all" and rest ~= "share" and rest ~= "tag" then
      return nil, Failure.new("size: write all, share or tag")
    end
    going.sized(part, if rest ~= "" then rest else nil end)
    return true
  end
  -- `window b` goes to the second window of this column.
  if word == "window" and part ~= nil then
    local column = if part.windows ~= nil then part else column_of(part) end
    local n = Lines.place(rest)
    local one = if n ~= nil then column.windows![n] else nil end
    if one == nil then
      return nil, Failure.new("window: write the letter of a window in this column, such as b")
    end
    tell({ kind = "focus", id = one.id })
    return true
  end
  if word == "store" then
    going.unkept = false
    going.keep()
    return true
  end
  if word == "enter" or word == "key" then
    -- `key WHAT STATE` is `Run`, `Now` or `Comment` for a window. STATE is that of `enter`.
    local key, how = rest:match("^(%a*) ?(.*)$")
    local what, why = Json.decode_object(how or "{}")
    if what == nil then return nil, why end
    going.completed()
    if word == "enter" then return enter(part, what, control) end
    if part == nil then return true end
    return going.does(part, key or "", what, control)
  end
  if word == "complete" then return going.complete(part, rest) end
  if word == "past" then return going.recall(part, rest) end
  if word == "leaves" then
    going.leaves(part)
    return true
  end
  -- `escape` ends the search, where the match stays selected, or the list.
  if word == "escape" then
    if going.typing(part).how == "look" then going.unmode(assert(part), true) end
    return going.pick(part, "end")
  end
  if word == "pick" then return going.pick(part, rest) end
  local match = if word == "press" then rest:match("^Complete (%d+)$") else nil end
  if match ~= nil then return going.complete(part, '{"match":' .. match .. "}") end
  -- `word LINE` does a word of the tags for the app of that name ([`Link.word`]).
  if word == "word" then
    local its = Words.of(rest)
    if its == nil then return nil, Failure.new(rest .. ": there is no such word") end
    return control(going.target(part, its), its.does)
  end
  -- In a window, `draw pen` is for this program and not for the host, and so is the end of a drawing.
  local here = part ~= nil and (rest ~= "" or (word == "draw" and part.sheet ~= nil and part.sheet!.tool ~= nil))
  local able, lack = Able.does(if here then "" else word end)
  if able == nil then return nil, lack end
  if word == "run" or word == "press" then
    rest = String.trim(rest)
    -- A word of the tags does the same wherever it is typed. A person's own version comes first, and runs as any other app.
    local first = rest:match("^%S+") or ""
    local mine = Own.mine(first)
    local its = if mine then nil else Words.of(rest) end
    if its ~= nil and its.soon and (word == "run" or its.page or its.takes == "must") then
      return control(going.target(part, its), its.does)
    end
    if part == nil then
      if its ~= nil then return control(going.target(nil, its), its.does) end
      -- No window started a command of the page, so its output appears in the last column in view, or in a new one.
      local last = in_view(#columns)
      if goes_to(rest, last) then return true end
      if is_file(rest, HOME .. "/") then return open(active_column(), rest) end
      shell(last, rest)
      return true
    end
    -- While the person draws, some words are about the marks.
    if part.windows == nil and part.sheet ~= nil and part.sheet!:takes(rest) then
      return going.sheet(part):press(rest, part.body, Json.string_of((part.selected or {})["mark"]))
    end
    local empty: {string: Json.Value} = {}
    local values = if word == "press" and part.windows == nil then values_in(part) else empty end
    if values == nil then
      -- A view has not read the person's last input yet.
      local person = by_person
      Poll.spawn(function()
        for _ = 1, 400 do
          if part.awaits ~= true or Clock.sleep(Clock.ms(5)) == nil then break end
        end
        part.awaits = false
        by_person, going.asker = person, ""
        local ok, why = control(part, line)
        if ok == nil then trouble(part, tostring(why)) end
      end)
      return true
    end
    local words = if part.windows == nil and part.input ~= true and not mine then text_command(rest) else nil end
    if words ~= nil then return edited(part, words) end
    -- A program does not get the words that this program adds to its tag. It can have buttons with the other names.
    local ours = WORDS[rest] == true and rest ~= "Sort" and WINDOW[rest:lower()] ~= nil
    if part.windows == nil then
      local pressed, input = word == "press", part.input == true
      -- The name of a window in a tag leads to that window, even if a program handles the presses there.
      if pressed and goes_to(rest, part) then return true end
      if pressed and its ~= nil and (its.name == "Map" or its.name == "Lock") then
        return control(nil, its.does)
      end
      if pressed and by_person then
        part.goes = Clock.monotonic_ns()
      end
      if (part.console == nil or (part.cons ~= nil and #part.followers > 0)) and going.returns ~= true and (not ours or (input and not pressed)) then
        local event: mut {string: Json.Value} = { kind = if pressed then "press" else "line" end, text = rest }
        if pressed and next(values) ~= nil then event["values"] = values end
        local heard = happened(part, event)
        if input and by_person then
          spoken = part.id
          going.spoke = Clock.monotonic_ns()
          tell({ kind = "latest", id = part.id })
        end
        if input and not heard then wake(part, event) end
        if input or (heard and pressed) then return true end
        if pressed and part.compose == true and its == nil and not mine then
          wake(part, event)
          return true
        end
      end
    end
    if its ~= nil then return control(going.target(part, its), its.does) end
    if mine then
      shell(part, rest, nil, values)
      return true
    end
    if goes_to(rest, part) then return true end
    if is_file(rest, (part.folder or folder_of(part)) .. "/") then return open(part, rest) end
    if part.console ~= nil then
      -- The program can be a shell with a state of its own.
      Console.enters(part, rest, false)
      return true
    end
    shell(part, rest, nil, values)
    return true
  end
  if part == nil then
    if word == "plumb" then
      plumb(active_column(), rest)
      return true
    end
    if word == "comment" then return going.comment(nil, rest) end
    if word == "docs" then
      -- `docs` waits until the files of the documentation are written.
      return Docs.ready()
    end
    if word == "jumped" then
      -- `jumped WHAT` reports that the person moved from one position to another.
      local what, why = Json.decode_object(rest)
      if what == nil then return nil, why end
      going.step = going.step + 1
      local n = going.step
      for one in pairs(trail) do
        if one > n or one < n - 200 then trail[one] = nil end
      end
      trail[n], trail[n + 1] = Json.object_of(what["from"]!) or {}, Json.object_of(what["to"]!) or {}
      for _, one in ipairs({ trail[n]!, trail[n + 1]! }) do
        local window = parts[Json.string_of(one["id"]) or ""]
        if window ~= nil then window.where = assert(Json.encode(one)) end
      end
      going.unkept = true
      return true
    end
    if word == "picture" then
      -- The text of a window can be an image too.
      local window = parts[rest:match("^(%w+)/body%.svg$") or ""]
      if window ~= nil then
        tell({ kind = "picture", name = rest, data = Codec.base64(window.body) })
        return true
      end
      local data, why = Fs.read(rest)
      if data == nil then return nil, why end
      tell({ kind = "picture", name = rest, data = Codec.base64(data) })
      return true
    end
    -- The person went by some steps in the history of the browser, or one step back.
    if word == "go" then return going.steps(math.tointeger(tonumber(rest)) or 0) end
    if word == "new" then return begin(active_column(), rest) end
    if word == "left" or word == "right" then
      return going.turn(if word == "left" then -1 else 1 end)
    end
    if word == "turn" then return going.turn(math.tointeger(tonumber(rest)) or 0) end
    if word == "back" then
      if trail[going.step] ~= nil then tell({ kind = "back" }) end
      return going.steps(-1)
    end
    if word == "column" or word == "columns" or word == "windows" then
      local n = math.tointeger(tonumber(rest))
      if n == nil or n < 1 or (word == "column" and n > #columns) then
        return nil, Failure.new(word .. ": write a number" .. (if word == "column" then " from 1 to " .. tostring(#columns) else ", such as " .. word .. " 3" end))
      end
      if word ~= "column" then return Settings.set("page", word, n) end
      -- The person goes to the window where they were last in that column.
      local column = columns[n]!
      local last = going.last_in(column)
      if last ~= nil then
        tell({ kind = "focus", id = last.id })
      else
        tell({ kind = "came", id = column.id })
      end
      return true
    end
    if word == "map" then
      -- The page shows all windows small, and the person selects one there.
      tell({ kind = "map" })
      return true
    end
    if word == "restart" then
      -- The page loads again, and the machine starts again.
      going.keep()
      tell({ kind = "restart" })
      return true
    end
    if word == "lock" then
      if rest ~= "" and rest ~= "new" then
        return nil, Failure.new("Lock takes no other word than new, for a new passkey")
      end
      -- Only the page can ask for a passkey.
      tell({ kind = "lock", name = if rest ~= "" then rest else nil end })
      return true
    end
    if word == "switch" then
      -- The list has done its work. It would be out of date when the person comes back.
      for _, one in ipairs(ordered()) do
        if Fs.basename(name_of(one)) == "+Switch" then close(one) end
      end
      -- A page has the name in its address, and an app in the name of a folder. `/` is the first environment.
      going.keep()
      tell({ kind = "switch", name = if rest == "/" then "" else (rest:lower():gsub("[^%w_.-]+", "-")) end })
      return true
    end
    if word == "talk" then
      tell({ kind = "talk", id = "page" })
      return true
    end
    if word == "draw" then
      tell({ kind = "drawing", id = "page" })
      return true
    end
    if word == "tidy" then
      -- Close the output of programs that have ended, and empty columns.
      for _, one in ipairs(ordered()) do
        if is_over(one) then close(one) end
      end
      for _, column in ipairs({ table.unpack(columns) }) do
        if #columns > 1 and #(column.windows or {}) == 0 then
          take(columns, column)
          parts[column.id] = nil
        end
      end
      laid()
      return true
    end
    if word ~= "newcol" then return nil, Failure.new(word .. ": the page has no such command") end
    local column = new_column()
    going.begun = column.id
    -- A column with a name is one that a program made, and it does not move the view.
    if rest ~= "" then
      column.name = rest
    else
      tell({ kind = "came", id = column.id })
      -- The person can type a line there at once, such as `New plan.md`.
      if by_person and going.asker == "" then tell({ kind = "cursor", id = column.id }) end
    end
    return true
  end
  if part.windows == nil and word == "comment" then
    return going.comment(part, rest, by_person and going.asker == "")
  end
  if part.windows == nil and (word == "draw" or word == "stroke" or word == "erase") then
    local ok, why = going.sheet(part):control(word, rest, part.body)
    -- The page shows what the person drew until it gets the marks again.
    if ok ~= nil then return true end
    if word ~= "draw" then going.drawn(part, false) end
    return nil, why
  end
  if word == "does" and part.windows == nil then
    -- `does WORDS` does a word that needs the page: its selection, its cursor or the search. For a program, this program does what it can.
    local sought = rest:match("^Look%s+(.+)$")
    if by_person or (sought == nil and WINDOW[rest:lower()] == nil) then
      tell({ kind = "does", id = part.id, how = rest })
      return true
    end
    if sought == nil then return WINDOW[rest:lower()]!(part, "") end
    if not search(part, sought, dot_of(part).past - 1) and #matches(part, sought) == 0 then
      return nil, Failure.new("Look: there is no match for " .. sought)
    end
    return true
  end
  local does = (if part.windows ~= nil then COLUMN else WINDOW end)[word]
  if does == nil then return nil, Failure.new(word .. ": there is no such command of ctl") end
  return does(part, rest)
end

--- Returns every open window with comments, for lib/comments.tl.
going.comments = function(): string
  local texts: mut {Json.Value} = {}
  for _, window in ipairs(ordered()) do
    local found = require("lib.comments").of(going.sheet(window).marks, window.body)
    if #found == 0 then continue end
    local all: mut {Json.Value} = {}
    for i, one in ipairs(found) do
      local says: mut {Json.Value} = {}
      for n, said in ipairs(one.says) do
        says[n] = { at = said.at, by = said.by or Json.null, text = said.text }
      end
      all[i] = { id = one.id, closed = one.closed, words = one.words, deleted = one.deleted, lines = one.lines, fragment = one.fragment, says = Json.array(says) }
    end
    texts[#texts + 1] = { path = place(name_of(window)), window = window.id, talks = window.input == true and window.console == nil, comments = Json.array(all) }
  end
  return assert(Json.encode({ texts = Json.array(texts) })) .. "\n"
end

--- `comment WHAT` makes a comment, or changes the one with the `id`. WHAT is JSON:
--- - `words`: what the person or the agent says. A comment that is there gets it as an answer
--- - `text`, `start`, `end`: for a new comment, the words that it is on, and their position. Without the position, it is on the first such words
--- - `closed`: true closes the comment, and false opens it again
--- - `folded`: true leaves only the sign of the comment on the window, and with `all`, also of the others there
--- - `path`: the text, if the command is for the page. It does not need a window
---
--- With only an `id`, the page shows the comment. `field` is true if the person typed the words in the field of the comment. The name of an agent is in its comments.
going.comment = function(part: Part?, rest: string, field?: boolean): (true) | (nil, Failure)
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local path, id, words = Json.string_of(what["path"]) or "", Json.string_of(what["id"]), String.trim(Json.string_of(what["words"]) or "")
  local closed = if what["closed"] == nil then nil else what["closed"] == true end
  local function on_path(): Part?
    for _, one in ipairs(ordered()) do
      if name_of(one) ~= "" and place(name_of(one)) == path then return one end
    end
    return nil
  end
  if id ~= nil and what["folded"] ~= nil and part ~= nil then
    going.sheet(part):fold(id, what["folded"] == true, what["all"] == true)
    return true
  end
  local draft = Json.string_of(what["draft"])
  if id ~= nil and draft ~= nil and part ~= nil then
    going.sheet(part):keep(id, draft)
    return true
  end
  local only = id ~= nil and words == "" and closed == nil
  local window = if part ~= nil then part else on_path() end
  if window == nil and only then
    local opened, unopened = open(active_column(), path)
    if opened == nil then return nil, unopened end
    window = on_path()
  end
  local sheet, body = Sheet.new(""), ""
  if window ~= nil then
    sheet, body = going.sheet(window), window.body
  else
    local text, unread = Fs.read(path)
    if text == nil then return nil, unread end
    body = text
    sheet:look(short(path), path, body)
  end
  if only then
    for _, one in ipairs(sheet.marks) do
      if one.id ~= id or one.kind ~= "comment" then continue end
      appear(assert(window))
      caught_up(assert(window))
      sheet:fold(id!, false, false)
      Outline.open(assert(window), one.on.from - 1)
      tell({ kind = "show", id = assert(window).id, from = Lines.units(body, one.on.from - 1), to = Lines.units(body, one.on.past - 1) })
      tell({ kind = "answer", id = assert(window).id, how = id! })
      return true
    end
    return nil, Failure.new("there is no comment " .. id! .. " on " .. sheet.name)
  end
  local asker = parts[going.asker]
  local by = if asker ~= nil and asker.input == true and asker.console == nil then Fs.basename(name_of(asker)) else Json.string_of(what["by"]) end
  local said: Drawing.Said? = if words ~= "" then { at = Time.format_rfc3339((Clock.now_ns() // 1000000000) * 1000000000), by = by, text = words } else nil end
  if id ~= nil then
    local typed = by_person and going.asker == "" and window ~= nil
    -- The words that the person sends are not a draft any more. An answer to a comment that another has closed opens it again.
    if typed then
      sheet.drafts[id] = nil
      if said ~= nil and closed == nil then closed = false end
    end
    local ok, undone = sheet:remark(id, said, closed)
    if ok == nil then
      if field == true and said ~= nil then
        sheet:keep(id, words)
        going.drawn(window!, false)
        tell({ kind = "answer", id = window!.id, how = id, text = words })
      end
      return nil, undone
    end
  else
    local chosen = Json.string_of(what["text"]) or ""
    if said == nil then return nil, Failure.new("comment: write some words") end
    if String.trim(chosen) == "" then
      return nil, Failure.new("comment: select the words that it is on")
    end
    local start, last = Json.integer_of(what["start"]), Json.integer_of(what["end"])
    local from: integer? = nil
    local past = 0
    if start ~= nil and last ~= nil then
      from, past = Lines.byte(body, start) + 1, Lines.byte(body, last) + 1
    else
      local first, to = body:find(chosen, 1, true)
      if first ~= nil and to ~= nil then from, past = first, to + 1 end
    end
    if from == nil then
      return nil, Failure.new((if sheet.name ~= "" then sheet.name else "the window" end) .. " does not contain the text " .. chosen)
    end
    local made, unmade = sheet:comment(body, from, past, said)
    if made == nil then return nil, unmade end
    id = made
  end
  local event: {string: Json.Value} = { kind = "comment", id = id! }
  if window ~= nil then
    happened(window, event)
  else
    for _, one in ipairs(watchers) do
      local _, _ = one.queue:try_send(assert(Json.encode({ kind = "comment", id = id!, window = "", name = short(path) })))
    end
    going.log(nil, "comment", { { "name", short(path) } })
  end
  return true
end

--- Stores the selection of the host (`dot` and `held`).
going.selects = function(window: Part, rest: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(rest)
  if what == nil then return nil, why end
  local its: mut {string: Json.Value} = {}
  for name, value in pairs(what) do
    its[name] = value
  end
  -- Others can have changed the text since the host got it, such as with new output above the line that the person types.
  local start, last = Json.integer_of(what["start"]), Json.integer_of(what["end"])
  if window.updates ~= nil and going.shown ~= nil and start ~= nil and last ~= nil then
    its["start"] = window.updates!:place(window.body, going.shown!, start, false)
    its["end"] = window.updates!:place(window.body, going.shown!, last, last > start)
  end
  window.selected, window.choosing = its, nil
  return true
end

--- Enter in the text of a console. The line at the end goes to the program, wherever the cursor is in it. A line above goes there again, and does not
--- change. The host puts the cursor at the end.
going.enters = function(window: Part)
  if window.console == nil or (window.cons ~= nil and window.cons!.hold) then return end
  local body, at = window.body, dot_of(window).past
  local past = body:find("\n", at, true)
  if past ~= nil then
    local line = body:sub(Lines.start(body, Lines.at(body, at)), past - 1)
    if String.trim(line) ~= "" then Console.enters(window, line, false) end
  else
    Console.typed(window, body .. "\n", 1)
    sent_body(window)
    offer(window)
  end
  tell({ kind = "latest", id = window.id })
end

--- `key WHAT STATE`: does what `Run`, `Now` or `Comment` means at this moment (lib/acts.tl).
going.does = function(window: Part, key: string, what: {string: Json.Value}, does: function(part: Part?, line: string): (true) | (nil, Failure)): (true) | (nil, Failure)
  local its: {string: Json.Value} = window.selected or {}
  local dot = dot_of(window)
  local sends, shown = false, false
  for _, one in ipairs(commands(window.tag, true)) do
    if one.word == "Send" then sends = true end
  end
  -- The words of a comment that the page has just shown are selected too.
  for _, one in ipairs(going.sheet(window).marks) do
    shown = shown or (its["jumped"] == true and one.kind == "comment" and one.closed ~= true and one.on.from == dot.from and one.on.past == dot.past)
  end
  local act = require("lib.acts").of(key, { here = what["here"] == true, asking = going.typing(window).how == "words", words = after_bar(window) ~= "", selected = String.trim(Json.string_of(its["text"]) or "") ~= "", shown = shown, sends = sends, free = is_free(window), rendered = window.rendered, console = window.console ~= nil })
  if act == "comment" then return enter(window, what, does, true) end
  if act == "answer" then return going.commented(window) end
  if act == "send" or act == "now" then return send(window, act == "now") end
  if act == "enter" then
    tell({ kind = "cursor", id = window.id, body = true, to = Lines.units(window.body, #window.body) })
    going.enters(window)
  end
  if act ~= "run" then return true end
  local text = String.trim(Json.string_of(what["lines"]) or Json.string_of(its["text"]) or "")
  if text == "" and not window.rendered then
    text = String.trim(window.body:match("[^\n]*", Lines.start(window.body, Lines.at(window.body, dot.from))) or "")
  end
  if text == "" then return true end
  return does(window, "run " .. if window.input == true then (text:gsub("%s*\n%s*", " ")) else Lines.joined(text) end)
end

going.commented = function(window: Part): (true) | (nil, Failure)
  local dot = dot_of(window)
  local next_one, first: Drawing.Mark?, Drawing.Mark? = nil, nil
  for _, one in ipairs(going.sheet(window).marks) do
    if one.kind ~= "comment" or one.closed == true then continue end
    if first == nil or one.on.from < first.on.from then first = one end
    if one.on.past >= dot.from and (next_one == nil or one.on.from < next_one.on.from) then
      next_one = one
    end
  end
  local its = next_one or first
  if its == nil then return nil, Failure.new("Comment: select some words first") end
  return going.comment(window, assert(Json.encode({ id = its.id })))
end

going.keys = function()
  if going.shortcuts == nil then return end
  local own = Own.own()
  tell({ kind = "shortcuts", shortcuts = going.shortcuts, own = if #own > 0 then own else nil end })
end

going.target = function(part: Part?, word: Words.Word): Part?
  local does = word.does:match("^%S+")!
  if word.page or (part == nil and (does == "talk" or does == "draw")) then return nil end
  if does == "swap" and part == nil then return going.recent() end
  if does == "delcol" or word.does == "sort" then
    return if part == nil then active_column() elseif part.windows ~= nil then part else column_of(part) end
  end
  if part ~= nil and (part.windows == nil or COLUMN[does] ~= nil) then return part end
  return if COLUMN[does] ~= nil then active_column() else going.recent() end
end

going.recent = function(): Part?
  local recent = parts[going.recently]
  if recent ~= nil and recent.waits == nil and recent.away ~= true then return recent end
  return (active_column().windows or {})[1] or ordered()[1]
end

going.retag = function(part: Part?, tag: string)
  if part ~= nil then
    going.links(part)
    part.tag = tag
    tagged(part)
    if part.windows == nil then
      colored(part)
      happened(part, { kind = "tag", typed = by_person })
    end
  else
    page_tag = tag
    changed({ kind = "tag", id = "page", text = page_tag })
    worded("page", page_tag)
  end
  local _, line = halves(tag)
  going.typing(part):put(String.trim(line))
end

going.ran = function(part: Part?, line: string)
  -- In the bar, this line would show its list again.
  if going.picking_word(line) then return end
  if part == nil then
    Past.add(going.past, line)
  else
    part.past = part.past or Past.new()
    Past.add(part.past!, line)
  end
end

going.entry = function(part: Part, text: string, after: integer)
  local body = part.body:sub(1, assert(part.console)) .. text
  remember(part, body, false)
  set_body(part, body)
  offer(part)
  tell({ kind = "cursor", id = part.id, body = true, to = Lines.units(body, #body - after) })
end

--- `past up` writes the line that ran before the one in the bar, and `past down` the one after it. The answer is the tag and the position of the cursor.
--- `past up body` and `past down body` do the same with the line that the person types in the text of a console.
going.recall = function(part: Part?, how: string): (true) | (nil, Failure)
  if part ~= nil and part.console ~= nil and String.ends_with(how, " body") then
    going.completed()
    local entered = part.entered
    local line = if entered ~= nil then Past.step(entered, String.trim(part.body:sub(part.console! + 1)), how == "up body") else nil end
    if line ~= nil then going.entry(part, line, 0) end
    return true
  end
  local left, right = halves(if part ~= nil then part.tag else page_tag end)
  local past = if part ~= nil then part.past else going.past end
  local line = if past ~= nil then Past.step(past, String.trim(right), how == "up") else nil end
  if line == nil then return true end
  local tag = left:gsub("%s*$", "") .. " | " .. line
  going.retag(part, tag)
  tell({ kind = "cursor", id = if part ~= nil then part.id else "page" end, to = Lines.units(tag, #tag) })
  return true
end

--- Shows the list, or takes it away if there is none.
going.picked = function(id: string)
  local now = going.picking
  local shown: mut {Host.Choice} = {}
  local none: {Palette.Item} = {}
  for n, one in ipairs(if now ~= nil then now.shown else none end) do
    shown[n] = { text = one.text, note = one.note, here = if one.on ~= nil then true else nil end }
  end
  tell({ kind = "choices", id = id, choices = if #shown > 0 then shown else nil end, at = if now == nil then nil elseif #shown == 0 then 0 else now.at end })
end

--- Returns all that `Go` or `Do` can choose in the tag of `part`, or of the page. The list is in the place of that tag, so `Do` begins with the commands of
--- the tag. In the page, those of the window where the person was come before them. With `Go`, the window where the person is comes after the other windows, so that Enter goes to the one before.
going.choices = function(word: string, part?: Part): {Palette.Item}
  local folder = folder_of(part or going.recent() or active_column())
  if word == "Do" then
    local near: mut {Palette.Near} = {}
    local function add(id: string, tag: string, window?: Part)
      local words: mut {string} = {}
      local none = String.split(if window ~= nil then going.none(window) else "" end, " ")
      for _, one in ipairs(commands(tag, window ~= nil)) do
        if index_of(none, one.word) == nil then words[#words + 1] = one.word end
      end
      near[#near + 1] = { id = id, words = words }
    end
    local window = part or going.recent()
    if window ~= nil then
      add(window.id, window.tag, if window.windows == nil then window else nil end)
    end
    if part == nil then add("page", page_tag) end
    return Palette.commands(near, Own.apps(), Own.app, going.shortcuts or {}, #columns)
  end
  local all: mut {Palette.Item} = {}
  local windows: mut {Part} = {}
  local open_now: mut {string: boolean} = {}
  for _, one in ipairs(ordered()) do
    if one.away ~= true and one.waits == nil then windows[#windows + 1] = one end
  end
  local order: mut {string: integer} = {}
  for n, one in ipairs(windows) do
    order[one.id] = if one.id == going.recently then 1000 else n - 1000 * (one.turn or 0) end
  end
  table.sort(windows, function(a: Part, b: Part): boolean return order[a.id]! < order[b.id]! end)
  for _, one in ipairs(windows) do
    local name = name_of(one)
    if name ~= "" then open_now[place(name)] = true end
    all[#all + 1] = { text = if name ~= "" then short(place(name)) else String.trim((halves(one.tag))) end, note = tostring(index_of_part(columns, column_of(one))) .. Lines.letter(index_of_part(column_of(one).windows!, one)), does = one.id }
  end
  for _, root in ipairs(if folder == HOME or String.starts_with(folder, HOME .. "/") then { HOME } else { folder, HOME } end) do
    for _, name in ipairs(Palette.files(root)) do
      local path = root .. "/" .. name
      if open_now[path] ~= true then all[#all + 1] = { text = short(path), does = path } end
    end
  end
  return all
end

--- Returns true if `line` is `Go` or `Do` with or without other words, or the start of it.
going.picking_word = function(line: string): boolean
  local bare = String.trim(line)
  return bare == "" or bare == "G" or bare == "D" or bare:match("^Go%f[%A]") ~= nil or bare:match("^Do%f[%A]") ~= nil
end

--- Follows the line that the person types in a tag: after `Go` or `Do` and a space, the tag has a list. The words for an agent have none.
going.picks = function(part: Part?)
  local id = if part ~= nil then part.id else "page" end
  local _, line = halves(if part ~= nil then part.tag else page_tag end)
  line = line:gsub("^%s+", "")
  local word, query = line:match("^(%a%a)%s+(.*)$")
  local lists = (word == "Go" or word == "Do") and (part == nil or part.input ~= true) and not Own.mine(word!)
  local now = going.picking
  if now ~= nil and (not lists or now.id ~= id) then
    going.picking = nil
    going.picked(now.id)
    going.mode(parts[now.id], false)
    now = nil
  end
  if not lists then return end
  going.typing(part):list()
  local list: Palette.Going = if now ~= nil and now.word == word then now else { id = id, word = assert(word), items = going.choices(assert(word), part), shown = {}, at = 1, query = "" } end
  list.query, list.at = String.trim(assert(query)), 1
  list.shown = Palette.best((list.query:gsub(":%d+$", "")), list.items, 12)
  going.picking = list
  going.picked(id)
  if now == nil then going.mode(part, false) end
end

--- `pick WHAT` handles the list below `Go` and `Do`:
--- - `Go` or `Do`: lets the page write that word in its tag. If the list is there, takes the chosen line
--- - `Go WORDS` or `Do WORDS`: takes the chosen line, or the best one for these words
--- - a number: takes that line
--- - `up`, `down`: chooses another line
--- - `write`: writes the chosen line in the tag
--- - `end`: takes the list and its word away, and the line from before comes back
--- - `gone`: the cursor has left the tag
going.pick = function(part: Part?, text: string): (true) | (nil, Failure)
  local word, query = text:match("^(%a+)%s*(.*)$")
  if word ~= "Go" and word ~= "Do" then word = nil end
  local now = going.picking
  if now ~= nil and (if word ~= nil then now.word ~= word or now.query ~= query else now.id ~= (if part ~= nil then part.id else "page" end) end) then
    now = nil
  end
  local is_shown = now ~= nil
  if now == nil then
    if word == nil then
      -- The person deleted the word, so the list ended before.
      local line = going.typing(part)
      if line.how == "list" and (text == "end" or text == "gone") then
        going.retag(part, String.trim((halves(if part ~= nil then part.tag else page_tag end))) .. " | " .. line:back())
        going.mode(part, text == "end")
      end
      return true
    end
    if query == "" then
      tell({ kind = "does", id = "page", how = word })
      return true
    end
    local items = going.choices(word!)
    now = { id = "page", word = word!, items = items, shown = Palette.best((query!:gsub(":%d+$", "")), items, 1), at = 1, query = assert(query) }
  end
  local list = now!
  local its = parts[list.id]
  local left, right = halves(if its ~= nil then its.tag else page_tag end)
  local tag = String.trim(left) .. " | "
  local count, line = #list.shown, list.query:match(":%d+$") or ""
  if text == "up" or text == "down" then
    if count > 0 then list.at = (list.at - 1 + (if text == "up" then -1 else 1 end)) % count + 1 end
    going.picked(list.id)
    return true
  end
  local one = list.shown[math.tointeger(tonumber(text)) or list.at]
  if text == "write" then
    if one == nil then return true end
    tag = tag .. list.word .. " " .. one.text .. line
    going.retag(its, tag)
    tell({ kind = "cursor", id = list.id, to = Lines.units(tag, #tag) })
    going.picks(its)
    return true
  end
  if is_shown then
    going.picking = nil
    going.picked(list.id)
    right = String.trim(right)
    -- The line that the word replaced comes back. The word does not stay without its list, as it would hide the commands of the tag again.
    local back = going.typing(its):back()
    if right == "" or String.starts_with(right .. " ", list.word .. " ") then
      going.retag(its, tag .. back)
    end
    going.mode(its, text == "end" or (its == nil and text ~= "gone"))
  end
  if text == "end" or text == "gone" then return true end
  if one == nil then
    return nil, Failure.new(list.word .. ": " .. (if list.word == "Go" then "no window or file" else "no command" end) .. " has the letters " .. list.query)
  end
  if list.word == "Do" then
    local on = one.on or list.id
    -- The window of the command can have closed in the meantime.
    if on ~= "page" and parts[on] == nil then return true end
    -- A command of the tag of a window is a press on it: a program that takes lines would get any other word as a message.
    return control(parts[on], (if one.on ~= nil and on ~= "page" then "press " else "run " end) .. one.does)
  end
  local window = parts[one.does]
  if window ~= nil and line == "" then
    focus(window)
    return true
  end
  return open(its or going.recent() or active_column(), (if String.starts_with(one.does, "/") then one.does else place(one.text) end) .. line)
end

going.notice = function(text: string)
  going.noticed, going.passing = going.noticed + 1, text
  local mine = going.noticed
  local function says_it()
    -- The matches of a completion are there now, and the words follow them.
    if going.completing == nil or going.completing!.id ~= "page" then
      tell({ kind = "status", id = "page", html = Shown.line(going.passing or going.status) })
    end
  end
  says_it()
  Poll.spawn(function()
    if Clock.sleep(Clock.seconds(5)) == nil or mine ~= going.noticed then return end
    going.passing = nil
    says_it()
  end)
end

going.completed = function()
  local was = going.completing
  if was == nil then return end
  going.completing = nil
  local part = parts[was.id]
  if was.id == "page" then
    tell({ kind = "status", id = "page", html = Shown.line(going.passing or going.status) })
  elseif part ~= nil and part.windows == nil then
    told_status(part)
  elseif part ~= nil then
    tell({ kind = "status", id = part.id, html = "" })
  end
end

--- `complete WHAT` completes the word at the cursor in a tag. WHAT is JSON:
--- - `at`: the position of the cursor
--- - `tag`: the text of the tag that the person sees
--- - `how`: `next` for `Tab`, `last` for `Shift+Tab`, `back` to return to the typed word, or `end` to keep the tag as it is
--- - `match`: the number of a match, instead of `how`
--- - `body`: whether the word is in the last line of a console. `tag` is then that line, and what the person typed in it takes the place of the tag.
---
--- The answer is the tag, the position of the cursor (`cursor`) and the matches in the `status`.
going.complete = function(part: Part?, text: string): (true) | (nil, Failure)
  local what, why = Json.decode_object(text)
  if what == nil then return nil, why end
  local id = if part ~= nil then part.id else "page" end
  local how, match = Json.string_of(what["how"]) or "", Json.integer_of(what["match"])
  local console = if part ~= nil then part.console else nil end
  local in_body = console ~= nil and (what["body"] == true or (match ~= nil and going.completing ~= nil and going.completing!.body))
  local function tag_now(): string
    if part ~= nil and in_body then return part.body:sub(assert(part.console) + 1) end
    return if part ~= nil then part.tag else page_tag end
  end
  local tag = tag_now()
  if going.completing ~= nil and (going.completing!.id ~= id or going.completing!.body ~= in_body or going.completing!.tag ~= tag) then
    going.completed()
  end
  --- Writes `word` in the place of the typed word.
  local function fill(now: Complete.Going, word: string)
    now.tag = now.before .. word .. now.after
    if part ~= nil and in_body then
      now.cursor = Lines.units(now.tag, #now.before + #word)
      going.entry(part, now.tag, #now.after)
      return
    end
    going.retag(part, now.tag)
    now.cursor = Lines.units(now.tag, #now.before + #word)
    tell({ kind = "cursor", id = id, to = now.cursor })
  end
  --- Writes a match that needs no choice any more.
  local function choose(now: Complete.Going, one: Complete.Match)
    fill(now, one.text .. (if String.ends_with(one.text, "/") or now.after:find("^%s") ~= nil then "" else " " end))
    going.completed()
  end
  --- Shows the matches.
  local function list(now: Complete.Going)
    if part ~= nil and part.windows == nil then
      told_status(part)
    else
      tell({ kind = "status", id = id, html = Complete.list(now) })
    end
  end
  local was = going.completing
  if match ~= nil or how == "end" or how == "back" then
    if was == nil then return true end
    local one = if match ~= nil then was.matches[match] else nil end
    if one ~= nil then
      choose(was, one)
      return true
    end
    if how == "back" then fill(was, was.typed) end
    going.completed()
    return true
  end
  local seen, cursor = Json.string_of(what["tag"]) or "", Json.integer_of(what["at"]) or 0
  if in_body and String.ends_with(seen, tag) then
    -- The output before the typed text, such as the prompt, does not count.
    cursor = cursor - Lines.units(seen, #seen - #tag)
    seen = tag
    if cursor < 0 then return true end
  end
  -- A second quick Tab can come before the page shows the answer to the first one.
  local late = seen ~= tag
  if late and was == nil then return true end
  if was ~= nil and not late and cursor ~= was.cursor then
    going.completed()
  elseif was ~= nil then
    local count = #was.matches
    was.at = if how == "last" then (if was.at <= 1 then count else was.at - 1 end) else was.at % count + 1 end
    fill(was, was.matches[was.at]!.text)
    list(was)
    return true
  end
  local at = Lines.byte(tag, cursor)
  local is_window = part ~= nil and part.windows == nil
  local asking = part ~= nil and part.windows == nil and going.typing(part).how == "words"
  local folder = if part ~= nil then part.folder or folder_of(part) else HOME end
  local names: mut {string} = {}
  for _, one in ipairs(ordered()) do
    if one ~= part and prints(one) then
      names[#names + 1] = seen_from(place(name_of(one)), folder)
    end
  end
  table.sort(names)
  -- The windows that can receive the text of this one: their names, then their ids.
  local links: mut {string}? = if part ~= nil and part.compose == true then {} else nil end
  local link_ids: mut {string} = {}
  if part ~= nil and links ~= nil then
    for _, one in ipairs(ordered()) do
      if one ~= part and one.input == true then
        local name = called_by(one, part.id)
        links[#links + 1], link_ids[#link_ids + 1] = name, one.id
      end
    end
  end
  local commands_here: mut {string} = {}
  local known = if part == nil then { "New", "Back", "Newcol", "Tidy", "Map", "Lock", "Talk", "Draw", "Restart" }
    elseif is_window then { "New", "Look", "Next", "Previous", "More", "Less", "All", "Run", "Comment", "Bar", "Back", "Edit", "View", "Get", "Put", "Undo", "Redo", "Send", "Now", "Stop", "Del", "Map", "Talk" }
    else { "New", "Sort", "Map", "Delcol" } end
  for _, one in ipairs(Able.of(known)) do
    commands_here[#commands_here + 1] = one
  end
  for _, one in ipairs({ "Left", "Right", "Column" }) do
    commands_here[#commands_here + 1] = one
  end
  -- The other words that are in this tag already, such as `Model`.
  for _, one in ipairs(commands(tag, is_window)) do
    if (at < one.from or at > one.last) and index_of(commands_here, one.word) == nil then
      commands_here[#commands_here + 1] = one.word
    end
  end
  local none: {string: Json.Value} = {}
  local held = if part ~= nil then part.selected or none else none end
  local about = String.trim(Json.string_of(held["text"]) or "") ~= "" and held["jumped"] ~= true
  local before = tag:sub(1, at)
  -- For the shell that reads the line, the window has no commands.
  if in_body then before, commands_here = "|" .. before, {} end
  local found = Complete.find({
    before = before,
    comment = about or asking, links = links, link_ids = link_ids,
    prose = is_window and (about or asking or (part ~= nil and part.input == true)),
    named = is_window, commands = commands_here, windows = names, columns = #columns,
    place = function(name: string, first: boolean): string
      return place(name, if first then "" else folder .. "/" end)
    end,
    programs = function(): {string}
      local all: mut {string} = {}
      for _, name in ipairs(Able.of(Own.apps())) do
        all[#all + 1] = name
      end
      local shells, unread = Complete.shell()
      if shells == nil and part ~= nil then trouble(part, tostring(unread)) end
      for _, name in ipairs(shells or {}) do
        all[#all + 1] = name
      end
      return all
    end,
  })
  local word, all_matches = found.word, found.matches
  -- The tag can change while the shell lists its commands.
  if tag_now() ~= tag or (part ~= nil and parts[id] ~= part) or #all_matches == 0 then
    return true
  end
  local now: Complete.Going = { id = id, before = tag:sub(1, at - #word), typed = word, after = tag:sub(at + 1), matches = all_matches, cursor = Lines.units(tag, at), at = 0, tag = tag, body = in_body }
  if #all_matches == 1 then
    choose(now, all_matches[1]!)
    return true
  end
  going.completed()
  going.completing = now
  local shared = Complete.shared(all_matches)
  if #shared > #word or (#shared == #word and shared ~= word) then fill(now, shared) end
  list(now)
  return true
end

-- The dev server of the page sends these files. The windows that run a changed app by its name run it again, and those that show a changed file show the new
-- text. If the person changed or deleted one of the files, the page loads again, and boot.tl decides what stays.
going.came = function(text: string): (true) | (nil, Failure)
  local files, why = Json.decode_object(text)
  if files == nil then return nil, why end
  local apps: mut {string: boolean} = {}
  local paths: mut {string: boolean} = {}
  for name, value in pairs(files) do
    local mine, made, new = HOME .. "/" .. name, HOME .. "/.made/" .. name, Json.string_of(value) or ""
    if Own.path(name) ~= mine or Fs.read(mine) ~= Fs.read(made) or Fs.write(mine, new) == nil or Fs.write(made, new) == nil then
      going.keep()
      tell({ kind = "restart" })
      return true
    end
    paths[mine] = true
    local app = name:match("^apps/([^/]+)/")
    if app ~= nil then apps[app] = true end
  end
  for _, one in ipairs(ordered()) do
    if one.windows ~= nil then
      continue
    elseif apps[(one.ran or ""):match("^[%w_-]+") or ""] == true then
      shell(one, one.ran!, nil, nil, nil, true)
    elseif not one.changed and not prints(one) and paths[place(name_of(one))] == true then
      local ok, unread = get(one)
      if ok == nil then return nil, unread end
    end
  end
  return true
end

--- A part and its share in a layout.
local record Row
  --- Nil for a column that is gone.
  part?: Part
  --- The name of a column that is gone.
  name?: string
  --- Whether the page showed the column.
  seen?: boolean
  size: number
  windows: {Row}
end

--- Arranges the columns and windows according to `text`, a layout that a program read before:
--- - A window that is gone is left out. A column that is gone comes back if one of its windows is still there.
--- - A window that came since then stays in its column. If that is not a column of the layout, the window moves to the last one, and its column closes.
local function lay(text: string): (true) | (nil, Failure)
  local rows, why = Json.decode_array(text)
  if rows == nil then return nil, why end
  local seen: mut {string: boolean} = {}
  --- Returns the part of a row and its share. The part is `false` if it is gone.
  local function read(row: Json.Value, column: boolean): (Part | false, number) | (nil, Failure)
    local one = Json.object_of(row) or {}
    local id, size = Json.string_of(one["id"]) or "", Json.number_of(one["size"]) or 0
    local part = parts[id]
    local gone = part == nil or part.waits ~= nil
    if (not gone and (part!.windows ~= nil) ~= column) or seen[id] == true or not (size > 0) then
      return nil, Failure.new("layout: " .. id .. " occurs twice, has no size, or is no " .. (if column then "column" else "window" end))
    end
    seen[id] = true
    if gone then return false, size end
    return part!, size
  end
  local all: mut {Row} = {}
  for _, row in ipairs(rows) do
    local column, size = read(row, true)
    if column == nil then return nil, size end
    local windows: mut {Row} = {}
    local its = Json.object_of(row) or {}
    for _, one in ipairs(Json.array_of(its["windows"]) or {}) do
      local window, share = read(one, false)
      if window == nil then return nil, share end
      if window ~= false then
        windows[#windows + 1] = { part = window, size = share, windows = {}, seen = (Json.object_of(one) or {})["seen"] == true }
      end
    end
    if column ~= false then
      all[#all + 1] = { part = column, size = size, windows = windows, seen = its["seen"] == true }
    elseif #windows > 0 then
      all[#all + 1] = { name = Json.string_of(its["name"]), size = size, windows = windows, seen = its["seen"] == true }
    end
  end
  --- The windows that the layout does not name, and their columns.
  local others: mut {{Part}} = {}
  for _, column in ipairs(columns) do
    for _, window in ipairs(column.windows or {}) do
      if seen[window.id] ~= true then others[#others + 1] = { window, column } end
    end
  end
  if #all == 0 then
    return nil, Failure.new("layout: none of its columns and windows is on the page now")
  end
  local before = { table.unpack(columns) }
  local back: mut {Part} = {}
  local first, widths: string, mut {number} = "", {}
  local tops: mut {string: string} = {}
  while #columns > 0 do table.remove(columns) end
  for _, one in ipairs(all) do
    local column = one.part
    if column == nil then
      column = new_column(true)
      -- Another column can have the name by now.
      if one.name ~= nil and going.column(one.name!) == nil then column.name = one.name end
      back[#back + 1] = column
    end
    columns[#columns + 1] = column
    if one.seen == true then
      widths[#widths + 1] = one.size
      if #widths == 1 then first = column.id end
    end
    local windows = assert(column.windows)
    while #windows > 0 do table.remove(windows) end
    local had, has = 0.0, 0.0
    for _, each in ipairs(one.windows) do
      had, has = had + assert(each.part).size, has + each.size
    end
    for _, each in ipairs(one.windows) do
      local window = assert(each.part)
      if math.abs((window.size / had) - (each.size / has)) > 0.001 then
        going.view.given[column.id] = nil
      end
      if each.seen == true and tops[column.id] == nil then tops[column.id] = window.id end
      window.size = each.size
      windows[#windows + 1] = window
    end
  end
  for _, one in ipairs(others) do
    put_in(if seen[one[2]!.id] == true then one[2]! else assert(columns[#columns]) end, one[1]!)
  end
  for _, column in ipairs(before) do
    if seen[column.id] ~= true then
      parts[column.id] = nil
      for _, one in pairs(parts) do
        if one.waits == column.id then one.waits = columns[#columns]!.id end
      end
    end
  end
  going.follow()
  going.view:take(first, widths)
  for column, id in pairs(tops) do
    going.view.tops[column] = id
  end
  laid()
  for _, column in ipairs(back) do
    told(column)
  end
  return true
end

--- Resolves the path of a window's file for a program in the window `asker`.
local function find(path: string, asker?: string): (Part | false, string) | (nil, Failure)
  local id, file = path:match("^(.+)/(%a+)$")
  if id == "page" and file ~= nil then return false, file end
  local from = if asker ~= nil then parts[asker] else nil end
  local part = if id ~= nil then parts[id] or window_of(id, if from ~= nil then folder_of(from) .. "/" else nil end) else nil end
  if part == nil or file == nil then return nil, Failure.new(path .. ": there is no such file") end
  return part, file
end

local function read(path: string, asker?: string): (string) | (nil, Failure)
  if path == "" then
    local out: mut {string} = {}
    for _, window in ipairs(ordered()) do
      local first = State.first(window.records or {})
      local status = (String.split(if first ~= nil then State.words(first) else window.status or (if window.running ~= nil then "running" else "" end) end, "\n")[1] or "") .. (if window.away == true then " (hidden)" else "" end)
      out[#out + 1] = window.id .. (if name_of(window) == "" then "" else " " .. called_by(window, asker) .. (if status == "" then "" else " " .. status end) end) .. "\n"
    end
    return table.concat(out)
  end
  local part, file = find(path, asker)
  if part == nil then return nil, file end
  if part == false then
    if file == "tag" then
      return page_tag
    elseif file == "layout" then
      return assert(Json.encode_any(going.layout())) .. "\n"
    elseif file == "status" then
      return going.status
    elseif file == "comments" then
      return going.comments()
    elseif file == "info" then
      going.info = nil
      tell({ kind = "info" })
      for _ = 1, 300 do
        if going.info ~= nil or Clock.sleep(Clock.ms(10)) == nil then break end
      end
      local info = going.info
      if info == nil then return nil, Failure.new("the host does not say how it is") end
      return info .. "\n"
    end
  elseif file == "tag" then
    return part.tag
  elseif file == "ran" and part.windows == nil then
    return part.ran or ""
  elseif file == "status" then
    return part.status or ""
  elseif part.windows == nil and file == "state" then
    -- The record that the window shows is first.
    local first = State.first(part.records or {})
    local all: mut {Json.Value} = {}
    if first ~= nil then all[1] = State.plain(first) end
    for _, one in ipairs(part.records or {}) do
      if one ~= first then all[#all + 1] = State.plain(one) end
    end
    return assert(Json.encode(Json.array(all))) .. "\n"
  elseif part.windows == nil and file == "drawing" then
    return going.sheet(part):text()
  elseif part.windows == nil and file == "body" then
    return part.body
  elseif part.windows == nil and file == "sel" then
    -- The host does not know a hidden window.
    if part.waits ~= nil then return "" end
    part.choosing = true
    tell({ kind = "sel", id = part.id })
    for _ = 1, 300 do
      if part.choosing ~= true or Clock.sleep(Clock.ms(10)) == nil then break end
    end
    if part.choosing == true then
      return nil, Failure.new(path .. ": the host does not say what is selected")
    end
    -- A place that this program shows, such as that of a link, is not what the person selected.
    local its = part.selected
    return if its == nil or its["jumped"] == true or String.trim(Json.string_of(its["text"]) or "") == "" then "" else quoted_of(part, its) end
  elseif part.windows == nil and file == "to" then
    -- A program that takes lines gets the words of its own window.
    local to = if part.input == true then part else reader(part) end
    return if to ~= nil then to.id else "" end
  elseif part.windows == nil and file == "ctl" then
    return assert(Json.encode_any(state(part))) .. "\n"
  elseif part.windows == nil and file == "values" then
    -- Wait until a view has read the whole text, then return the values of the forms.
    for _ = 1, 400 do
      if part.awaits ~= true or Clock.sleep(Clock.ms(5)) == nil then break end
    end
    part.awaits = false
    return assert(Json.encode(values_in(part) or {})) .. "\n"
  end
  return nil, Failure.new(path .. ": cannot be read")
end

--- The commands of a host after which the active window stays the same, or this program names it. If one fails because something else has changed the
--- layout since, the person gets no error: the host has the new layout.
local QUIET <const>: {string: boolean} = { move = true, drop = true, divide = true, first = true, dot = true, next = true, previous = true, leaves = true }

--- Writes `data` to a path. `person` is true if the page made the change and already shows it. `on` is then the number of the last update of the body
--- that the page had.
local function write(path: string, data: string, person: boolean, asker?: string, ask?: string, on?: integer, lines?: integer, cursor?: integer): (true) | (nil, Failure)
  if person and path == "page/again" then
    -- The page has loaded again and needs the whole state. This program continues from its state in the last page (worker.js).
    -- If this program has changed, the page loads again and starts the new one.
    if Own.source("windows") ~= going.source then
      going.keep()
      tell({ kind = "restart" })
      return true
    end
    local _ = going.dress(Own.text("theme.tl"))
    going.strip()
    going.signed = ""
    laid(nil, true)
    going.completing = nil
    if going.picking ~= nil then
      local _, _ = going.pick(parts[going.picking!.id], "gone")
    end
    for _, part in pairs(parts) do
      if part.waits ~= nil then continue end
      -- The search and the microphone are off in a new page.
      part.finds, part.line = nil, nil
      told(part)
      if part.listens ~= nil or (part.talks or ""):find("](!Enter ", 1, true) == nil then
        part.talks, part.listens = nil, nil
      end
      if part.windows == nil then told_status(part) end
    end
    going.saying = nil
    changed({ kind = "tag", id = "page", text = page_tag })
    worded("page", page_tag)
    tell({ kind = "status", id = "page", html = Shown.line(going.passing or going.status) })
    going.keys()
    -- The new page does not know which window was the active one. On a phone, only that one is in view.
    local last = parts[going.recently]
    if last ~= nil and last.windows == nil and last.waits == nil then
      local column = column_of(last)
      if going.view:has(index_of_part(columns, column)) and going.view:shows(column.id, index_of_part(column.windows or {}, last)) then
        going.named = last.id
        tell({ kind = "active", id = last.id })
      end
    end
    tell({ kind = "ready" })
    return true
  end
  if person and path == "page/room" then
    local said, why = Json.decode_object(data)
    if said == nil then return nil, why end
    sizes.page = Json.number_of(said["width"]) or 0
    local least = Json.number_of(said["least"])
    if least ~= nil then
      local view = going.view
      local single = said["single"] == true
      if view.width ~= sizes.page or view.least ~= least or view.single ~= single then
        local was = Json.encode_any(going.layout())
        local last = parts[going.recently]
        local mine = if last ~= nil and last.windows == nil and last.waits == nil then index_of_part(columns, column_of(last)) else 0 end
        local seen = view:has(mine)
        view.width, view.least, view.single = sizes.page, least, single
        view:settle()
        for _, column in ipairs(columns) do
          local _ = view:reveal(column.id, going.recently)
        end
        -- The column of the person stays in view when the page gets narrow.
        if seen and not view:has(mine) then view.first = view.columns[mine - view:fits() + 1]! end
        if Json.encode_any(going.layout()) ~= was then going.shows() end
      end
    end
    local zone, _ = Time.zone(Json.string_of(said["zone"]) or Shown.zone.name)
    if zone ~= nil and zone.name ~= Shown.zone.name then
      Shown.zone = zone
      for _, one in pairs(parts) do
        if #(one.times or {}) > 0 or #(one.blocks or {}) > 0 then drawn(one) end
        if #(one.said or {}) > 0 then going.drawn(one, false) end
      end
    end
    for _, row in ipairs(Json.array_of(said["parts"]) or {}) do
      local one = Json.object_of(row) or {}
      local id, height = Json.string_of(one["id"]) or "", Json.number_of(one["height"])
      if height ~= nil then
        -- A page that is very low has no room for a column.
        if height > 0 then sizes.columns[id] = height end
      else
        sizes.windows[id] = { tag = Json.number_of(one["tag"]) or MOST.tag, text = Json.number_of(one["text"]) or 0, high = Json.number_of(one["high"]), most = Json.number_of(one["most"]) }
      end
    end
    local moved = false
    for _, column in ipairs(columns) do
      moved = going.fixes(column) or moved
    end
    if moved then going.shows(nil, true) end
    return true
  end
  if person and path == "page/info" then
    going.info = data
    return true
  end
  -- The answer to `sel`. It is no act of the person, so the active window stays the same.
  local chosen = if person then parts[path:match("^(%w+)/sel$") or ""] else nil end
  if chosen ~= nil then
    going.shown = on
    return going.selects(chosen, data)
  end
  local by = parts[asker or ""]
  -- What a word does is what the person did who ran it, in a tag or just now in a console.
  by_person, going.asker = person or (by ~= nil and (by.word == true or (by.typed_at ~= nil and Clock.monotonic_ns() - by.typed_at! < Clock.seconds(5)))), asker or ""
  if path == "page/drop" then return dropped(data) end
  if person and path == "page/came" then return going.came(data) end
  --- The first byte and the length of new text in a body that someone other than the person changed.
  local new_at, new_bytes = 0, 0
  local part, file = find(path, asker)
  if part == nil then return nil, file end
  if part ~= false and file ~= "say" and file ~= "status" and file ~= "marks" and file ~= "drawing" and file ~= "state" and file ~= "answer" and (file ~= "ctl" or going.opens(data)) and (part.away ~= true or part.quiet == true) then
    appear(part)
    if asker == part.id then going.leads(part) end
  end
  -- The same applies to the window that a program shows after a press.
  local shower = if asker ~= nil then parts[asker] else nil end
  if part ~= false and file == "ctl" and String.trim(data) == "show" and shower ~= nil and shower ~= part and Clock.monotonic_ns() - (shower.goes or -Clock.seconds(5)) < Clock.seconds(5) then
    shower.goes = nil
    tell({ kind = "came", id = part.id })
  end
  -- `where` also comes when a text scrolls by itself, and the person can move a window while they are in another one.
  if person and part ~= false and file ~= "where" and (file ~= "ctl" or QUIET[data:match("^%l*") or ""] == nil) then
    if part.windows ~= nil then active = part.id else going.chooses(part) end
  end
  -- A host asks for a picture by itself. The cursor that leaves a tag is an act of the person.
  local act = data:match("^%l*") or ""
  if person and file ~= "where" and (file ~= "ctl" or act == "leaves" or (act ~= "picture" and QUIET[act] == nil)) then
    going.acts = going.acts + 1
  end
  if file == "ctl" then
    going.shown = on
    for line in String.lines(data) do
      local ok, why = control(if part == false then nil else part end, line)
      if ok == nil then
        if person and QUIET[line:match("^%l*") or ""] == nil then
          trouble(if part == false then in_view(#columns) else part end, tostring(why))
        end
        return nil, why
      end
    end
    return true
  elseif file == "status" then
    if part == false and person then
      going.notice(data)
      return true
    end
    if part == false then
      going.status, going.passing, going.noticed = data, nil, going.noticed + 1
    else
      part.status = data
    end
    if part == false and going.completing ~= nil and going.completing!.id == "page" then
      return true
    end
    if part == false then
      tell({ kind = "status", id = "page", html = Shown.line(data) })
    else
      told_status(part)
      going.log(part, "state")
      happened(part, { kind = "status", text = data })
    end
    return true
  elseif file == "state" and part ~= false and part.windows == nil then
    if not State.right(data) then
      return nil, Failure.new(path .. ": write a report, such as state=done")
    end
    going.reported(part, { data })
    return true
  elseif file == "say" and part ~= false and part.windows == nil then
    if part.input ~= true and part.console == nil and part.running == nil then
      return nil, Failure.new(path .. ": the program of that window does not take lines")
    end
    local event: mut {string: Json.Value} = { kind = "line", text = data }
    local from = if asker ~= nil then parts[asker] else nil end
    if part.cons ~= nil then
      local names = part.cons!.hold and from ~= nil and from ~= part
      Console.sends(part, (if names then ("From %s (window %s):\n"):format(called_by(from!, part.id), from!.id) else "" end) .. data)
      return true
    end
    if from ~= nil and from ~= part then
      event["from"], event["name"] = from.id, called_by(from, part.id)
    end
    if ask ~= nil then event["ask"] = ask end
    if not happened(part, event) then wake(part, event) end
    return true
  elseif file == "answer" and part ~= false then
    happened(part, { kind = "answer", text = data, ask = ask or "" })
    return true
  elseif file == "tag" then
    local tag = data:gsub("\n.*$", "")
    if part == false then
      page_tag = tag
    else
      -- The line from before the change can return.
      local _ = going.typing(part)
      -- A program can change the name of a window that shows no file, such as `+echo`, to that of a file.
      if not person and part.windows == nil and prints(part) and Fs.basename(part.holds or "+"):sub(1, 1) == "+" then
        part.holds = name_of(part)
      end
      local before = name_of(part)
      going.links(part)
      part.tag = tag
      -- The new name of a window names its folder. The program of a console says which one it has.
      if part.windows == nil and part.console == nil and name_of(part) ~= before then
        part.folder = nil
      end
    end
    local its = if part == false then "page" else part.id end
    if going.completing ~= nil and going.completing!.id == its and not going.completing!.body and going.completing!.tag ~= tag then
      going.completed()
    end
    local mine = if part == false then nil else part end
    if person then
      going.typed(mine)
      going.picks(mine)
    else
      local _, line = halves(tag)
      going.typing(mine):put(String.trim(line))
    end
  elseif part == false then
    if file == "layout" then
      return lay(data)
    end
    return nil, Failure.new(path .. ": cannot be written")
  elseif part.windows == nil and file == "add" then
    add_output(part, data)
    return true
  elseif part.windows == nil and file == "where" and person then
    part.where = data
    going.unkept = true
    return true
  elseif part.windows == nil and file == "marks" then
    part.marks = data
    going.remarked(part)
    return true
  elseif part.windows == nil and file == "drawing" then
    local ok, why = going.sheet(part):write(data, part.body)
    if ok == nil then return nil, Failure.new(path .. ": " .. tostring(why)) end
    if asker ~= nil or person then happened(part, { kind = file, typed = person }) end
    return true
  elseif part.windows == nil and file == "body" then
    if String.as_utf8(data) ~= data then
      return nil, Failure.new(path .. ": the text is not valid UTF-8")
    end
    local body = data
    if person then
      part.updates = part.updates or Updates.new()
      body = part.updates!:typed(data, part.body, on)
    end
    part.old = nil
    if part.body == body then return true end
    part.tinted = nil
    -- A program that draws its own window does not need this.
    local its = Updates.difference(part.body, body)
    local at, now = its.at, its.now
    if asker == part.id then
      part.steps, part.undone = nil, nil
    else
      remember(part, body, person)
    end
    if person and part.console ~= nil then
      Console.typed(part, body, lines)
      if going.completing ~= nil and going.completing!.id == part.id and going.completing!.body then
        going.completed()
      end
    else
      Console.moved(part, body)
      part.body = body
    end
    if person and part.sheet ~= nil then part.sheet!:follow(body) end
    if person then going.remarked(part) end
    if person and part.sections ~= nil then
      Outline.of(part)
      if cursor ~= nil then
        local bytes, more = Lines.byte(data, cursor), Updates.difference(data, body)
        bytes = if more.at <= bytes then bytes + #more.now - #more.was else bytes end
        Outline.open(part, bytes)
        -- A change at the start of the line below a closed section can add or remove a line break in it.
        Outline.open(part, bytes - 1)
      end
    end
    part.old = nil
    if not person and asker ~= part.id and data ~= "" then new_at, new_bytes = at, #now end
    if not prints(part) then
      part.changed = true
    end
    offer(part)
  else
    return nil, Failure.new(path .. ": cannot be written")
  end
  going.unkept = true
  if not person then
    if part ~= false and file == "body" then
      sent_body(part)
      drawn(part)
    else
      tell({ kind = "tag", id = if part == false then "page" else part.id end, text = data })
    end
  end
  if file == "tag" then
    worded(if part == false then "page" else part.id end, if part == false then page_tag else part.tag end, if part ~= false and part.windows == nil then part else nil end)
  end
  if part ~= false and (person or file == "tag") then colored(part) end
  if part ~= false and new_at > 0 then light(part, new_at, new_bytes) end
  if part ~= false and part.windows == nil and (person or asker ~= part.id) then
    happened(part, { kind = file, typed = person })
  end
  return true
end

--- Decodes the call in a line. Returns an empty table if there is none.
local function called(line: string): {string: Json.Value}
  local call, _ = Json.decode_object(line)
  return call or {}
end

--- Serves one program: each line that it sends is a call, and gets one line as the answer. After `follow`, the lines are the events of that window.
local function serve(conn: Net.Conn)
  local function reply(what: {string: Json.Value}): boolean
    return conn:write(assert(Json.encode(what)) .. "\n") ~= nil
  end
  for line in Stream.lines(conn, 64 << 20):each() do
    local call = called(line)
    local path, asker = Json.string_of(call["read"]), Json.string_of(call["from"])
    if path ~= nil then
      local data, why = read(path, asker)
      -- No other write can come between the read and the change, so no words are lost.
      if data ~= nil and call["take"] == true then
        local ok, unwritten = write(path, "", false, asker)
        if ok == nil then data, why = nil, unwritten end
        if data ~= nil then
          local taken = find(path, asker)
          data = fresh(data, if taken ~= nil and taken ~= false then name_of(taken) else "" end)
        end
      end
      reply(if data ~= nil then { data = data } else { error = tostring(why) } end)
    elseif Json.string_of(call["write"]) ~= nil then
      going.begun = ""
      local ok, why = write(Json.string_of(call["write"]) or "", Json.string_of(call["data"]) or "", false, asker, Json.string_of(call["ask"]))
      reply(if ok ~= nil then { data = "", began = going.begun } else { error = tostring(why) } end)
      -- A program can keep its connection open.
      going.stir()
    else
      local name = Json.string_of(call["follow"]) or ""
      local found: (false | Part)? = if name ~= "page" then find(name .. "/event", asker) else false end
      if found == nil or (found ~= false and found.windows ~= nil) then
        reply({ error = name .. ": there is no such window" })
      else
        local queue: Channel.Queue<string> = Channel.new({ capacity = 1024, overflow = "close" })
        if found == false then
          watchers[#watchers + 1] = { queue = queue, asker = asker or "" }
        else
          found.followers[#found.followers + 1] = { queue = queue, asker = asker or "" }
        end
        reply({ data = "" })
        if found ~= false and asker == found.id then
          for _, event in ipairs(found.waiting or {}) do
            local _, _ = queue:try_send(event)
          end
          found.waiting = nil
        end
        Poll.spawn(function()
          while true do
            local event = queue:receive()
            if event == nil or event == false or conn:write(event .. "\n") == nil then break end
          end
          local _, _ = conn:close()
        end)
        -- Wait until the program disconnects.
        while true do
          local more = conn:read(4096)
          if more == nil or more == false then break end
        end
        queue:close()
        if found ~= false then
          for i, one in ipairs(found.followers) do
            if one.queue == queue then
              table.remove(found.followers, i)
              break
            end
          end
        end
        for i, one in ipairs(watchers) do
          if one.queue == queue then
            table.remove(watchers, i)
            break
          end
        end
        return
      end
    end
  end
end

--- Returns what the files of the windows need (lib/acme.tl).
function Console.page(): Acme.Page
  --- Calls `does` with the window `id`.
  local function with(id: string, does: function(window: Part): (true) | (nil, Failure)): (true) | (nil, Failure)
    local window = parts[id]
    if window == nil or window.windows ~= nil then
      return nil, Failure.new("the window " .. id .. " is closed")
    end
    by_person, going.asker = false, ""
    local ok, why = does(window)
    going.stir()
    if ok == nil then return nil, why end
    return true
  end
  --- Shows a window whose program had not printed anything yet.
  local function comes(window: Part)
    if window.away ~= true or window.quiet == true then appear(window) end
  end
  return {
    columns = function(): {Acme.Column}
      local out: mut {Acme.Column} = {}
      for i, column in ipairs(columns) do
        local ids: mut {string} = {}
        local top: integer? = nil
        for n, one in ipairs(column.windows or {}) do
          ids[n] = one.id
          if top == nil and going.view:shows(column.id, n) then top = n end
        end
        out[i] = { id = column.id, name = column.name or column.id, windows = ids, top = if going.view:has(i) then top or 1 else nil end }
      end
      return out
    end,
    hidden = function(): {string}
      local out: mut {string} = {}
      for id, one in pairs(parts) do
        if one.waits ~= nil then out[#out + 1] = id end
      end
      table.sort(out)
      return out
    end,
    window = function(id: string): Acme.Window?
      local one = parts[id]
      if one == nil or one.windows ~= nil then return nil end
      local first = State.first(one.records or {})
      return { id = id, tag = one.tag, name = name_of(one), body = one.body, changed = one.changed, state = if first ~= nil then first.state else "" end, says = if first ~= nil then first.msg or "" else one.status or "" end, ran = one.ran or "", runs = one.running ~= nil, rendered = one.rendered, from = one.asker or "", point = one.console, holds = one.cons ~= nil and one.cons!.hold }
    end,
    dot = function(id: string): (Edit.Range) | (nil, Failure)
      -- This asks the host, which knows the selection of this moment.
      local text, why = read(id .. "/sel")
      local window = parts[id]
      if text == nil then return nil, why end
      if window == nil then return nil, Failure.new("the window " .. id .. " is closed") end
      by_person = true
      local at = dot_of(window)
      by_person = false
      return at
    end,
    make = function(column?: string): string
      local window = new_window(parts[column or ""] or active_column(), " | ")
      going.stir()
      return window.id
    end,
    control = function(id: string?, line: string): (true) | (nil, Failure)
      by_person, going.asker = false, ""
      local part: Part? = if id ~= nil then parts[id] else nil end
      if id ~= nil and part == nil then
        return nil, Failure.new("the window " .. id .. " is closed")
      end
      if part ~= nil and part.windows == nil and going.opens(line) and (part.away ~= true or part.quiet == true) then
        appear(part)
      end
      -- The view stays where it is, also if a column or a window comes or moves.
      local view = going.view
      local first, tops = view.first, view.tops
      local ok, why = control(part, line)
      local moved = view.first ~= first and parts[first] ~= nil
      if moved then view.first = first end
      for its, top in pairs(tops) do
        if view.tops[its] ~= nil and view.tops[its] ~= top and parts[top] ~= nil and column_of(parts[top]!).id == its then
          view.tops[its], moved = top, true
        end
      end
      if moved then going.shows(nil, true) end
      going.stir()
      if ok == nil then return nil, why end
      return true
    end,
    tag = function(id: string, tag: string): (true) | (nil, Failure)
      return with(id, function(_: Part): (true) | (nil, Failure)
        return write(id .. "/tag", tag, false)
      end)
    end,
    short = function(path: string): string
      local name = short(place(path))
      -- A word of the tags is no name.
      return if WORDS[name] == true then "~/" .. name else name end
    end,
    replace = function(id: string, from: integer, past: integer, text: string): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        -- A running program that draws its own window needs no `Undo`.
        return write(id .. "/body", window.body:sub(1, from - 1) .. text .. window.body:sub(past), false, if prints(window) and window.running ~= nil and window.console == nil then id else nil end)
      end)
    end,
    append = function(id: string, text: string): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        if window.cons ~= nil then
          comes(window)
          Console.sends(window, text)
          return true
        end
        -- The program of a console of the port prints the line itself.
        if window.console ~= nil then
          if String.trim(text) ~= "" then Console.enters(window, (text:gsub("\n+$", "")), false) end
          return true
        end
        -- Until step 3, the program of an agent still takes lines from the port.
        if window.input == true then return write(id .. "/say", String.trim(text), false) end
        return write(id .. "/body", window.body .. text, false)
      end)
    end,
    print = function(id: string, text: string): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        comes(window)
        add_output(window, text)
        return true
      end)
    end,
    take = function(id: string, count: integer): (string, boolean) | (nil, Failure)
      while true do
        local window = parts[id]
        local cons = if window ~= nil then window.cons else nil end
        if window == nil or cons == nil then
          return nil, Failure.new("the window " .. id .. " is closed, or its program has ended")
        end
        local point = assert(window.console)
        local taken = cons:take(point, count, function(from: integer, last: integer): string
          return window.body:sub(from, last)
        end)
        if taken ~= nil then
          window.console, going.unkept = point + taken.bytes, true
          if taken.bytes > 0 then
            return window.body:sub(point + 1, point + taken.bytes), taken.ends
          end
          -- The person removed the text before the program read it.
          continue
        end
        local ok, why = cons.news:wait()
        if ok == nil then return nil, why end
      end
    end,
    reads = function(id: string): (function()) | (nil, Failure)
      local window = parts[id]
      if window == nil then return nil, Failure.new("the window " .. id .. " is closed") end
      local taken = Console.taken(window)
      if taken ~= nil then return nil, taken end
      local cons = Console.of(window)
      cons.readers = cons.readers + 1
      comes(window)
      going.stir()
      return function()
        cons.readers = cons.readers - 1
        Console.rests(window, cons)
        going.stir()
      end
    end,
    hears = function(id: string): boolean
      local window = parts[id]
      return window ~= nil and (window.console ~= nil or window.input == true)
    end,
    hold = function(id: string, holds: boolean): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        if window.cons == nil and not holds then return true end
        local taken = Console.taken(window)
        if taken ~= nil then return nil, taken end
        local cons = Console.of(window)
        cons.hold = holds
        stated(window)
        offer(window)
        Console.rests(window, cons)
        return true
      end)
    end,
    point = function(id: string, bytes: integer): (true) | (nil, Failure)
      return with(id, function(window: Part): (true) | (nil, Failure)
        local taken = Console.taken(window)
        if taken ~= nil then return nil, taken end
        if window.cons == nil and window.running == nil then
          return nil, Failure.new("this window has no output point: no program reads its cons")
        end
        local cons = Console.of(window)
        window.console = bytes
        -- What is before the point is no text for the program any more.
        while #cons.sent > 0 and cons.sent[1]!.at <= bytes do table.remove(cons.sent, 1) end
        return true
      end)
    end,
    errors = function(id: string, text: string)
      local _, _ = with(id, function(window: Part): (true) | (nil, Failure)
        trouble(window, text)
        return true
      end)
    end,
    report = function(id: string, now: string, says: string): (true) | (nil, Failure)
      local percent, rest = says:match("^(%d+)%%%s*(.*)$")
      local more: State.Told = { msg = rest or says, progress = math.tointeger(tonumber(percent or "")) }
      return with(id, function(_: Part): (true) | (nil, Failure)
        return write(id .. "/state", State.report(now, more), false)
      end)
    end,
    status = function(id: string, text: string): (true) | (nil, Failure)
      return with(id, function(_: Part): (true) | (nil, Failure)
        return write(id .. "/status", text, false)
      end)
    end,
    values = function(id: string): (string) | (nil, Failure) return read(id .. "/values") end,
    follow = function(id: string): Acme.Events
      local queue: Channel.Queue<string> = Channel.new({ capacity = 1024, overflow = "close" })
      local window = parts[id]
      if window == nil then
        queue:close()
      else
        window.followers[#window.followers + 1] = { queue = queue, asker = id }
      end
      return { queue = queue, close = function()
        queue:close()
        if window == nil then return end
        for i, one in ipairs(window.followers) do
          if one.queue == queue then
            table.remove(window.followers, i)
            break
          end
        end
      end }
    end,
    start = function(line: string, from?: string, column?: string): (string) | (nil, Failure)
      by_person, going.asker = false, ""
      local part = if from ~= nil then parts[from] else active_column() end
      if part == nil then return nil, Failure.new("from: there is no window " .. from!) end
      going.begun = ""
      local ok, why = control(part, if column ~= nil then "start-in " .. column .. " " .. line else "start " .. line end)
      going.stir()
      if ok == nil then return nil, why end
      return going.begun
    end,
    act = function(id: string?, line: string): (true) | (nil, Failure)
      by_person, going.asker = true, ""
      local part: Part? = if id ~= nil then parts[id] else nil end
      if id ~= nil and part == nil then
        return nil, Failure.new("the window " .. id .. " is closed")
      end
      if part ~= nil and part.windows == nil and going.opens(line) then appear(part) end
      local ok, why = control(part, line)
      going.stir()
      if ok == nil then return nil, why end
      return true
    end,
    get = function(path: string): (string) | (nil, Failure) return read(path) end,
    set = function(path: string, text: string): (true) | (nil, Failure)
      local ok, why = write(path, text, false)
      going.stir()
      if ok == nil then return nil, why end
      return true
    end,
    returns = function(id: string, event: {string: Json.Value}): (true) | (nil, Failure)
      local kind, text = Json.string_of(event["kind"]) or "", Json.string_of(event["text"]) or ""
      -- The other events tell what has happened already.
      if kind ~= "press" and kind ~= "line" then return true end
      return with(id, function(window: Part): (true) | (nil, Failure)
        going.returns = true
        local ok, why = control(window, (if kind == "press" then "press " else "run " end) .. text)
        going.returns = false
        if ok == nil then return nil, why end
        return true
      end)
    end,
    show = function(): Acme.Shown
      return { columns = going.view.count, windows = going.view.rows }
    end,
    active = function(): string
      return if parts[going.recently] ~= nil then going.recently else "" end
    end,
    bring = function(id: string)
      going.bring(id)
      going.stir()
    end,
    setting = function(name: string, n: integer): (true) | (nil, Failure)
      return Settings.set("page", name, n)
    end,
  }
end

local function keep()
  local function places_out(): Json.Value
    local out: mut {string: Json.Value} = {}
    for name, where in pairs(places) do
      out[name] = where
    end
    return out
  end
  local function trail_out(): Json.Value
    local out: mut {string: Json.Value} = {}
    for n, one in pairs(trail) do
      out[tostring(n)] = one
    end
    return out
  end
  local _ <close> = Speed.span("keep")
  local all: mut {Json.Value} = {}
  local files: mut {string: boolean} = { ["page.json"] = true }
  local ok, why: true?, Failure? = true, nil
  for id, part in pairs(parts) do
    if ok == nil then break end
    -- A program ends with the machine, so store its window only if it contains text.
    if (part.waits ~= nil and part.away ~= true) or (part.away == true and part.ran ~= nil and part.input ~= true and part.console == nil and part.compose ~= true) then
      continue
    end
    local body = if part.windows == nil and (part.changed or part.blank == true or prints(part) or name_of(part) == "") then part.body else nil end
    local file: string? = nil
    if body ~= nil then
      file, why = Kept.follow(id, body)
      if file == nil then
        ok = nil
        break
      end
    end
    local record: {string: Json.Value} = { name = part.name or Json.null, away = part.away == true, running = part.running ~= nil, id = id, tag = part.tag, size = part.size, input = part.input == true, console = if part.cons ~= nil then Json.null else part.console or Json.null end, compose = part.compose == true, link = part.link or Json.null, fixed = part.fixed or Json.null, folder = part.folder or Json.null, entered = Json.array(if part.entered ~= nil then part.entered!.lines else {} end), offered = part.offered, steps = Updates.stored(part.steps), undone = Updates.stored(part.undone), ran = part.ran or "", past = Json.array(if part.past ~= nil then part.past!.lines else {} end), asker = part.asker or Json.null, holds = part.holds or "", order = part.order or "", rendered = part.rendered, changed = part.changed, blank = part.blank == true, where = if part.sections ~= nil then Outline.place(part) else part.where or "" end,
      column = part.windows ~= nil, text = file or Json.null,
      -- Only a record that counts in the text changes with each change of it.
      counts_in = if body ~= nil and (part.console ~= nil or #(part.steps or {}) + #(part.undone or {}) > 0) then #body else Json.null end }
    all[#all + 1] = id
    files[id .. ".json"] = true
    if file ~= nil then files[file] = true end
    ok, why = Kept.record(id, assert(Json.encode(record)))
  end
  -- The page names its windows, so it comes after them, and the files of the windows that are gone go last.
  if ok ~= nil then
    ok, why = Kept.write("page.json", assert(Json.encode({ began = "with Draw", lacking = Json.array(going.lacking), tag = if going.bar.how ~= nil then String.trim((halves(page_tag))) .. " | " .. going.bar.kept else page_tag end, past = Json.array(going.past.lines), first = going.view.first, shares = going.view:stored(), width = going.view.width, least = going.view.least, single = going.view.single, layout = assert(Json.encode_any(going.layout())), parts = Json.array(all), places = places_out(), trail = trail_out(), step = going.step, tops = going.view.tops })))
  end
  if ok ~= nil then
    Kept.only(files)
    going.full = false
    return
  end
  going.unkept = true
  if not going.full then
    going.full = true
    trouble(in_view(#columns), "The page is not stored, and its next start will show an older state: " .. tostring(why))
  end
end
going.keep = keep

going.dress = function(text: string): {string}
  local came = Own.original("theme.tl")
  local its = Theme.read(came, text)
  going.theme = its.theme or going.theme or Theme.read(came, came).theme
  tell({ kind = "theme", theme = going.theme })
  return its.faults
end

--- Tells the page how many windows a column shows.
going.strip = function()
  tell({ kind = "strip", rows = going.view.rows })
end

--- Returns the string in `value`, or nil if it is empty.
local function some(value: Json.Value?): string?
  local text = if value ~= nil then Json.string_of(value) or "" else "" end
  return if text == "" then nil else text end
end

--- Restores the stored state. Returns false if there is none.
local function back(): boolean
  local text = Kept.page()
  local kept = if text ~= nil then Json.decode_object(text) else nil end
  if kept ~= nil then
    local view = going.view
    view.first = Json.string_of(kept["first"]) or ""
    view:restore(Json.string_of(kept["shares"]) or "{}")
    view.width, view.least, view.single = Json.number_of(kept["width"]) or 0, Json.number_of(kept["least"]) or view.least, kept["single"] == true
    for column, id in pairs(Json.object_of(kept["tops"]) or {}) do
      view.tops[column] = Json.string_of(id) or ""
    end
  end
  -- The page needs these before the first columns.
  going.strip()
  if kept == nil then
    local fresh_tag = Able.tag(page_tag, {})
    page_tag, going.lacking = fresh_tag.text, fresh_tag.lacking
    return false
  end
  page_tag = Json.string_of(kept["tag"]) or page_tag
  local _, bar = halves(page_tag)
  going.bar = Line.new(String.trim(bar))
  --- Returns the stored lines of a history.
  local function lines_in(value: Json.Value?): Past.Lines
    local all: mut {string} = {}
    local none: {Json.Value} = {}
    for _, one in ipairs(if value ~= nil then Json.array_of(value) or none else none end) do
      all[#all + 1] = Json.string_of(one) or ""
    end
    return Past.new(all)
  end
  going.past = lines_in(kept["past"])
  -- The commands in the tag of older stored pages.
  page_tag = page_tag:gsub("^Newcol Home Agent Back ", "Newcol Back "):gsub("^Newcol Back ", "Back Newcol Tidy ")
  if kept["began"] == "with Map" then
    page_tag = page_tag:gsub("^Back Newcol Tidy List Map ", "Back Newcol Tidy List Map Talk ")
  elseif kept["began"] ~= "with Talk" and kept["began"] ~= "with Draw" then
    page_tag = page_tag:gsub("^Back Newcol Tidy ", "Back Newcol Tidy List "):gsub("^Back Newcol Tidy List List ", "Back Newcol Tidy List "):gsub("^Back Newcol Tidy List ", "Back Newcol Tidy List Map Talk ")
  end
  if kept["began"] ~= "with Draw" then
    page_tag = page_tag:gsub("^(Back Newcol Tidy List Map Talk) ", "%1 Draw ")
  end
  local gone: mut {string} = {}
  for i, one in ipairs(Json.array_of(kept["lacking"]) or {}) do
    gone[i] = Json.string_of(one) or ""
  end
  local offers = Able.tag(page_tag, gone)
  page_tag, going.lacking = offers.text, offers.lacking
  for _, row in ipairs(Json.array_of(kept["parts"]) or {}) do
    -- An older version stored the windows themselves in this list.
    local id = Json.string_of(row)
    local one = Json.object_of(if id ~= nil then Json.decode_object(Kept.read(id .. ".json") or "") else row end) or {}
    local column = one["column"] == true
    if one["id"] == nil then continue end
    local body = if Json.string_of(one["text"]) ~= nil then Kept.text(id or "", Json.string_of(one["text"])!) else Json.string_of(one["body"]) end
    local part: Part = { id = Json.string_of(one["id"]) or "", tag = Json.string_of(one["tag"]) or "", size = Json.number_of(one["size"]) or 1, offered = Json.string_of(one["offered"]) or "",
      windows = if column then {} else nil end, body = body or "", rendered = one["rendered"] == true, changed = one["changed"] == true, blank = one["blank"] == true, input = one["input"] == true or one["asks"] == true, where = some(one["where"]), order = some(one["order"]), ran = if one["ran"] == "agent" then "Agent" else some(one["ran"]) end, past = lines_in(one["past"]), steps = Updates.restored(one["steps"]), undone = Updates.restored(one["undone"]), followers = {} }
    part.console, part.asker, part.holds = Json.integer_of(one["console"]), Json.string_of(one["asker"]), some(one["holds"])
    part.name = Json.string_of(one["name"])
    part.compose, part.link, part.fixed = if one["compose"] == true then true else nil end, Json.string_of(one["link"]), Json.number_of(one["fixed"])
    part.folder, part.entered = Json.string_of(one["folder"]), lines_in(one["entered"])
    -- The program can have been stopped between the text and its record. What counts in the text then does not fit.
    local size = Json.integer_of(one["counts_in"])
    if size ~= nil and size ~= #part.body then
      part.steps, part.undone = nil, nil
      if part.console ~= nil then part.console = #(part.body:match("^.*\n") or "") end
    end
    if not column and body == nil then
      local data, why = got(name_of(part), part.order)
      -- The pages of the documentation are not written yet.
      part.holds = if data ~= nil or Docs.holds(name_of(part)) then name_of(part) else nil end
      part.body = data or if Docs.holds(name_of(part)) then "" else tostring(why) end
    end
    -- The program that drew this text has ended, so nothing would handle its buttons.
    if one["running"] == true and part.rendered and part.input ~= true and part.compose ~= true then
      part.body, part.console = "", if part.console ~= nil then 0 else nil end
    end
    if one["away"] == true then part.away, part.waits = true, "" end
    parts[part.id] = part
  end
  if kept["places"] ~= nil then
    for name, where in pairs(Json.object_of(kept["places"]!) or {}) do
      places[name] = Json.string_of(where) or "{}"
    end
  end
  going.step = Json.integer_of(kept["step"]) or 0
  if kept["trail"] ~= nil then
    for n, one in pairs(Json.object_of(kept["trail"]!) or {}) do
      trail[math.tointeger(tonumber(n)) or 0] = Json.object_of(one) or {}
    end
  end
  local ok = lay(Json.string_of(kept["layout"]) or "")
  if ok == nil then
    for id in pairs(parts) do
      parts[id] = nil
    end
  end
  -- A hidden window whose program is gone could not come back, so such windows move to a column of their own.
  local apart: Part? = nil
  for _, one in ipairs(ordered()) do
    if ok ~= nil and one.away == true then
      local to = apart or new_column()
      apart = to
      one.away, one.waits = nil, nil
      put_in(to, one)
    end
  end
  for _, one in ipairs(ordered()) do
    if is_over(one) and String.trim(one.body) == "" and one.waits == nil then
      take(assert(column_of(one).windows), one)
      parts[one.id] = nil
    end
  end
  laid()
  -- A page without columns starts from the beginning.
  return ok ~= nil and #columns > 0
end

going.held = function(window: Part): string
  local name = name_of(window)
  -- A person can type the name of another file before the window has its text.
  return if name ~= "" and not prints(window) and window.holds ~= nil then window.holds! else name end
end
going.sheet = function(window: Part): Sheet.Sheet
  local name, sheet = going.held(window), window.sheet or Sheet.new(window.id)
  window.sheet = sheet
  sheet:look(name, if name == "" then "" else place(name) end, window.body)
  return sheet
end
going.drawn = function(window: Part, done: boolean)
  local sheet = window.sheet
  if sheet == nil or window.waits ~= nil then return end
  local times: mut {string} = {}
  local comments = sheet:talks(function(its: Drawing.Said): string
    times[#times + 1] = its.at
    return Shown.said(its.by or "you", its.at, its.text)
  end)
  window.said = times
  going.remarked(window)
  tell({ kind = "drawing", id = window.id, marks = sheet:for_page(), comments = comments, tool = sheet.tool })
  offer(window)
  if done then happened(window, { kind = "drawing" }) end
end
Sheet.on(function(id: string, done: boolean)
  local window = parts[id]
  if window ~= nil then going.drawn(window, done) end
end)

Poll.run(function()
  -- Whether something has happened since the last look at the windows.
  local stirs, stirred = Poll.notifier(), true
  going.stir = function()
    stirred = true
    stirs:notify_all()
  end
  presses = Channel.new({ capacity = 64, overflow = "close" })
  local kinds_text = Own.text("kinds.tl")
  local first_kinds = Kinds.read(kinds_text)
  kinds = if #first_kinds.faults == 0 then first_kinds.kinds else Kinds.read(Own.original("kinds.tl")).kinds end
  local listener = assert(Net.listen(Net.tcp("127.0.0.1", 0)))
  going.port = assert(listener.address.port)
  --- Returns the number of columns that `settings.tl` names.
  local function wanted(): integer
    return math.max(Settings.now().page!.columns!, 1)
  end
  going.view.count, going.view.rows = wanted(), math.max(Settings.now().page!.windows!, 1)
  -- The first layout already needs the sizes. The loop below reports the errors, because no column is there yet.
  local themed = Own.text("theme.tl")
  local theme_faults = going.dress(themed)
  local filed, unfiled = Acme.serve(Console.page())
  going.files = filed
  local was = back()
  if was then
    for _, part in pairs(parts) do
      if part.waits ~= nil then continue end
      told(part)
      if part.windows == nil then offer(part) end
    end
  else
    -- If the stored state was refused, its texts stay in files.
    local unread = ""
    local moved, unmoved = Kept.leave()
    if moved == nil then unread = tostring(unmoved) end
    local column = new_column()
    local ok, why = open(column, "home.md")
    if ok == nil then trouble(column, tostring(why)) end
    if unread ~= "" then trouble(column, unread) end
  end
  if filed == nil then trouble(in_view(#columns), Acme.AT .. ": " .. tostring(unfiled)) end
  changed({ kind = "tag", id = "page", text = page_tag })
  worded("page", page_tag)
  tell({ kind = "ready" })
  local lines = Own.text("start.sh"):gsub("#[^\n]*", "")
  if String.trim(lines) ~= "" then shell(in_view(#columns), ". " .. Own.path("start.sh")) end
  local serving = Poll.spawn(function()
    while true do
      local conn = listener:accept()
      if conn == nil then break end
      Poll.spawn(function()
        serve(conn)
        local _, _ = conn:close()
        going.stir()
      end)
    end
  end)
  local pipes = Poll.spawn(plumbing)
  Poll.spawn(function()
    -- Write the documentation when the start of the page is over, or at once if one of them shows it.
    local readers: mut {Part} = {}
    for _, one in pairs(parts) do
      if one.windows == nil and Docs.holds(name_of(one)) and not one.changed then
        readers[#readers + 1] = one
      end
    end
    if #readers == 0 and Clock.sleep(Clock.seconds(6)) == nil then return end
    local ready, why = Docs.ready()
    if ready == nil then trouble(in_view(#columns), tostring(why)) end
    for _, one in ipairs(readers) do
      if parts[one.id] == one then local _, _ = get(one) end
    end
  end)
  local drawing = Poll.spawn(viewing)
  local keeping = Poll.spawn(function()
    local rest = Clock.ms(100)
    while going.unkept or stirs:wait() ~= nil do
      if going.unkept then
        if Clock.sleep(rest) == nil then break end
        going.unkept = false
        local began = Clock.monotonic_ns()
        keep()
        -- Everything else waits for this write, and a program that prints causes one each time. So the writes take a fiftieth of the time,
        -- but a change does not wait for longer than 2 seconds.
        rest = math.min(math.max(Clock.ms(500), 49 * (Clock.monotonic_ns() - began)), Clock.seconds(2))
        -- After a failure, wait before the next try.
        if going.full then assert(Clock.sleep(Clock.seconds(5))) end
      end
    end
  end)
  -- The page gets the theme and the shortcuts whenever a window, a program or an agent changes them.
  -- Whether one of its files can have changed since it read them.
  local unread = true
  local following = Poll.spawn(function()
    local files: mut {string} = { "theme.tl", "shortcuts.tl", "kinds.tl", "settings.tl", "words.tl" }
    -- The person can have an own version of a word.
    for _, word in ipairs(Words.ALL) do
      files[#files + 1] = "apps/" .. word.name
    end
    Own.follow(files, function()
      unread = true
      going.stir()
    end)
  end)
  -- The files with the marks of the windows, what follows them, and whether one of them can have changed since it was read.
  local sheeted, unsheeted = "", true
  local sheeting: Poll.Task? = nil
  local dressing = Poll.spawn(function()
    local Shortcuts = require("lib.shortcuts")
    --- The text of each file when it was read last.
    local seen: mut {string: string} = { ["theme.tl"] = themed }
    -- With an error, the loop reads the kinds again and reports it.
    if #first_kinds.faults == 0 then seen["kinds.tl"] = kinds_text end
    -- Whether this round of the loop below reads the files.
    local reads = true
    --- Returns the text of the file `name` if it has changed.
    local function anew(name: string): string?
      if not reads then return nil end
      local text = Own.text(name)
      if seen[name] == text then return nil end
      seen[name] = text
      return text
    end
    local function told_faults(faults: {string})
      if #faults > 0 then trouble(in_view(#columns), table.concat(faults, "\n")) end
    end
    told_faults(theme_faults)
    local checked, owned = false, ""
    repeat
      while not stirred do
        if stirs:wait() == nil then return end
      end
      stirred = false
      reads, unread = unread, false
      addressed()
      local paths: mut {string} = {}
      -- The file with the marks of each window, or "", by the id of the window.
      local at: mut {string: string} = {}
      for _, one in ipairs(ordered()) do
        local name = if one.windows == nil and one.waits == nil then going.held(one) else "" end
        local path = if name == "" then "" else place(name) .. ".marks.svg" end
        at[one.id] = path
        if path ~= "" then paths[#paths + 1] = path end
      end
      table.sort(paths)
      local sheets = table.concat(paths, "\0")
      if sheets ~= sheeted then
        sheeted, unsheeted = sheets, true
        if sheeting ~= nil then sheeting!:cancel() end
        sheeting = if #paths == 0 then nil else Poll.spawn(function()
          Own.follow(paths, function()
            unsheeted = true
            going.stir()
          end)
        end) end
      end
      local looks = unsheeted
      unsheeted = false
      for _, one in ipairs(ordered()) do
        if one.windows ~= nil or one.waits ~= nil then continue end
        local sheet = one.sheet
        -- The text or the name can have changed without the sheet, as after a change in a form.
        if sheet == nil or sheet.late or looks or sheet.of ~= one.body or sheet.path ~= at[one.id] then
          sheet = going.sheet(one)
        end
        local fault = sheet!:tend()
        if fault ~= nil then trouble(one, tostring(fault)) end
        -- Marks that moved are stored after a rest, so look again.
        if sheet!.moved ~= nil and sheet!.unread == nil then stirred = true end
      end
      local mine = if reads then table.concat(Own.own(), " ") else owned end
      if mine ~= owned then
        owned = mine
        going.keys()
      end
      local theme, keys, its = anew("theme.tl"), anew("shortcuts.tl"), anew("kinds.tl")
      if theme ~= nil then told_faults(going.dress(theme)) end
      if keys ~= nil then
        local found = Shortcuts.read(keys)
        -- After an error, the last shortcuts stay.
        if #found.faults == 0 then
          going.shortcuts = found.does
        elseif going.shortcuts == nil then
          going.shortcuts = Shortcuts.read(Own.original("shortcuts.tl")).does
        end
        going.keys()
        told_faults(found.faults)
      end
      if anew("settings.tl") ~= nil then told_faults(Settings.faults()) end
      local words = anew("words.tl")
      if words ~= nil then
        local faults = Heard.own({}, words)
        told_faults(faults)
        if #faults == 0 then
          going.words = words
        elseif going.words == "" then
          going.words = Own.original("words.tl")
        end
      end
      if reads and wanted() ~= going.view.count then
        going.view.count = wanted()
        going.view:settle()
        going.shows()
      end
      local rows = if reads then math.max(Settings.now().page!.windows!, 1) else going.view.rows end
      if rows ~= going.view.rows then
        going.view.rows = rows
        for _, column in ipairs(columns) do
          -- The window where the person was last stays in view.
          local last = going.last_in(column)
          going.view.given[column.id] = nil
          if last ~= nil and last.turn ~= nil then
            local _ = going.view:reveal(column.id, last.id)
          end
        end
        going.strip()
        going.shows()
      end
      if its ~= nil then
        local found = Kinds.read(its)
        told_faults(found.faults)
        if #found.faults == 0 then
          kinds, checked = found.kinds, false
          for _, one in pairs(parts) do
            if one.windows == nil and not prints(one) then
              if kind_of(name_of(one)) == "" then one.rendered = false end
              stated(one)
            end
          end
        end
      end
      -- The names of the views are known only after the program of the views has started.
      if not checked and next(views) ~= nil then
        checked = true
        for _, one in ipairs(kinds) do
          if one.how ~= "markdown" and one.how ~= "image" and views[one.how] ~= true then
            trouble(in_view(#columns), "kinds.tl:" .. tostring(one.line) .. ": there is no view " .. one.how .. ". Write markdown, image or the name of a file in views/")
            break
          end
        end
      end
    until Clock.sleep(Clock.ms(200)) == nil
  end)
  local ticking = Poll.spawn(function()
    while Clock.sleep(Clock.seconds(10)) ~= nil do
      told_times()
    end
  end)
  -- Outside of a page, a read that waits would stop all other tasks.
  assert(sys.set_nonblocking(0, true))
  for line in Stream.lines(Stream.from_fd(0, { nonblocking = true }), 64 << 20):each() do
    local call = called(line)
    local path, data = Json.string_of(call["path"]) or "", Json.string_of(call["data"]) or ""
    if path == "page/measure" then
      Speed.store(data)
      continue
    end
    local began = Clock.monotonic_ns()
    local ok, why = write(path, data, true, nil, nil, Json.integer_of(call["on"]), Json.integer_of(call["lines"]), Json.integer_of(call["at"]))
    -- The page can have made changes since it sent this line. The number tells it which updates are older than those changes.
    tell({ kind = "did", n = Json.integer_of(call["n"]) or 0, took = (Clock.monotonic_ns() - began) / 1000000, error = if ok == nil then tostring(why) else nil end })
    -- The page takes no update of a text that it has just changed, so what a program changed meanwhile goes there now.
    local typed = parts[path:match("^(%w+)/body$") or ""]
    if typed ~= nil and typed.updates ~= nil and typed.updates!:waits() then
      sent_body(typed)
    end
  end
  serving:cancel()
  -- What a program does as it ends changes nothing that is stored.
  if going.files ~= nil then going.files!.close() end
  pipes:cancel()
  drawing:cancel()
  keeping:cancel()
  ticking:cancel()
  dressing:cancel()
  following:cancel()
  if sheeting ~= nil then sheeting!:cancel() end
  keep()
  going.over = true
  -- The programs end with this one. Each has a moment to end by itself.
  --- Sends `signal` to all programs of the shell and what they started. Returns whether there were any.
  local function told_all(signal: integer): boolean
    for pid in pairs(going.children) do
      local _, _ = sys.kill(-pid, signal)
    end
    return next(going.children) ~= nil
  end
  for n = 1, 50 do
    if not told_all(if n == 1 then sys.SIGTERM else 0 end) then break end
    assert(Clock.sleep(Clock.ms(10)))
  end
  told_all(sys.SIGKILL)
  Proc.exit(0)
end)
