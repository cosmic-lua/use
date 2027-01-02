--- What the modules of /mnt/acme (lib/acme.tl) share: what they know of the windows, what the program of the windows can do, and the form of a line.

local Acts = require("lib.acts")
local type Channel = require("cosmic.channel")
local type Edit = require("lib.edit")
local Failure = require("cosmic.failure")
local Json = require("cosmic.json")
local String = require("cosmic.string")

local record AcmeParts
  --- The one screen that the program has today. Step 3 of the plan gives each page and app its own.
  SCREEN: string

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
    --- Runs a line of `ctl` for a window or a column, or for the page without an id. The view stays where it is, unless `moves` is true.
    control: function(id: string?, line: string, moves?: boolean): (true) | (nil, Failure)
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
    follow: function(id: string): AcmeParts.Events
    --- Does what an event would do without a program that follows them.
    returns: function(id: string, event: {string: Json.Value}): (true) | (nil, Failure)
    show: function(): AcmeParts.Shown
    --- The window where the person is, or "".
    active: function(): string
  end
end

AcmeParts.SCREEN = "main"

--- Returns fields as a line of JSON in this order. The id comes first, so `cut -d '"' -f 4` prints it. A field with false or an empty text is left out.
function AcmeParts.row(fields: {{Json.Value}}): string
  local out: mut {string} = {}
  for _, one in ipairs(fields) do
    if one[2] == "" or one[2] == false then continue end
    out[#out + 1] = assert(Json.encode(one[1]!)) .. ":" .. assert(Json.encode(one[2]!))
  end
  return "{" .. table.concat(out, ",") .. "}\n"
end

--- Returns the failure of a file whose window is closed.
function AcmeParts.no_window(id: string): Failure
  return Failure.new("the window " .. id .. " is closed")
end

--- Runs `does` for each line of what a program wrote.
function AcmeParts.lines(data: string, does: function(line: string): (true) | (nil, Failure)): (true) | (nil, Failure)
  for line in String.lines(data) do
    local ok, why = does(line)
    if ok == nil then return nil, why end
  end
  return true
end

--- Runs a command that is not of these files.
function AcmeParts.rest(page: AcmeParts.Page, id: string?, word: string, line: string): (true) | (nil, Failure)
  local act = Acts.of(word)
  if act ~= nil and act.moves == true then
    return nil, Failure.new(word .. ": this would move the view. Only screens/" .. AcmeParts.SCREEN .. "/ctl does that, with a line such as column NAME, window ID or columns 3")
  end
  return page.control(id, line)
end

return AcmeParts
