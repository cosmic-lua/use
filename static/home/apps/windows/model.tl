--- The windows of the page: their texts, tags and states, and what the host draws of each one.

local Acme = require("lib.acme")
local Acts = require("lib.acts")
local Asks = require("lib.asks")
local Channel = require("cosmic.channel")
local Child = require("cosmic.child")
local Clock = require("cosmic.clock")
local Complete = require("lib.complete")
local Cons = require("lib.cons")
local Drawing = require("lib.drawing")
local Env = require("cosmic.env")
local Failure = require("cosmic.failure")
local Folder = require("lib.folder")
local Fs = require("cosmic.fs")
local Highlight = require("cosmic.highlight")
local Host = require("lib.host")
local Html = require("cosmic.html")
local Json = require("cosmic.json")
local Kinds = require("lib.kinds")
local Line = require("lib.line")
local Lines = require("lib.lines")
local Marked = require("lib.marked")
local Own = require("lib.own")
local Palette = require("lib.palette")
local Past = require("lib.past")
local Poll = require("cosmic.poll")
local Sections = require("lib.sections")
local Sheet = require("lib.sheet")
local Shown = require("lib.shown")
local Speed = require("lib.speed")
local Screen = require("lib.screen")
local State = require("lib.state")
local String = require("cosmic.string")
local Units = require("lib.units")
local Updates = require("lib.updates")
local View = require("lib.view")
local Words = require("lib.words")
--- The limits of this program, in one record because a Lua function can have only 200 locals.
local record Most
  --- The size in bytes of the program output that a window keeps and of a text that gets colors.
  body: integer
  colors: integer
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
  --- The source when this program started.
  source: string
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
  mut comment: function(window: Part, rest: string, who: Acts.Who): (true) | (nil, Failure)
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

--- The windows and columns, and what changes one of them.
local record Model
  HOME: string
  MOST: Most
  type Drawn = Drawn
  type Part = Part
  type Resumes = Resumes
  parts: mut {string: Part}
  columns: mut {Part}
  mut page_tag: string
  going: Going
  --- The questions to the host.
  asks: Asks.Asks
  --- What Enter does in the field for a message (settings.tl): `send` or `line`.
  mut enter: string
  WORDS: {string: boolean}
  mut views: mut {string: boolean}
  mut kinds: {Kinds.Kind}
  mut drawings: mut {string: Drawn}
  mut made_count: integer
  asked_for: mut {string: Wanted}
  mut calls: Channel.Queue<true>?
end

local HOME <const> = Env.get("HOME") or "/machine"
Model.HOME = HOME
local MOST <const>: Most = { line = 24.0, tag = 34.0, body = 1 << 20, colors = 400 << 10, steps = 200, steps_bytes = 256 << 10, matches = 2000, first = 16 << 10 }
Model.MOST = MOST

