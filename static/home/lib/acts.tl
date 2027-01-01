--- The acts: what the page, an app or a program can do with a window, a column or the page by a line of `ctl`, such as `move 3`. This is the one list of them.
--- apps/windows/commands.tl does them, and lib/acme.tl offers them in /mnt/acme.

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
  "back"
  "change"
  "clean"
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
  "does"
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
  "key"
  "leaves"
  "left"
  "less"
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
  "tap"
  "tidy"
  "top"
  "turn"
  "typed"
  "undo"
  "view"
  "whole"
  "window"
  "windows"
  "word"
  "words"
end

local record Act
  name: Name
  --- Where it works.
  on: {Place}
  --- The whole line as an example, if the act needs words after its name.
  like?: string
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
  --- Returns the act `name` with the words `rest` for a window, a column or the page, or what is wrong with that line.
  take: function(name: string, rest: string, place: Acts.Place): (Acts.Act) | (nil, Failure)
end

local ANY <const>: {Place} = { "window", "column", "page" }
local PARTS <const>: {Place} = { "window", "column" }

Acts.ALL = {
  -- The text of a window.
  { name = "get", on = { "window" } },
  { name = "put", on = { "window" } },
  { name = "undo", on = { "window" } },
  { name = "redo", on = { "window" } },
  { name = "edit", on = { "window" }, like = "edit ,s/old/new/g" },
  { name = "sort", on = { "window" }, like = "sort size" },
  { name = "clean", on = { "window" } },
  { name = "dirty", on = { "window" } },
  { name = "source", on = { "window" } },
  { name = "view", on = { "window" } },
  { name = "change", on = { "window" }, like = "change {\"block\":1}" },
  -- Its program.
  { name = "stop", on = { "window" } },
  { name = "stops", on = { "window" } },
  { name = "send", on = { "window" } },
  { name = "now", on = { "window" } },
  { name = "say", on = { "window" } },
  { name = "folder", on = { "window" } },
  { name = "hidden", on = { "window" } },
  { name = "typed", on = { "window" } },
  { name = "forget", on = { "window" }, like = "forget api.example.com", needs = "Keys" },
  { name = "forgot", on = { "window" } },
  { name = "seen", on = { "window" } },
  -- Lines and words of tags.
  { name = "run", on = ANY },
  { name = "press", on = ANY },
  { name = "word", on = ANY },
  { name = "does", on = { "window" } },
  { name = "key", on = ANY },
  { name = "enter", on = ANY },
  { name = "line", on = { "window" } },
  { name = "start", on = PARTS, like = "start make", off = true },
  { name = "start-in", on = PARTS, like = "start-in 3 make", off = true },
  { name = "execute", on = { "window" }, like = "execute 120", number = true },
  { name = "complete", on = ANY },
  { name = "past", on = ANY },
  { name = "pick", on = ANY },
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
  { name = "top", on = { "window" } },
  { name = "cursor", on = { "window" } },
  -- Files and links.
  { name = "open", on = PARTS, like = "open plan.md", off = true },
  { name = "new", on = ANY },
  { name = "plumb", on = ANY, off = true },
  { name = "docs", on = { "page" } },
  { name = "picture", on = { "page" }, like = "picture sky.png" },
  -- Comments and drawings.
  { name = "comment", on = { "window", "page" }, like = "comment {\"text\":\"old\",\"words\":\"Why?\"}" },
  { name = "draw", on = ANY, needs = "Draw" },
  { name = "stroke", on = { "window" } },
  { name = "erase", on = { "window" }, like = "erase k3x9a7bq" },
  -- Windows and columns.
  { name = "del", on = { "window" }, off = true },
  { name = "hide", on = { "window" }, off = true },
  { name = "show", on = PARTS },
  { name = "size", on = PARTS },
  { name = "focus", on = { "window" }, moves = true },
  { name = "move", on = PARTS, like = "move 3", stays = true },
  { name = "swap", on = PARTS, like = "swap 3" },
  { name = "drop", on = { "window" }, like = "drop k3f9a2xq 120", stays = true },
  { name = "divide", on = PARTS, like = "divide 120", number = true, stays = true },
  { name = "name", on = { "column" }, like = "name work" },
  { name = "newcol", on = { "page" } },
  { name = "delcol", on = { "column" } },
  { name = "tidy", on = { "page" } },
  -- The view.
  { name = "window", on = PARTS, like = "window b", moves = true },
  { name = "column", on = { "page" }, like = "column 3", moves = true },
  { name = "columns", on = { "page" }, like = "columns 3", number = true, moves = true },
  { name = "windows", on = { "column", "page" }, moves = true },
  { name = "first", on = { "column" }, moves = true, stays = true },
  { name = "left", on = { "page" }, moves = true },
  { name = "right", on = { "page" }, moves = true },
  { name = "turn", on = { "page" }, like = "turn 1", moves = true },
  { name = "back", on = { "page" }, moves = true },
  { name = "go", on = { "page" }, like = "go 1", moves = true },
  { name = "jumped", on = { "page" }, like = "jumped {\"from\":{},\"to\":{}}" },
  { name = "map", on = ANY, moves = true },
  -- The page itself.
  { name = "lock", on = { "page" }, needs = "Lock" },
  { name = "switch", on = { "page" } },
  { name = "restart", on = { "page" } },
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

return Acts
