--- The records that the modules of this program share: a column or a window, and the state of the page.

local Acme = require("lib.acme")
local Acts = require("lib.acts")
local Channel = require("cosmic.channel")
local Child = require("cosmic.child")
local Complete = require("lib.complete")
local Cons = require("lib.cons")
local Failure = require("cosmic.failure")
local Host = require("lib.host")
local Json = require("cosmic.json")
local Line = require("lib.line")
local Marked = require("lib.marked")
local Palette = require("lib.palette")
local Past = require("lib.past")
local Sections = require("lib.sections")
local Sheet = require("lib.sheet")
local Shown = require("lib.shown")
local Screen = require("lib.screen")
local State = require("lib.state")
local Units = require("lib.units")
local Updates = require("lib.updates")
local View = require("lib.view")
local Words = require("lib.words")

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
  --- Whether the person gave the window its height by a drag of a line. It can then be higher than its text.
  mut own?: boolean
  --- The commands that were last added to the tag.
  mut offered: string
  --- The commands in the tag that have nothing to do now, with a space between them.
  mut dim?: string
  --- Set only for a column.
  windows?: mut {Part}
  mut body: string
  --- The distance of its tab stops ([`Lines.tab`]), which the page has.
  mut tab?: integer
  mut rendered: boolean
  --- The texts that a program marked in the body.
  mut marks?: string
  --- The ranges of the marked texts that the host has, and the text that they are in.
  mut placed?: Marked.Placed
  --- Whether the window has a field for messages (`fieldon`), as that of an agent, and the events that wait until its program runs. The lines that the
  --- person types in the tag then go to the program. The text shows what the program makes of them, as a page.
  mut input?: boolean
  --- What the person has typed for that program in the field of the window.
  mut draft?: string
  --- The comment that the window shows (apps/Comment).
  mut talks?: string
  --- The line above that field, as Markdown.
  mut above?: string
  mut waiting?: mut {string}
  --- The number of bytes of the body before the text that the person types for the program, if the program wrote `console`.
  mut console?: integer
  --- What was sent to the program of the window, if it reads the file `cons` (lib/acme.tl). `console` is then the output point.
  mut cons?: Cons
  --- The texts that were added to the body while the program ran and did not use `cons` yet. They are for the program if it writes `fieldon`.
  mut early?: mut {string}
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
  --- How the program goes on, if it has ended and the next text starts it again.
  mut resumes?: Resumes
  --- Set when a text comes for the program.
  mut wakes?: boolean
  --- The line that was last run here, and the id of the window where it was run.
  mut ran?: string
  --- What the shell binds before each line of this window, such as `bind /n/other /mnt/agent`.
  mut binds?: string
  --- The same for its program when it goes on after the page loads again. The line itself can have bound more, such as `(bind two one; Counter)`.
  mut rebinds?: string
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
  followers: mut {Channel.Queue<string>}
  --- The window that shows the output of the last line run from here.
  mut output?: string
  --- The window that started this one, until this one has output and gets a place on the page.
  mut waits?: string
  --- The id of the column in which the window appears, if `column` in `new/ctl` named one, or N if the column was not there yet.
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
  --- What the program reported about its work (lib/state.tl).
  mut report?: State.Report
  --- The state that its sign shows, and since when, in nanoseconds since 1970.
  mut sign?: string
  mut signed?: integer
  --- The starts of the works whose time a task keeps right in the tag.
  mut clocked?: mut {integer: boolean}
  --- Whether the program handles `Stop` itself.
  mut stops?: boolean
  --- Whether the window closes as soon as its program has no more work ([`Start.del`]).
  mut leaving?: boolean
  --- Whether the person opened the list of `Go` or `Do` in its tag with a key.
  mut lists?: boolean
  --- How many of the followers handle only `Stop`, and no presses.
  mut deaf?: integer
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

--- How a program goes on: a line for the shell, and its folder. `inner` is the first line of a shell that starts again.
local record Resumes
  line: string
  folder: string
  inner?: string
  --- What the shell binds first, if it is not what the window has.
  binds?: string
