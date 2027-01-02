--- The words of the tags, such as `Del` and `Newcol`. Each one is also an app in /use/apps with the same line of `ctl`, for a shell, a script and an agent.
--- In a tag, the window program does the word itself, which is faster than to start the app. If the person has an own version of the app, it runs instead.

local String = require("cosmic.string")

local record Words
  record Word
    name: string
    --- Its command of `ctl`.
    does: string
    --- Whether the command is for the page, and not for a window or a column.
    page: boolean
    --- Whether other words can follow (`some`) or must follow (`must`).
    takes: string
    --- An example of the whole line, such as `Column 3`.
    like: string
    --- Whether the page does the typed word also in the tag of a program that takes lines, such as an agent.
    soon: boolean
    --- Whether it needs what only the host knows: the selection, the cursor or the search of the person. The host then gets the word, and answers with a line of
    --- `ctl` that has this.
    asks: boolean
  end

  ALL: {Word}
  of: function(line: string): Words.Word?
  has: function(name: string): boolean
  wrong: function(name: string): string
end

local ALL: mut {Words.Word} = {}

local function add(page: boolean, soon: boolean, takes: string, words: {string}, asks?: boolean)
  for _, one in ipairs(words) do
    local name, does = one:match("^(%S+) ?(.*)$")
    ALL[#ALL + 1] = { name = assert(name), does = if does == "" then name!:lower() else assert(does) end, page = page, takes = takes, like = assert(name), soon = soon, asks = asks == true }
  end
end

--- Adds a word that is one only with the right words after it: `reads` returns its command of `ctl`, or nil for any other line.
local READS: mut {string: function(rest: string): string?} = {}
local function reads(page: boolean, soon: boolean, like: string, does: function(rest: string): string?)
  local name = like:match("^%S+")!
  ALL[#ALL + 1] = { name = name, does = "", page = page, takes = "must", like = like, soon = soon, asks = false }
  READS[name] = does
end

add(true, true, "", { "Left", "Right" })
add(true, false, "", { "Back", "Newcol", "Tidy", "Map", "Restart" })
add(true, false, "some", { "Lock", "Go pick Go", "Do pick Do" })
reads(true, true, "Column 1", function(rest: string): string?
  return if rest:find("^%d+$") ~= nil then "column " .. rest else nil end
end)
reads(true, true, "Show 3 Windows", function(rest: string): string?
  if rest == "Windows" then return "windows" end
  local n, what = rest:match("^(%d+) +(%a+)$")
  return if what == "Column" or what == "Columns" then "columns " .. n! elseif what == "Window" or what == "Windows" then "windows " .. n! else nil end
end)
reads(false, true, "Window a", function(rest: string): string?
  return if rest:find("^%l$") ~= nil then "window " .. rest else nil end
end)
--- Returns the command `does` for a place such as `3`, `b`, `3b` and `3 before b`. In `Move on`, the word is no place.
local function spot(does: string): function(rest: string): string?
  return function(rest: string): string?
    local one = rest:match("^%d*%s*(%l)$") or rest:match("^%d*%s*before%s+(%l)$") or rest:match("^%d+$")
    return if one ~= nil then does .. " " .. rest else nil end
  end
end
reads(false, true, "Move 1", spot("move"))
reads(false, true, "Swap 1", spot("swap"))
add(false, true, "", { "Maximize size all", "Share size share", "Collapse size tag" })
add(false, false, "", { "Get", "Put", "Undo", "Redo", "Source", "View", "Stop", "Del", "Delcol", "Send", "Draw" })
add(false, false, "", { "Next", "Previous", "More", "Less", "All", "Bar", "Run", "Now", "Comment" }, true)
add(false, false, "some", { "New" })
add(false, false, "some", { "Look" }, true)
--- Returns the command `does` with the words after it, which must be there.
local function with(does: string): function(rest: string): string?
  return function(rest: string): string?
    return if rest ~= "" then does .. " " .. rest else nil end
  end
end
reads(false, false, "Edit s/old/new/g", with("edit"))
reads(false, false, "Sort size", with("sort"))
Words.ALL = ALL

--- Returns true if `name` is a word of the tags.
function Words.has(name: string): boolean
  for _, one in ipairs(Words.ALL) do
    if one.name == name then return true end
  end
  return false
end

--- Returns the word that `line` runs, with the whole line of `ctl` in `does`. Returns nil for any other line, such as `Del the last line`
--- or `Del --help`.
function Words.of(line: string): Words.Word?
  local first, rest = String.trim(line):match("^(%S+)%s*(.*)$")
  -- The app of the word prints its help (lib/win.tl).
  if rest == "--help" then return nil end
  for _, one in ipairs(Words.ALL) do
    if one.name ~= first then continue end
    local its: string? = nil
    if one.takes == "must" then
      its = READS[one.name]!(rest!)
    elseif rest == "" or one.takes == "some" then
      its = String.trim(one.does .. " " .. rest!)
    end
    if its == nil then return nil end
    return { name = one.name, does = its, page = one.page, takes = one.takes, like = one.like, soon = one.soon, asks = one.asks }
  end
  return nil
end

--- Returns what to write in place of a line with the word `name` that [`Words.of`] does not know.
function Words.wrong(name: string): string
  for _, one in ipairs(Words.ALL) do
    if one.name == name and one.takes == "must" then
      return name .. ": write it like this: " .. one.like .. (if name == "Edit" then ". Source shows the source of the text" else "" end)
    end
  end
  return name .. " takes no other words"
end

return Words
