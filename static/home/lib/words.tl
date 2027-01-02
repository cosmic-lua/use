--- The words of the tags, such as `Del` and `Newcol`, each with its act (lib/acts.tl). The list of `Do`, Tab, `NAME --help` and the shell read this list too.
---
--- In a tag, the window program does the word itself. In a shell, a script and an agent, the app `word` does it. If the person has an app with the
--- name of a word, it runs in the place of the word.

local Acts = require("lib.acts")
local String = require("cosmic.string")

local record Word
  name: string
  --- The help: the first sentence is also in the list of `Do`. `New` has none here, because it is an app too.
  about?: string
  --- Its act, and the words that always follow it. A word without an act is only for the host.
  act?: Acts.Name
  with?: string
  --- Whether the act is for the page, and not for a window or a column.
  page?: boolean
  --- Whether other words can follow.
  more?: boolean
  --- For a word that needs other words: an example of the whole line, such as `Column 3`, and what returns the line of `ctl` for the words after it. It
  --- returns nil if they are wrong.
  like?: string
  reads?: function(act: string, rest: string): string?
  --- Whether the page does the typed word also in the tag of a program that takes lines, such as an agent.
  soon?: boolean
  --- Whether it needs what only the host knows: the selection, the cursor or the search of the person. The host then gets the word, and answers with a line of
  --- `ctl` that has this.
  asks?: boolean
  --- Whether the page adds it to tags. Then no window has this name, and the program of a window does not get a press on it.
  ours?: boolean
end

local record Words
  type Word = Word
  --- A line that is a word of the tags, with its line of `ctl`.
  record Line
    word: Words.Word
    does: string
  end

  ALL: {Words.Word}
  --- Returns the word `name`, or nil.
  named: function(name: string): Words.Word?
  has: function(name: string): boolean
  --- Returns what the line runs. Returns nil for any other line, such as `Del the last line` or `Del --help`.
  of: function(line: string): Words.Line?
  --- Returns what to write in place of a line with the word `name` that [`Words.of`] does not know.
  wrong: function(name: string): string
end

local function number(act: string, rest: string): string?
  return if rest:find("^%d+$") ~= nil then act .. " " .. rest else nil end
end

local function letter(act: string, rest: string): string?
  return if rest:find("^%l$") ~= nil then act .. " " .. rest else nil end
end

local function shown(_: string, rest: string): string?
  if rest == "Windows" then return "windows" end
  local n, what = rest:match("^(%d+) +(%a+)$")
  return if what == "Column" or what == "Columns" then "columns " .. n! elseif what == "Window" or what == "Windows" then "windows " .. n! else nil end
end

--- Takes a place such as `3`, `b`, `3b` and `3 before b`. In `Move on`, the word is no place.
local function spot(act: string, rest: string): string?
  local one = rest:match("^%d*%s*(%l)$") or rest:match("^%d*%s*before%s+(%l)$") or rest:match("^%d+$")
  return if one ~= nil then act .. " " .. rest else nil end
end

local function words(act: string, rest: string): string?
  return if rest ~= "" then act .. " " .. rest else nil end
end

