--- The words of the tags, such as `Del` and `Newcol`. Each one is also an app in ~/apps with the same line of `ctl`, for a `Shell`, a script and an agent.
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
  end

  ALL: {Word}
  of: function(line: string): Words.Word?
  has: function(name: string): boolean
end

local ALL: mut {Words.Word} = {}

local function add(page: boolean, takes: string, words: {string})
  for _, one in ipairs(words) do
    local name, does = one:match("^(%S+) ?(.*)$")
    ALL[#ALL + 1] = { name = assert(name), does = if does == "" then name!:lower() else assert(does) end, page = page, takes = takes }
  end
end

add(true, "", { "Back", "Left", "Right", "Newcol", "Tidy", "Map", "Restart", "Lock" })
add(true, "some", { "Go pick Go", "Do pick Do" })
add(true, "must", { "Column", "Columns" })
add(false, "", { "Get", "Put", "Undo", "Redo", "View", "Stop", "Del", "Delcol", "Send", "Talk", "Draw" })
add(false, "", { "Next does Next", "Previous does Previous", "More does More", "Less does Less", "All does All", "Bar does Bar", "Run does Run", "Now does Now", "Comment does Comment", "Note does Note" })
add(false, "some", { "New", "Edit", "Sort", "Look does Look" })
add(false, "must", { "Move" })
Words.ALL = ALL

--- Returns true if `name` is a word of the tags.
function Words.has(name: string): boolean
  for _, one in ipairs(Words.ALL) do
    if one.name == name then return true end
  end
  return false
end

--- Returns the word that `line` runs, with the whole line of `ctl` in `does`. Returns nil for any other line, such as `Del the last line`.
function Words.of(line: string): Words.Word?
  local first, rest = String.trim(line):match("^(%S+)%s*(.*)$")
  for _, one in ipairs(Words.ALL) do
    if one.name == first and (rest == "") == (one.takes == "" or (one.takes == "some" and rest == "")) then
      return { name = one.name, does = String.trim(one.does .. " " .. assert(rest)), page = one.page, takes = one.takes }
    end
  end
  return nil
end

return Words
