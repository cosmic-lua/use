--- The acts: what the page, an app or a program can do with a window, a column or the page by a line of `ctl`, such as `move 3`. This is the one list of them.
--- apps/windows/acts_of_windows.tl and acts_of_page.tl do them, and lib/acme.tl offers them in /mnt/acme.

local Failure = require("cosmic.failure")

--- Who wants an act. What a program does leaves the selection, the cursor and the view of the person as they are.
local enum Who
  "person"
  "program"
end

--- What an act is for.
local enum Place
  "window"
  "column"
  "page"
end

local enum Name
  "above"
  "apply"
  "back"
  "binds"
  "change"
  "clean"
  "cleartag"
  "column"
  "columns"
  "comment"
  "complete"
  "cursor"
  "del"
  "delcol"
  "dirty"
  "divide"
  "docs"
  "do"
  "dot"
  "draw"
  "drop"
  "edit"
  "enter"
  "erase"
  "escape"
  "execute"
  "find"
  "first"
  "focus"
  "fold"
  "folder"
  "forget"
  "forgot"
  "get"
  "go"
  "held"
  "hidden"
  "hide"
  "jumped"
  "leaves"
  "left"
  "less"
  "lists"
  "line"
  "lock"
  "look"
  "map"
  "more"
  "move"
  "name"
  "new"
  "newcol"
  "next"
  "now"
  "open"
  "past"
  "pick"
  "picture"
  "plumb"
  "press"
  "previous"
  "put"
  "reach"
  "redo"
  "restart"
  "reveal"
  "right"
  "run"
  "say"
  "seen"
  "select"
  "send"
  "show"
  "size"
  "sort"
  "source"
  "start"
  "start-in"
  "stop"
  "stops"
  "store"
  "stroke"
  "swap"
  "switch"
  "tag"
  "talk"
  "talks"
  "tap"
  "tidy"
  "top"
  "try"
  "turn"
  "typed"
  "undo"
  "view"
  "whole"
  "window"
  "windows"
  "words"
end

local record Act
  name: Name
  --- Where it works.
  on: {Place}
  --- The whole line as an example, if the act needs words after its name.
  like?: string
  --- An example with the words that it can have, if it needs none.
  example?: string
  --- What it does, for the README of /mnt/acme. An act without this is only for a host.
  about?: string
  --- Whether the first of these words is a number.
  number?: boolean
  --- Whether it moves the view. In /mnt/acme, only the `ctl` of a screen does that.
  moves?: boolean
  --- Whether it works for a window that is off the page, and leaves it there.
  off?: boolean
  --- Whether the active window stays the same after this act of a host, or the program of the windows names it. If such an act fails because something else has
  --- changed the layout since, the person gets no error: the host has the new layout.
  stays?: boolean
  --- What the host must be able to do (lib/able.tl).
  needs?: string
end

local record Acts
  type Act = Act
  type Name = Name
  type Place = Place
  type Who = Who
  ALL: {Act}
  --- Returns the act of a line of `ctl`, or nil if there is none with its first word.
  of: function(line: string): Acts.Act?
  --- Returns true if the act works there.
  has: function(name: string, place: Acts.Place): boolean
  --- Returns the lists of the acts for a person or a program that writes to `ctl`, as Markdown.
  readme: function(): string
  --- Returns the act `name` with the words `rest` for a window, a column or the page, or what is wrong with that line.
  take: function(name: string, rest: string, place: Acts.Place): (Acts.Act) | (nil, Failure)
end

local ANY <const>: {Place} = { "window", "column", "page" }
local PARTS <const>: {Place} = { "window", "column" }