Words.ALL = {
  { name = "Left", act = "left", page = true, soon = true, about = "Goes to the next column on the left: `Left`." },
  { name = "Right", act = "right", page = true, soon = true, about = "Goes to the next column on the right: `Right`." },
  { name = "Back", act = "back", page = true, about = "Returns to the place before a jump: `Back`." },
  { name = "Newcol", act = "newcol", page = true, ours = true, about = "Makes a column: `Newcol`." },
  { name = "Tidy", act = "tidy", page = true, ours = true, about = "Closes empty columns and the output of programs that ended: `Tidy`." },
  { name = "Map", act = "map", page = true, ours = true, about = "Shows all windows at once, small: `Map`. A click on one goes to it." },
  { name = "Restart", act = "restart", page = true, about = "Ends all programs, and starts the page again: `Restart`." },
  { name = "Lock", act = "lock", page = true, more = true, about = "Locks the files with a passkey: `Lock`. `Lock new` makes another passkey for the next `Lock`." },
  { name = "Go", act = "pick", with = "Go", page = true, more = true, about = "Finds a window or a file by a few letters, and goes to it: `Go plan`. Without letters, the tag of the page lists them." },
  { name = "Do", act = "pick", with = "Do", page = true, more = true, about = "Finds a command by a few letters, and does it: `Do undo`. Without letters, the tag of the page lists them." },
  { name = "Column", act = "column", like = "Column 1", reads = number, page = true, soon = true, about = "Goes to a column: `Column 3`." },
  { name = "Show", act = "columns", like = "Show 3 Windows", reads = shown, page = true, soon = true, about = "Sets how many columns or windows are in view: `Show 3 Columns` or `Show 3 Windows`. The number of windows is for the column of the window where you run it, or for all columns without a number of their own if you run it in the tag of the page." },
  { name = "Window", act = "window", like = "Window a", reads = letter, soon = true, about = "Goes to a window of this column by its letter: `Window b`." },
  { name = "Move", act = "move", like = "Move 1", reads = spot, soon = true, about = "Moves the window to another place: `Move 3` to column 3, `Move b` before the window b of its column, and `Move 3b` or `Move 3 before b` for both." },
  { name = "Swap", act = "swap", like = "Swap 1", reads = spot, soon = true, about = "Exchanges the column with another one, `Swap 1`, or the window with another window: `Swap b` in its column, `Swap 3b` in column 3." },
  { name = "Maximize", act = "size", with = "all", soon = true, about = "Gives the window all the space of its column: `Maximize`. The other windows in view show only their tags." },
  { name = "Share", act = "size", with = "share", soon = true, about = "Gives the window its share of the column again, as before `Maximize` or `Collapse`: `Share`." },
  { name = "Collapse", act = "size", with = "tag", soon = true, about = "Shows only the tag of the window: `Collapse`. The other windows in view get its space." },
  { name = "Get", act = "get", ours = true, about = "Reads the file of the window again: `Get`." },
  { name = "Put", act = "put", ours = true, about = "Writes the text of the window to its file: `Put`." },
  { name = "Undo", act = "undo", ours = true, about = "Takes back the last change of the window: `Undo`." },
  { name = "Redo", act = "redo", ours = true, about = "Makes the change again that `Undo` took back: `Redo`." },
  { name = "Source", act = "source", ours = true, about = "Shows the source of the text in the window: `Source`. `View` shows it rendered again." },
  { name = "View", act = "view", ours = true, about = "Shows the text of the window as a page: `View`." },
  { name = "Stop", act = "stop", ours = true, about = "Stops the program of the window: `Stop`." },
  { name = "Del", act = "del", ours = true, about = "Closes the window: `Del`." },
  { name = "Delcol", act = "delcol", ours = true, about = "Closes the column; its windows go to the next one: `Delcol`." },
  { name = "Send", act = "send", ours = true, about = "Sends the text to an agent: `Send`." },
  { name = "Draw", act = "draw", about = "Draws marks on the window: `Draw`." },
  { name = "Next", act = "next", asks = true, about = "Goes to the next match, or to the next place that has the selected text: `Next`." },
  { name = "Previous", act = "previous", asks = true, about = "Goes to the previous match, or to the previous place that has the selected text: `Previous`." },
  { name = "More", act = "more", asks = true, about = "Selects a larger part of the text: `More`." },
  { name = "Less", act = "less", asks = true, about = "Selects a smaller part of the text: `Less`." },
  { name = "All", asks = true, about = "Selects the whole text: `All`." },
  { name = "Bar", asks = true, about = "Goes to the line after the bar: `Bar`." },
  { name = "Run", act = "run", asks = true, about = "Runs the selected text, or the line at the cursor: `Run`." },
  { name = "Now", act = "now", asks = true, ours = true, about = "Sends the text to an agent, and interrupts it: `Now`." },
  { name = "Comment", act = "comment", asks = true, about = "Makes a comment on the selected text. Without a selection, shows the comment at the cursor, or the next one: `Comment`." },
  { name = "New", act = "new", ours = true, more = true },
  { name = "Look", act = "look", asks = true, ours = true, more = true, about = "Finds words in the text of the window: `Look WORDS`. Without words, looks for the selected text." },
  { name = "Edit", act = "edit", like = "Edit s/old/new/g", reads = words, ours = true, about = "Changes the text of the window with a command: `Edit ,s/old/new/`. `Source` shows the source of the text." },
  { name = "Sort", act = "sort", like = "Sort size", reads = words, ours = true, about = "Sorts the files in the window of a folder: `Sort size`, `Sort changed` or `Sort name`." },
  { name = "Help", act = "plumb", with = "~/home.md", about = "Opens `home.md`, which lists the parts of the guide: `Help`. The app `Info` tells about the system." },
}

local BY_NAME: mut {string: Word} = {}
for _, one in ipairs(Words.ALL) do
  BY_NAME[one.name] = one
end

function Words.named(name: string): Words.Word? return BY_NAME[name] end

function Words.has(name: string): boolean return BY_NAME[name] ~= nil end

function Words.of(line: string): Words.Line?
  local first, rest = String.trim(line):match("^(%S+)%s*(.*)$")
  local word = BY_NAME[first or ""]
  -- The app `word` prints the help.
  if word == nil or rest == nil or rest == "--help" then return nil end
  local act = (word.act or word.name:lower()) .. (if word.with ~= nil then " " .. word.with! else "" end)
  local does = if word.reads ~= nil then word.reads!(act, rest) elseif rest == "" or word.more == true then String.trim(act .. " " .. rest) else nil end
  return if does ~= nil then { word = word, does = does } else nil end
end

function Words.wrong(name: string): string
  local word = BY_NAME[name]
  if word == nil then return name .. ": there is no such word of the tags" end
  if word.like ~= nil then
    return name .. ": write it like this: " .. word.like! .. (if name == "Edit" then ". Source shows the source of the text" else "" end)
  end
  return name .. " takes no other words"
end

return Words