end

--- What the modules of this program share: the state of the page, and functions that a module calls before a later one defines them.
local record Going
  --- Where the program draws, from its start on.
  mut screen?: Screen.Screen
  --- Set when the state has changed since the last time it was stored.
  mut unkept: boolean
  --- Whether the last try to store the state failed.
  mut full: boolean
  --- Wakes the tasks that store the state and that look at the windows. Each change is told to the host, so `tell` calls this. Without a change,
  --- these tasks sleep: an idle machine must not use the processor.
  mut stir: function()
  --- Selects another occurrence of the selection.
  mut nearest: function(window: Part, back: boolean, who: Acts.Who)
  --- What the words in the tag of a window are for, and the changes of it (lib/line.tl).
  mut typing: function(part: Part?): Line.Line
  mut mode: function(part: Part?, takes: boolean)
  mut asks: function(window: Part, comment: boolean)
  mut unmode: function(window: Part, takes: boolean)
  mut typed: function(part: Part?)
  mut leaves: function(part: Part?)
  mut seeks: function(window: Part, how: string, who: Acts.Who)
  mut found: function(window: Part, words: string, who: Acts.Who, how?: string)
  --- Stores the state.
  mut keep: function()
  --- The windows as files (lib/acme.tl), and whether a program gives back an event, which then does what it does without that program.
  mut files?: Acme.Served
  mut returns: boolean
  --- Tells the readers of the file `log` what happened to a window.
  mut log: function(window: Part?, op: string, more?: {{Json.Value}})
  mut notes: function(window: Part, event: {string: Json.Value})
  --- The time when the person last ran a line.
  mut spoke?: integer
  --- The window that the last line of the shell started.
  mut begun: string
  --- What `binds` in `new/ctl` said for the line that starts now.
  mut binds?: string
  --- Moves the cursor to a window that has its first output.
  mut leads: function(window: Part)
  --- The number of things that the person has done, and that number when they last ran a line in a tag.
  mut acts: integer
  mut asked: integer
  --- The lines that ran from the bar of the page's tag.
  mut past: Past.Lines
  --- Changes the tag of a part, or of the page.
  mut retag: function(part: Part?, tag: string, who: Acts.Who)
  mut recall: function(part: Part?, how: string, who: Acts.Who): (true) | (nil, Failure)
  --- Writes `text` in the place of what the person types in a console, with the cursor `after` bytes before its end.
  mut entry: function(part: Part, text: string, after: integer)
  --- Remembers that `line` ran from the tag of a part, or from the tag of the page.
  mut ran: function(part: Part?, line: string)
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
  mut target: function(part: Part?, line: Words.Line): Part?
  --- Sends the page the shortcuts, and the names of the words of which the person has an own version.
  mut keys: function()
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
  --- `size` of `ctl`.
  mut sized: function(window: Part, how?: string)
  mut put_at: function(column: Part, window: Part, at: integer)
  mut puts: function(all: mut {Part}, at: integer, one: Part)
  mut rank: function(all: mut {Part}, one: Part, at: integer)
  --- Moves a window to a place among the other windows of `column`.
  mut placed: function(window: Part, column: Part?, at: integer): (true) | (nil, Failure)
  --- Does the line `act` of a drag: `drop COLUMN Y` or `divide SIZE` for a window, `drop X` or `divide SIZE` for a column.
  mut drags: function(part: Part, act: string): (true) | (nil, Failure)
  --- Sends the page the layout that it has after such an act, after `next` or `previous` for a column, or without an act the present one, and changes nothing.
  mut tries: function(part: Part, act: string): (true) | (nil, Failure)
  mut swaps: function(column: Part, name: string): (true) | (nil, Failure)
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
  mut turn: function(words: string): (true) | (nil, Failure)
  --- Brings a column, or the column of a window, into view.
  mut bring: function(id: string)
  --- Returns true if a window with this name lists a folder (lib/folder.tl).
  --- Shows a comment in the window of its text.
  mut comments: function(id: string, who: Acts.Who): (true) | (nil, Failure)
  mut applies: function(id: string, who: Acts.Who): (true) | (nil, Failure)
  --- Writes a text to a path of a window, as a program does (files.tl).
  mut writes: function(path: string, data: string): (true) | (nil, Failure)
  --- Makes or changes a comment.
  mut comment: function(window: Part, rest: string): (true) | (nil, Failure)
  --- Shows the comment at the cursor, or the next one.
  mut commented: function(window: Part, who: Acts.Who): (true) | (nil, Failure)
  --- What Enter does in the text of a console, and what the keys `Run`, `Now` and `Comment` do.
  mut enters: function(window: Part, who: Acts.Who)
  mut does: function(window: Part, key: string, what: {string: Json.Value}, who: Acts.Who): (true) | (nil, Failure)
  mut lists: function(name: string): boolean
  --- Tells the page the columns to show.
  mut strip: function()
  --- The id of the window whose program makes the present call, or "".
  --- Returns the column that a program or a person names by its number or its id.
  mut column: function(word: string): Part?
  --- The ids of the columns that `column N` in `new/ctl` made, by N.
  mut fresh: mut {string: string}
  --- Shows what the program of a window reports.
  mut reported: function(window: Part, report: State.Report)
  --- Tells the page and the followers of a window that its state changed.
  mut stated: function(window: Part)
  --- The programs of the shell that run, by process id. A window can have none of them, or be gone.
  children: mut {integer: boolean}
  --- Whether the input has ended, so that this program ends too.
  mut over: boolean
  --- Returns the marks that are drawn on a window, at the words of its text of now.
  mut sheet: function(window: Part): Sheet.Sheet
  --- Returns the name of the file that a window holds, or its name if it holds none.
  mut held: function(window: Part): string
  --- Tells the page these marks and the tool.
  mut drawn: function(window: Part)
  --- Takes new versions of files that came with the page: a JSON object with the text of each, by its name.
  mut came: function(text: string): (true) | (nil, Failure)
  --- Prepares a window for the text of another file, `name`.
  mut holds: function(window: Part, name: string)
  --- The completion in progress in a tag, and the function that ends it. `complete` handles a line `complete` of `ctl`.
  mut completing?: Complete.Going
  mut completed: function()
  --- The list below `Go` or `Do` in a tag. `pick` handles its lines of `ctl`, and `picks` follows what the person types.
  mut picking?: Palette.Going
  mut pick: function(part: Part?, text: string, who: Acts.Who): (true) | (nil, Failure)
  mut picks: function(part: Part?)
  mut picking_word: function(line: string): boolean
  --- What the words in the bar of the page are for.
  mut bar: Line.Line
  mut picked: function(id: string)
  mut choices: function(word: string, part?: Part): {Palette.Item}
  mut turns: integer
  --- Returns the commands that have nothing to do in a window now, with a space between them.
  mut none: function(window: Part): string
  mut complete: function(part: Part?, text: string, who: Acts.Who): (true) | (nil, Failure)
  --- Returns the words after the bar of a window that name the receiver of its text, and that window if it takes text.
  mut linked: function(window: Part): (string, Part?)
  --- Sends the program of a window what the person typed in its field.
  mut says: function(window: Part, now: boolean): (true) | (nil, Failure)
  --- Starts the program of a window again, as it said how it goes on.
  mut starts: function(window: Part, its: Resumes)