Acts.ALL = {
  -- The text of a window.
  { name = "get", on = { "window" }, about = "reads the file again" },
  { name = "put", on = { "window" }, about = "saves the text" },
  { name = "undo", on = { "window" }, about = "takes the last change of the text back" },
  { name = "redo", on = { "window" }, about = "makes that change again" },
  { name = "edit", on = { "window" }, like = "edit ,s/old/new/g", about = "changes the text, and ignores what you selected" },
  { name = "sort", on = { "window" }, like = "sort size", about = "sorts the list of a folder by `size`, `changed` or `name`" },
  { name = "clean", on = { "window" }, about = "says that the text has no unsaved changes" },
  { name = "dirty", on = { "window" }, about = "says that it has some" },
  { name = "source", on = { "window" }, about = "shows the source of the text" },
  { name = "view", on = { "window" }, about = "shows the text as a page" },
  { name = "change", on = { "window" }, like = "change {\"block\":1}" },
  -- Its program.
  { name = "stop", on = { "window" }, about = "stops the program of the window" },
  { name = "stops", on = { "window" }, about = "tells the page that the program handles `Stop` itself, as an event. After `stops only`, a press does what it does without a program that reads `event`" },
  { name = "send", on = { "window" }, about = "sends the text, as `Send` does" },
  { name = "now", on = { "window" }, about = "does the same, and the receiver stops its work for it" },
  { name = "say", on = { "window" } },
  { name = "above", on = { "window" }, example = "above **Step 2** of 3", about = "shows a line of Markdown above the field for messages, which does not scroll away. Without words, there is none" },
  { name = "folder", on = { "window" }, example = "folder /machine/my files", about = "names the folder of the window, if its name cannot show it, because the folder has a space or a `|`" },
  { name = "binds", on = { "window" }, example = "binds bind /n/other /mnt/agent", off = true, about = "runs these `bind`, `mount` and `unmount`, with `&&` between them, before the program of the window goes on after the page loads again. In the shell of a window or a script, the variable `BINDS` has such a line of what was bound there" },
  { name = "hidden", on = { "window" }, example = "hidden api.example.com sk- Type a key", about = "shows [a field for a key](/use/guide/12-connections.md)" },
  { name = "typed", on = { "window" } },
  { name = "forget", on = { "window" }, like = "forget api.example.com", needs = "Keys", about = "shows a button that deletes the key of a host" },
  { name = "forgot", on = { "window" } },
  { name = "seen", on = { "window" } },
  -- Lines and words of tags.
  { name = "run", on = ANY, example = "run make", about = "runs a line as if you typed it after the bar. In the window of an agent, that line goes to the model" },
  { name = "press", on = ANY, example = "press Get", about = "does what a click on that word does" },
  { name = "do", on = ANY, like = "do Del", about = "does a word of the tags" },
  { name = "enter", on = ANY },
  { name = "line", on = { "window" }, example = "line make test", about = "shows words after the bar. They do not run" },
  { name = "start", on = PARTS, like = "start make", off = true },
  { name = "start-in", on = PARTS, like = "start-in 3 make", off = true },
  { name = "execute", on = { "window" }, like = "execute 120", number = true },
  { name = "complete", on = ANY },
  { name = "past", on = ANY },
  { name = "pick", on = ANY },
  { name = "lists", on = { "window" } },
  { name = "escape", on = ANY },
  { name = "leaves", on = ANY, off = true, stays = true },
  { name = "words", on = { "window" } },
  -- The selection and the search.
  { name = "select", on = { "window" }, like = "select 120 2", number = true },
  { name = "reach", on = { "window" }, like = "reach 120", number = true },
  { name = "tap", on = { "window" }, like = "tap 120", number = true },
  { name = "more", on = { "window" }, like = "more 120 125", number = true },
  { name = "less", on = { "window" } },
  { name = "dot", on = { "window" }, stays = true },
  { name = "held", on = { "window" } },
  { name = "find", on = { "window" } },
  { name = "look", on = { "window" } },
  { name = "next", on = PARTS, moves = true, stays = true },
  { name = "previous", on = PARTS, moves = true, stays = true },
  { name = "fold", on = { "window" }, like = "fold 120", number = true },
  { name = "reveal", on = { "window" }, like = "reveal 120", number = true },
  { name = "whole", on = { "window" } },
  { name = "top", on = { "window" }, about = "goes to the start of the text" },
  { name = "cursor", on = { "window" } },
  -- Files and links.
  { name = "open", on = PARTS, like = "open plan.md", off = true, about = "opens a file, or an address such as `plan.md:5`" },
  { name = "new", on = ANY, example = "new plan.md", about = "opens a file that can be missing" },
  { name = "plumb", on = ANY, off = true },
  { name = "docs", on = { "page" } },
  { name = "picture", on = { "page" }, like = "picture sky.png" },
  -- Comments and drawings.
  { name = "comment", on = { "window", "page" }, like = "comment {\"text\":\"old\",\"words\":\"Why?\"}" },
  { name = "apply", on = { "page" }, like = "apply k3x9a7bq", about = "makes the edit that a comment suggests" },
  { name = "talk", on = { "window" }, like = "talk k3x9a7bq" },
  { name = "talks", on = { "window" } },
  { name = "draw", on = ANY, needs = "Draw", example = "draw pen", about = "starts to draw. `draw pen`, `draw arrow`, `draw box`, `draw text` and `draw erase` choose the tool, and `draw done` ends it" },
  { name = "stroke", on = { "window" } },
  { name = "erase", on = { "window" }, like = "erase k3x9a7bq", about = "removes a mark" },
  -- Windows and columns.
  { name = "del", on = { "window" }, off = true, about = "closes the window" },
  { name = "hide", on = { "window" }, off = true, about = "takes the window of a running program off the page" },
  { name = "show", on = PARTS, about = "returns it. After `do ID`, it also brings a window or a column into view" },
  { name = "size", on = PARTS, about = "makes the window large. `size all`, `size share` and `size tag` do what `Maximize`, `Share` and `Collapse` do" },
  { name = "focus", on = { "window" }, moves = true },
  { name = "move", on = PARTS, like = "move 3", stays = true, about = "moves a window to a column. `move b` and `move 3b` name the place too, and `move work 1` the column and the place. For a column, it is the new number of the column" },
  { name = "swap", on = PARTS, like = "swap 3", about = "swaps two columns, or with `swap 3b` two windows" },
  { name = "drop", on = PARTS, like = "drop k3f9a2xq 120", stays = true },
  { name = "divide", on = PARTS, like = "divide 120", number = true, stays = true },
  { name = "try", on = PARTS, example = "try divide 120", stays = true },
  { name = "name", on = PARTS, like = "name plan.md", about = "gives the window or the column another name" },
  { name = "tag", on = { "window" }, like = "tag plan.md Get Del make |", about = "sets the whole tag. The words become commands. Without the bar, what comes after it stays" },
  { name = "cleartag", on = { "window" }, about = "removes what comes after the bar" },
  { name = "newcol", on = { "page" }, example = "newcol work", about = "makes a column at the end" },
  { name = "delcol", on = { "column" }, about = "removes the column" },
  { name = "tidy", on = { "page" }, about = "closes the output of programs that have ended, and empty columns" },
  -- The view.
  { name = "window", on = ANY, like = "window k3f9a2xq", moves = true, about = "goes to a window by its id. After `do ID`, a letter such as `b` is a window in the same column" },
  { name = "column", on = { "page" }, like = "column 3", moves = true, about = "goes to a column: its name or its number" },
  { name = "columns", on = { "page" }, like = "columns 3", number = true, moves = true, about = "shows so many columns" },
  { name = "windows", on = { "column", "page" }, moves = true, example = "windows 3", about = "shows so many windows in each column" },
  { name = "first", on = { "column" }, moves = true, stays = true },
  { name = "left", on = { "page" }, moves = true, about = "moves the view by one column" },
  { name = "right", on = { "page" }, moves = true, about = "moves it back" },
  { name = "turn", on = { "page" }, like = "turn 1", moves = true },
  { name = "back", on = { "page" }, moves = true, about = "goes to where you were before" },
  { name = "go", on = { "page" }, like = "go 1", moves = true },
  { name = "jumped", on = { "page" }, like = "jumped {\"from\":{},\"to\":{}}" },
  { name = "map", on = ANY, moves = true, about = "shows all windows small" },
  -- The page itself.
  { name = "lock", on = { "page" }, needs = "Lock", about = "locks the page" },
  { name = "switch", on = { "page" }, example = "switch work", about = "goes to another environment" },
  { name = "restart", on = { "page" }, about = "loads the page again" },
  { name = "store", on = ANY },
}