local parts: mut {string: Part} = {}
Model.parts = parts
local columns: mut {Part} = {}
Model.columns = columns
Model.page_tag = "Back Newcol Tidy Map Draw | "
local going: Going = {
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
  unkept = false, full = false, stir = function() end, source = Own.source("windows"), status = "", notice = function(_: string)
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
  end, writes = function(_: string, _: string): (true) | (nil, Failure) return true end, comment = function(_: Part, _: string, _: Acts.Who): (true) | (nil, Failure)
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
Model.going = going

function Model.tell(what: Host.Message)
  -- The page can have closed its windows already, and a message would show them again.
  if going.over then return end
  -- The page gets the columns with this part in view first.
  if what.id ~= nil and (what.kind == "focus" or what.kind == "came" or (what.kind == "show" and what.jump == true) or (what.kind == "place" and what.how ~= "before")) then
    going.bring(what.id!)
    local part = parts[what.id!]
    if what.kind ~= "came" and part ~= nil then going.chooses(part) end
  end
  assert(going.screen):tell(assert(Json.encode_any(what)))
  going.stir()
  if what.kind == "came" then going.meets(what.id) end
  if what.kind == "layout" or what.kind == "status" or what.kind == "words" then going.signs() end
end

function Model.changed(what: Host.Message)
  going.unkept = true
  Model.tell(what)
end

Model.asks = Asks.new(Model.tell)
Model.enter = "send"

--- Moves the cursor to a window, if the person did the act that shows it.
function Model.focus(window: Part, who: Acts.Who)
  if who == "person" then Model.tell({ kind = "focus", id = window.id }) end
end

--- Returns the text of a tag before the bar.
function Model.left_of(tag: string): string return tag:match("^([^|]*)|") or tag end

--- Returns the text of a tag after the bar.
function Model.right_of(tag: string): string return tag:match("|(.*)$") or " " end

--- Returns the line after the bar of a tag.
function Model.after_bar(part: Part): string
  local right = Model.right_of(part.tag)
  return String.trim(right)
end

local WORDS: mut {string: boolean} = {}
for _, one in ipairs(Words.ALL) do
  if one.ours == true then WORDS[one.name] = true end
end
Model.WORDS = WORDS

--- Returns the name of a window: the first word of its tag, unless that word is a command.
function Model.name_of(part: Part): string
  local word = Model.left_of(part.tag):match("^%s*(%S+)") or ""
  return if WORDS[word] == true then "" else word end
end

--- Returns true if the window shows the output of a line and not a file.
function Model.prints(window: Part): boolean return Model.is_output(Model.name_of(window)) end

--- Returns whether `name` is that of no file: `+ls`, `practice/+ls`, or `plan.md:4+Comment` for the comment on a line.
function Model.is_output(name: string): boolean
  local last = Fs.basename(name)
  return last:sub(1, 1) == "+" or last:find(":%d[%d,]*%+%w+$") ~= nil
end

--- Returns the index of a word in `words`, or nil.
function Model.index_of(words: {string}, word: string): integer?
  for i, one in ipairs(words) do
    if one == word then return i end
  end
  return nil
end

--- The commands that this program adds to a tag, in their order.
local OFFERED <const>: {string} = { "Source", "View", "Get", "Del", "Send", "Now", "Undo", "Redo", "Put", "Stop" }

--- A command in a tag, with its first and last byte.
local record Command
  from: integer
  last: integer
  word: string
end

--- Returns the commands in `tag`: all words before the bar, except the name of a window.
function Model.commands(tag: string, window: boolean): {Command}
  local out: mut {Command} = {}
  local left = Model.left_of(tag)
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
  local name = Model.name_of(window)
  if not window.changed and not Model.prints(window) and (window.holds == name or name == "" or going.lists(name)) then
    out[#out + 1] = "Put"
  end
  if window.running == nil then out[#out + 1] = "Stop" end
  return table.concat(out, " ")
end

--- Returns the part of `tag` that is not in sight while nobody uses the tag: the words between the name of a window and the bar. Returns nil if all of it
--- stays: there are no such words, the tag has no bar, or the person draws on the window and needs the tools.
local function at_rest(tag: string, window?: Part): {integer}?
  if tag:find("|", 1, true) == nil or (window ~= nil and window.sheet ~= nil and window.sheet!.tool ~= nil) then
    return nil
  end
  local left = Model.left_of(tag)
  local named = if window ~= nil and Model.name_of(window) ~= "" then left:match("^%s*%S+()") or 1 else 1 end
  local from, past = left:match("()%S.-()%s*$", named)
  return if from ~= nil and past ~= nil then Json.array({ Lines.units(tag, math.tointeger(from)! - 1), Lines.units(tag, math.tointeger(past)! - 1) }) else nil end
end

--- Tells the page which words of a tag are commands, which of them have nothing to do now, which are not in sight at rest, and the name of the window.
function Model.worded(id: string, tag: string, window?: Part)
  local all, dim, lit: mut {{integer}}, mut {{integer}}, mut {{integer}} = {}, {}, {}
  if window ~= nil then window.dim = going.none(window) end
  local none = String.split(if window ~= nil then window.dim or "" else "" end, " ")
  for _, one in ipairs(Model.commands(tag, window ~= nil)) do
    local range = Json.array({ Lines.units(tag, one.from - 1), Lines.units(tag, one.last) })
    all[#all + 1] = range
    if Model.index_of(none, one.word) ~= nil then
      dim[#dim + 1] = range
    elseif window ~= nil and one.word == "Put" then
      lit[#lit + 1] = range
    end
  end
  local first = tag:match("^%s*([^%s|]+)") or ""
  Model.tell({ kind = "words", id = id, name = if WORDS[first] == true then "" else first end, ranges = Json.array(all), dim = Json.array(dim), lit = Json.array(lit), rest = at_rest(tag, window), prints = window ~= nil and Model.prints(window) })
end

function Model.tagged(part: Part)
  Model.changed({ kind = "tag", id = part.id, text = part.tag })
  -- A completion ends when something else changes the tag.
  if going.completing ~= nil and going.completing!.id == part.id and not going.completing!.body and going.completing!.tag ~= part.tag then
    going.completed()
  end
  Model.worded(part.id, part.tag, if part.windows == nil then part else nil end)
end

--- Returns true if the text belongs to no file and no program, as in +Plan, or if the program leaves it to the person. The person can then write and
--- send it.
function Model.is_free(window: Part): boolean
  return window.windows == nil and Model.prints(window) and window.ran == nil
end

--- The names of the available views.
Model.views = {}
--- How to show each kind of file (~/kinds.tl).
Model.kinds = {}

--- Returns the path of the file `name`, relative to the folder of the file `beside`.
function Model.place(name: string, beside?: string): string
  if String.starts_with(name, "/") then return name end
  if name == "~" or String.starts_with(name, "~/") then return HOME .. name:sub(2) end
  local folder = if beside == nil or beside == "" then HOME
    elseif String.ends_with(beside, "/") then Model.place(beside) else Fs.dirname(Model.place(beside)) end
  return (folder:gsub("/$", "")) .. "/" .. (name:gsub("^%./", ""))
end

going.lists = function(name: string): boolean
  return name ~= "" and Folder.is(Model.place(name))
end

--- Returns true if the window shows a file of GitHub, where strangers write. A link of a stranger can name such a file with `..`, which means the folder above
--- only after the system has followed the links before it. So the system reads such a path, and one that it cannot read counts as strange.
function Model.is_strange(window: Part): boolean
  local name = Model.name_of(window)
  if going.lists(name) or name:find("/%+[^/]*$") ~= nil then return false end
  local path: string? = Model.place(name)
  if (path! .. "/"):find("/../", 1, true) ~= nil then
    -- A new file is not there yet, but its folder is.
    local file, _ = Fs.absolute(path!)
    local folder, _ = Fs.absolute(Fs.dirname(path!))
    path = file or folder
    if path == nil then return true end
  elseif Model.prints(window) then
    return false
  end
  local real = path!:gsub("/[%./]*/", "/") .. "/"
  return String.starts_with(real, "/mnt/github/") or String.starts_with(real, "/n/github/")
end

--- Returns how to show the file `name`: `markdown`, `image`, the name of a view, or "" for its source.
function Model.kind_of(name: string): string
  if going.lists(name) then return "markdown" end
  local how = Kinds.of(Model.kinds, name)
  return if how == "markdown" or how == "image" or Model.views[how] == true then how else "" end
end

--- Returns true if the window shows an image whose file is not text. The body is then Markdown that shows the image, and not the file.
function Model.is_picture(window: Part): boolean
  return Model.kind_of(Model.name_of(window)) == "image" and String.starts_with(window.body, "![")
end

--- Updates the commands in the tag of a window to those that apply now. Other words stay. A command that someone removed is added again only after it
--- has stopped applying in between.
function Model.offer(window: Part)
  --- Returns the place of a command among the others, or nil for another word. Those for a drawing are last.
  local function order_of(word: string): integer?
    local tool = Model.index_of(Sheet.COMMANDS, word)
    return if tool ~= nil then #OFFERED + tool else Model.index_of(OFFERED, word) end
  end
  local out: mut {string} = {}
  local draws = window.sheet ~= nil and window.sheet!.tool ~= nil
  if Model.is_free(window) or (not Model.prints(window) and Model.kind_of(Model.name_of(window)) ~= "" and not going.lists(Model.name_of(window)) and not Model.is_picture(window)) then
    out[#out + 1] = if window.rendered then "Source" else "View" end
  end
  if not Model.prints(window) then
    out[#out + 1] = "Get"
  end
  out[#out + 1] = "Del"
  if Model.is_free(window) then
    out[#out + 1] = "Send"
    out[#out + 1] = "Now"
  elseif window.cons ~= nil and window.cons!.hold then
    out[#out + 1] = "Send"
  end
  -- Where the person can type, `Undo`, `Redo` and `Put` are always there, so that the tag does not move at each key.
  -- During a drawing, `Undo` and `Redo` are about the marks.
  if draws or not window.rendered or #(window.steps or {}) > 0 then out[#out + 1] = "Undo" end
  if draws or not window.rendered or #(window.undone or {}) > 0 then out[#out + 1] = "Redo" end
  if (not window.rendered or window.changed) and not Model.prints(window) then
    out[#out + 1] = "Put"
  end
  if window.running ~= nil and window.begins ~= true then
    out[#out + 1] = "Stop"
  end
  if draws then
    for _, word in ipairs(Sheet.COMMANDS) do
      out[#out + 1] = word
    end
  end
  local was = String.split(window.dim or "", " ")
  if window.dim ~= going.none(window) then Model.worded(window.id, window.tag, window) end
  local dim = String.split(window.dim or "", " ")
  local now, lit = table.concat(out, " "), false
  local before: mut {string} = {}
  for _, word in ipairs(String.split(window.offered, " ")) do
    -- A command that has something to do again counts as a new one, so that it comes back if someone removed it.
    if Model.index_of(was, word) ~= nil and Model.index_of(dim, word) == nil then
      lit = true
    else
      before[#before + 1] = word
    end
  end
  if now == window.offered and not lit then return end
  window.offered = now
  local left, right = Model.left_of(window.tag), Model.right_of(window.tag)
  local words: mut {string} = {}
  for word in left:gmatch("%S+") do
    -- A tool such as `Text` can also be a word of a program.
    if (Model.index_of(OFFERED, word) == nil and (Model.index_of(Sheet.COMMANDS, word) == nil or Model.index_of(before, word) == nil)) or Model.index_of(out, word) ~= nil then
      words[#words + 1] = word
    end
  end
  for _, word in ipairs(out) do
    if Model.index_of(before, word) == nil and Model.index_of(words, word) == nil then
      -- Insert the command after those that precede it in OFFERED, or directly after the name.
      local after = if Model.name_of(window) == "" then 0 else 1 end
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
  Model.tagged(window)
end

function Model.state(window: Part): Host.State
  return { rendered = window.rendered, running = window.running ~= nil, changed = window.changed, input = window.input == true, lines = if window.input == true and Model.enter == "line" then true else nil end, free = Model.is_free(window), fits = window.ran ~= nil and window.input ~= true and window.console == nil, console = window.console ~= nil and not assert(window.cons).hold, asks = window.asks, markdown = Model.is_free(window) or Model.kind_of(Model.name_of(window)) == "markdown", tab = window.tab or Lines.TAB }
end

--- Tells the page the distance of the tab stops, if the text of a window needs another one now.
function Model.tabbed(window: Part)
  local tab = Lines.tab(window.body)
  if tab == (window.tab or Lines.TAB) then return end
  window.tab = tab
  Model.changed({ kind = "state", id = window.id, state = Model.state(window) })
end

--- Returns the headings of a Markdown window.
function Model.outline_of(window: Part): Sections
  local its = window.sections or Sections.new(window.body, {})
  window.sections = its
  its:follow(window.body)
  return its
end

--- Returns whether the page shows the headings of a window.
local function outline_shows(window: Part): boolean
  return window.windows == nil and (Model.kind_of(Model.name_of(window)) == "markdown" or Model.is_free(window) or (window.rendered and Model.prints(window)))
end

--- Sends the page the headings of a window. `page` is its rendered text, if that is new.
function Model.outline_sent(window: Part, page?: Shown.Page)
  local shows = outline_shows(window)
  local all: {Host.Section} = {}
  if shows and #window.body <= MOST.colors then
    local its = Model.outline_of(window)
    if page ~= nil then its.near = page.read.document end
    all = its:for_page()
  end
  if #all == 0 and window.outlined ~= true then return end
  window.outlined = #all > 0
  Model.tell({ kind = "sections", id = window.id, sections = Json.array(all), units = Lines.units(window.body, #window.body) })
end

--- Opens the sections that hide the place after `bytes` bytes of a window.
function Model.outline_open(window: Part, bytes: integer)
  if window.sections ~= nil and Model.outline_of(window):open(bytes) then
    going.unkept = true
    Model.outline_sent(window)
  end
end

--- Sends the page the syntax colors of a source text, if its name implies a known language. The colors follow after a short delay, so that several
--- quick changes are colored once. Each position is relative to the previous one, in UTF-16 units. `units` is the length of the text, by which the
--- page recognizes outdated colors.
function Model.colored(window: Part)
  if window.windows ~= nil or window.coloring == true then return end
  window.coloring = true
  Poll.spawn(function()
    local _, _ = Clock.sleep(Clock.ms(8))
    window.coloring = nil
    local language: Highlight.Language? = Highlight.language(Model.name_of(window))
    local text = window.body
    if window.rendered or parts[window.id] ~= window then return end
    Model.outline_sent(window)
    -- A larger text gets no colors.
    if language == nil or #text > MOST.colors then
      if window.colored == true then Model.tell({ kind = "colors", id = window.id }) end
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
    Model.tell({ kind = "colors", id = window.id, colors = out, units = Lines.units(text, #text) })
  end)
end

--- The results of the views, by time zone, view and text: a chart shows times too.
Model.drawings = {}
Model.made_count = 0
--- The blocks that still need a view, by window and position. A newer text replaces an older one.
local record Wanted
  window: string
  at: integer
  name: string
  text: string
end
local asked_for: mut {string: Wanted} = {}
Model.asked_for = asked_for
Model.calls = nil

--- Returns the result of the view `name` for `text`, the block number `at` of the window. If the result is not ready, returns the last one, unless it
--- contains an input that the person can type in.
local function block_of(window: Part, at: integer, name: string, text: string): Drawn?
  local known = Model.drawings[Shown.zone.name .. "\n" .. name .. "\n" .. text]
  if known ~= nil then return known end
  asked_for[window.id .. " " .. tostring(at)] = { window = window.id, at = at, name = name, text = text }
  if Model.calls ~= nil then local _, _ = Model.calls!:try_send(true) end
  local before = (window.recent or {})[at]
  return if before ~= nil and #before.fields == 0 then before else nil end
end

--- Sends the host what changed in the rendered text of the window since the last time. With `more`, the rest of the text comes later.
going.paged = function(window: Part, its: Shown.Page, more?: boolean)
  local change = Shown.change(its, if window.told == true then window.page else nil end)
  window.page, window.page_of, window.told = its, if more ~= true then window.body else nil end, true
  if change ~= nil then
    Model.tell({ kind = "html", id = window.id, from = change.from, gone = change.gone, ahead = change.ahead, blocks = change.blocks })
  end
  going.remarked(window)
end

--- Returns `times` with those that `blocks` show.
local function times_in(blocks: {Drawn}, times: {string}): {string}
  local out: mut {string} = { table.unpack(times) }
  for _, one in ipairs(blocks) do
    for time in one.html:gmatch('<time datetime="(%d%d%d%d%-%d%d%-%d%dT[%d:.]+Z)"') do
      out[#out + 1] = time
    end
  end
  return out
end

--- Sends the page the rendered text, or the syntax colors of a source text. With `reach`, sends only about that many bytes of the text now, and the
--- rest in larger steps, so that the start of a long text shows at once.
function Model.drawn(window: Part, reach?: integer)
  window.stale, window.reach = nil, nil
  if not window.rendered then
    window.awaits = false
    going.remarked(window)
    Model.colored(window)
    return
  end
  local _ <close> = Speed.span("render")
  local kind = if Model.prints(window) then "markdown" else Model.kind_of(Model.name_of(window)) end
  if kind == "image" and not Model.is_picture(window) then
    -- The image is the text of the window, which can have unsaved changes.
    if window.imaged ~= window.body then
      window.imaged, window.images = window.body, (window.images or 0) + 1
    end
    window.awaits, window.blocks, window.times = false, nil, nil
    return going.paged(window, Shown.entire('<p><img data-file="' .. window.id .. '/body.svg" data-stamp="' .. tostring(window.images) .. '" alt="' .. Html.raw(Html.escape(Model.name_of(window))) .. '"></p>', window.body))
  end
  if Model.views[kind] == true then
    local one = block_of(window, 1, kind, window.body)
    window.awaits = one == nil
    if one == nil then return end
    window.blocks, window.times = { one }, times_in({ one }, {})
    return going.paged(window, Shown.entire('<form class="block" data-block="1" data-view="' .. kind .. '">' .. one.html .. "</form>", window.body))
  end
  local blocks: mut {Drawn} = {}
  local at, missing = 0, false
  local first = window.report
  local whole = if first ~= nil and first.state == "works" then Shown.settled(window.body) else window.body end
  local start = if reach ~= nil and #whole > reach then whole:sub(1, reach):match("^.*\n\n") else nil end
  -- A view gets no part of its block.
  if start ~= nil then
    local _, fences = ("\n" .. start):gsub("\n```", "")
    if fences % 2 == 1 then start = start:match("^(.*\n)```") end
  end
  if start ~= nil then whole = start end
  -- A view can draw a button too, so its block shows as code.
  local plain = Model.is_strange(window)
  local its = Shown.page(whole, { plain = plain, views = if plain then {} else Model.views end, view = function(name: string, text: string): string
    at = at + 1
    local one = block_of(window, at, name, text)
    if one == nil then
      missing = true
      return ""
    end
    blocks[#blocks + 1] = one
    return '<form class="block" data-block="' .. tostring(at) .. '" data-view="' .. name .. '">' .. one.html .. "</form>"
  end, image = function(address: string): Shown.Image?
    local path = Model.place(address:gsub("%%(%x%x)", function(hex: string): string
      return string.char(tonumber(hex, 16) or 0)
    end), Model.name_of(window))
    if Model.kind_of(path) ~= "image" then return nil end
    local there = Fs.stat(path)
    if there == nil then return nil end
    return { path = path, stamp = tostring(there.mtime_ns) }
  end }, window.page)
  -- The page keeps the old text until all blocks are ready, which prevents a flash.
  window.awaits = missing
  if missing then return end
  window.blocks = blocks
  window.times = times_in(blocks, its.times)
  if start == nil or reach == nil then
    Model.outline_sent(window, its)
    return going.paged(window, its)
  end
  -- The headings need the whole text, so they come with its end.
  going.paged(window, its, true)
  -- What reads the values of the forms waits for the whole text.
  window.stale, window.reach, window.awaits = true, reach, true
  Poll.spawn(function()
    -- The page shows this part first.
    if Clock.sleep(Clock.ms(1)) ~= nil and window.reach == reach then
      Model.drawn(window, reach * 4)
    end
  end)
end
--- Sends the page the rendered text, unless the page already has it. With `later`, marks the text as changed and sends it a moment later.
function Model.caught_up(window: Part, later?: boolean)
  if later == true then window.tinted = nil end
  if later ~= true then
    if window.stale == true then Model.drawn(window) end
  elseif window.stale ~= true then
    window.stale = true
    Poll.spawn(function()
      if Clock.sleep(Clock.ms(30)) ~= nil and window.stale == true then Model.drawn(window) end
    end)
  end
end

--- Tells the page the text of the times in the windows, or only of the time `one`.
function Model.told_times(one?: string)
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
  if next(out) ~= nil then Model.tell({ kind = "times", times = out }) end
end

--- Tells the page the status at the right of a window's tag.
function Model.told_status(window: Part)
  local status = window.finds or window.status or ""
  local first = window.report
  -- While a word is completed, the matches have the whole place.
  if going.completing ~= nil and going.completing!.id == window.id then
    Model.tell({ kind = "status", id = window.id, html = Complete.list(going.completing!), work = if first ~= nil then first.state else "" end, says = "" })
    return
  end
  local worked = if first ~= nil then State.worked(first, Clock.now_ns()) else nil end
  local right: mut {string} = {}
  for _, one in ipairs({ status, worked or "" }) do
    if one ~= "" then right[#right + 1] = one end
  end
  Model.tell({ kind = "status", id = window.id, html = Shown.line(table.concat(right, " · ")), work = if first ~= nil then first.state else "" end, says = if first ~= nil then State.told(first) else "" end })
end

--- Tells the page the state of a window if that state changed.
function Model.stated(window: Part)
  Model.changed({ kind = "state", id = window.id, state = Model.state(window) })
  Model.drawn(window, window.reach)
  Model.offer(window)
end

--- Records that the body changes to `body`. Continuous typing by the person counts as one change until the end of a line.
function Model.remember(window: Part, body: string, person: boolean)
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
function Model.sent_body(window: Part, more?: string, anew?: boolean)
  local updates = window.updates or Updates.new()
  window.updates, window.tinted = updates, nil
  Model.tabbed(window)
  if more ~= nil then
    updates:took(window.body, { at = #window.body - #more + 1, was = "", now = more })
  end
  Model.tell({ kind = if more ~= nil then "more" else "body" end, id = window.id, text = more or window.body, n = updates:sent(window.body), anew = anew })
  if window.sheet ~= nil then window.sheet!:follow(window.body) end
  if window.sections ~= nil then window.sections!:follow(window.body) end
  -- The page of a rendered text comes later, and then its marks.
  if not window.rendered then going.remarked(window) end
end

--- Returns the start of the typed text of a console after its body changes to `body`.
local function console_start(window: Part, body: string): integer
  local its = Updates.difference(window.body, body)
  return Cons.after(assert(window.console), its.at, #its.was, #its.now)
end

--- Moves the start of the typed text of a console, before its body changes to `body`.
function Model.console_moved(window: Part, body: string)
  if window.console == nil then return end
  local its = Updates.difference(window.body, body)
  window.console = console_start(window, body)
  assert(window.cons):moved(its.at, #its.was, #its.now)
end

function Model.set_body(window: Part, body: string, anew?: boolean, reach?: integer)
  -- The field of the page has no other line breaks, and its text must be that of the console.
  if window.console ~= nil then body = body:gsub("\r\n?", "\n") end
  Model.console_moved(window, body)
  window.body, window.old, going.unkept = body, nil, true
  Model.sent_body(window, nil, anew)
  Model.drawn(window, reach)
  -- As in a tag, a completion ends when something else changes the line.
  local its = going.completing
  if its ~= nil and its.id == window.id and its.body and body:sub((window.console or #body) + 1) ~= its.tag then
    going.completed()
  end
end

--- Changes the text of a console: `now` replaces `was` at the byte `at`. `sent` is whether it is a text for the program, and not one from it. The page
--- does not get the change yet.
function Model.console_puts(window: Part, at: integer, was: string, now: string, sent?: boolean)
  if was == now then return end
  local its: Updates.Change = { at = at, was = was, now = now }
  window.body = window.body:sub(1, at - 1) .. now .. window.body:sub(at + #was)
  if sent ~= true then
    window.console = assert(window.console) + #now - #was
    for _, one in ipairs(assert(window.cons).sent) do
      one.at = one.at + #now - #was
    end
  end
  assert(window.updates):took(window.body, its)
  if not (Updates.shifted(window.steps or {}, its, false) and Updates.shifted(window.undone or {}, its, true)) then
    window.steps, window.undone = nil, nil
    Model.offer(window)
  end
  going.unkept = true
end

--- Adds output to a console, before the text that the person types.
local function console_adds(window: Part, said: string)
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
  Model.console_puts(window, from, window.body:sub(from, from + count - 1), "")
  start = assert(window.console)
  if start + #said > MOST.body then
    local kept = window.body:sub(1, start):sub(-MOST.body // 2):gsub("^[\x80-\xBF]+", "")
    Model.console_puts(window, 1, window.body:sub(1, start - #kept), "")
    start = assert(window.console)
    count = 1
  end
  Model.console_puts(window, start + 1, "", said)
  if count > 0 or assert(window.console) < #window.body then
    Model.sent_body(window)
  elseif said ~= "" then
    Model.sent_body(window, said)
  end
end

--- Returns the console of a window that has a field for messages.
function Model.console_field(window: Part): Cons
  if window.cons == nil or not window.cons!.field then
    if window.cons ~= nil then window.cons!:close() end
    window.cons, window.console = Cons.new(false, window.rendered, window.early or {}), nil
    window.early = nil
  end
  return window.cons!
end

--- Returns what was sent to the program of a window. If no program reads there yet, the window becomes a console, with the output point at the end of
--- its text.
function Model.console_of(window: Part): Cons
  if window.input == true then return Model.console_field(window) end
  if window.cons == nil then
    local file = window.running == nil and Fs.basename(window.holds or "+"):sub(1, 1) ~= "+"
    window.cons, window.console = Cons.new(file, window.rendered), #window.body
    window.updates = window.updates or Updates.new()
    window.old, window.rendered, window.early = nil, false, nil
    Model.stated(window)
    Model.offer(window)
  end
  return window.cons!
end

--- Makes a window that shows a file that again, if no program uses its console now.
function Model.console_rests(window: Part, cons: Cons)
  if cons.readers > 0 or cons.hold or cons.field or not cons.guest or window.cons ~= cons then
    return
  end
  window.cons, window.console, window.rendered = nil, nil, cons.rendered
  cons:close()
  Model.stated(window)
  Model.offer(window)
  Model.sent_body(window)
end

--- Ends the console or the field of a program, whose window is a plain text again. With `stays`, the window keeps it, and what the program has not read
--- waits for its next start.
function Model.console_ends(window: Part, stays: boolean)
  window.early = nil
  local cons = window.cons
  if stays then
    window.cons = if cons ~= nil then cons:again() else nil end
  else
    window.input, window.cons, window.console = nil, nil, nil
    if cons ~= nil then cons:close() end
  end
end

--- Starts the program of a console again if it has ended.
function Model.console_wakes(window: Part)
  local its = window.resumes
  window.wakes = true
  if window.running == nil and its ~= nil then going.starts(window, its) end
end

--- Sends a text to the program that reads `cons`. It goes in before the draft of the person.
function Model.console_sends(window: Part, text: string)
  if text == "" then return end
  local cons, said = assert(window.cons), String.as_utf8(text):gsub("\r\n?", "\n")
  -- The answer, and the next text, start on a line of their own.
  if not String.ends_with(said, "\n") then said = said .. "\n" end
  local at = cons:draft(assert(window.console))
  Model.console_puts(window, at + 1, "", said, true)
  cons:send(at + #said, cons.hold)
  if at + #said == #window.body then Model.sent_body(window, said) else Model.sent_body(window) end
  Model.console_wakes(window)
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
  Model.changed({ kind = "marks", id = window.id, marked = Json.array(its), units = Lines.units(window.body, #window.body) })
end

function Model.add_output(window: Part, text: string)
  if window.old == true then
    Model.set_body(window, String.as_utf8(text), true)
    return
  end
  local first = window.body == ""
  local said = String.as_utf8(text)
  if window.console ~= nil then
    console_adds(window, said)
    return
  end
  if #window.body + #said > MOST.body then
    Model.set_body(window, String.as_utf8((window.body .. said):sub(-MOST.body // 2)))
  else
    window.body = window.body .. said
    going.unkept = true
    Model.sent_body(window, said)
    -- Fast output is drawn only a few times each second.
    if first then
      Model.drawn(window)
    elseif window.rendered then
      Model.caught_up(window, true)
    elseif outline_shows(window) then
      Model.colored(window)
    end
  end
end

return Model