end

local record Parts
  type Drawn = Drawn
  type Part = Part
  type Resumes = Resumes
  type Going = Going
  --- The state of the page. A function in it does nothing until the module that defines it has started.
  going: Going
end

Parts.going = {
  starts = function(_: Part, _: Resumes) end,
  remarked = function(_: Part, _?: boolean)
  end, paged = function(_: Part, _: Shown.Page, _?: boolean)
  end,
  recently = "", recent = function(): Part? return nil end, keys = function() end, target = function(part: Part?, _: Words.Line): Part?
    return part
  end,
  begun = "", acts = 0, asked = -1, past = Past.new(), typing = function(_: Part?): Line.Line
    return Line.new("")
  end, mode = function(_: Part?, _: boolean)
  end, asks = function(_: Part, _: boolean) end,
  unmode = function(_: Part?, _: boolean) end, typed = function(_: Part?) end, leaves = function(_: Part?)
  end, seeks = function(_: Part, _: string, _: Acts.Who)
  end, found = function(_: Part, _: string, _: Acts.Who, _?: string) end, retag = function(_: Part?, _: string, _: Acts.Who)
  end, entry = function(_: Part, _: string, _: integer)
  end, ran = function(_: Part?, _: string)
  end,
  recall = function(_: Part?, _: string, _: Acts.Who): (true) | (nil, Failure) return true end,
  fresh = {}, children = {}, over = false,
  returns = false, notes = function(_: Part, _: {string: Json.Value})
  end, log = function(_: Part?, _: string, _?: {{Json.Value}})
  end,
  unkept = false, full = false, stir = function() end, status = "", notice = function(_: string)
  end, noticed = 0, view = View.new(2), layout = function(): {Host.Column}
    return {}
  end, shows = function() end, lacking = {}, signs = function() end, signed = "", bring = function(_: string)
  end, turn = function(_: string): (true) | (nil, Failure) return true end, last_in = function(_: Part): Part?
    return nil
  end, follow = function() end, measured = function(_: Part): mut {Part} return {} end, heights = function(_: Part): {string: number}
    return {}
  end, sized = function(_: Part, _?: string)
  end, put_at = function(_: Part, _: Part, _: integer)
  end,
  puts = function(_: mut {Part}, _: integer, _: Part)
  end,
  rank = function(_: mut {Part}, _: Part, _: integer)
  end, placed = function(_: Part, _: Part?, _: integer): (true) | (nil, Failure) return true end,
  drags = function(_: Part, _: string): (true) | (nil, Failure) return true end, tries = function(_: Part, _: string): (true) | (nil, Failure)
    return true
  end,
  swaps = function(_: Part, _: string): (true) | (nil, Failure) return true end,
  dress = function(_: string): {string} return {} end, keep = function() end, lists = function(_: string): boolean
    return false
  end, strip = function() end, reported = function(_: Part, _: State.Report)
  end, stated = function(_: Part)
  end,
  came = function(_: string): (true) | (nil, Failure) return true end, sheet = function(window: Part): Sheet.Sheet
    return window.sheet!
  end, held = function(_: Part): string return "" end, drawn = function(_: Part)
  end, holds = function(_: Part, _: string)
  end,
  comments = function(_: string, _: Acts.Who): (true) | (nil, Failure) return true end, applies = function(_: string, _: Acts.Who): (true) | (nil, Failure)
    return true
  end, writes = function(_: string, _: string): (true) | (nil, Failure) return true end, comment = function(_: Part, _: string): (true) | (nil, Failure)
    return true
  end,
  commented = function(_: Part, _: Acts.Who): (true) | (nil, Failure) return true end, enters = function(_: Part, _: Acts.Who)
  end,
  does = function(_: Part, _: string, _: {string: Json.Value}, _: Acts.Who): (true) | (nil, Failure)
    return true
  end,
  completed = function() end, nearest = function(_: Part, _: boolean, _: Acts.Who) end, column = function(_: string): Part?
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
  end, pick = function(_: Part?, _: string, _: Acts.Who): (true) | (nil, Failure) return true end,
  none = function(_: Part): string return "" end,
  leads = function(_: Part) end,
  complete = function(_: Part?, _: string, _: Acts.Who): (true) | (nil, Failure) return true end,
  linked = function(_: Part): (string, Part?) return "", nil end,
  says = function(_: Part, _: boolean): (true) | (nil, Failure) return true end,
}

return Parts