local BY_NAME: mut {string: Act} = {}
for _, one in ipairs(Acts.ALL) do
  BY_NAME[one.name] = one
end

function Acts.of(line: string): Acts.Act?
  return BY_NAME[line:match("^%S+") or ""]
end

local function works(act: Act, place: Place): boolean
  for _, one in ipairs(act.on) do
    if one == place then return true end
  end
  return false
end

function Acts.has(name: string, place: Acts.Place): boolean
  local act = BY_NAME[name]
  return act ~= nil and works(act, place)
end

function Acts.take(name: string, rest: string, place: Acts.Place): (Acts.Act) | (nil, Failure)
  local act = BY_NAME[name]
  if act == nil then return nil, Failure.new(name .. ": there is no such command of ctl") end
  if not works(act, place) then
    return nil, Failure.new(name .. ": this is a command for a " .. table.concat(act.on, " or a ") .. ", and not for a " .. place)
  end
  if act.like ~= nil and (rest == "" or (act.number == true and rest:find("^%-?%d") == nil)) then
    return nil, Failure.new(name .. ": write a line such as " .. act.like!)
  end
  return act
end

function Acts.readme(): string
  local lists: mut {string: mut {string}} = { window = {}, column = {}, page = {}, view = {} }
  for _, one in ipairs(Acts.ALL) do
    if one.about == nil then continue end
    local line = "- `" .. (one.like or one.example or one.name) .. "`: " .. one.about! .. "."
    if one.moves ~= true and #one.on > 1 then
      line = line .. " For a " .. table.concat(one.on, " or a ") .. "."
    end
    local list = lists[if one.moves == true then "view" else one.on[1]! end]!
    list[#list + 1] = line
  end
  return "For a window, in `ID/ctl`:\n\n" .. table.concat(lists["window"]!, "\n") .. "\n\nFor the page, in `columns/ctl` and `screens/main/ctl`:\n\n" .. table.concat(lists["page"]!, "\n") ..
    "\n\nFor the view, only in `screens/main/ctl`:\n\n" .. table.concat(lists["view"]!, "\n") ..
    "\n\nFor a column, in `screens/main/ctl` after `do` and the name of the column, such as `do work delcol`:\n\n" .. table.concat(lists["column"]!, "\n") .. "\n"
end

return Acts
