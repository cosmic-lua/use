--- Reads the person's file `kinds.tl`, which sets how a window shows each kind of file, and which folders are books.

local Data = require("lib.data")
local Docs = require("lib.docs")
local Own = require("lib.own")
local Shape = require("cosmic.shape")
local String = require("cosmic.string")

local record Kinds
  --- One end of a file name, how to show such a file, and the line in the file. If `how` is `book`, `ending` is a folder.
  record Kind
    ending: string
    how: string
    line: integer
  end
  --- The result of reading the file.
  record Read
    kinds: {Kind}
    --- The errors, each with its line.
    faults: {string}
  end
end

--- Reads the kinds from `text`.
function Kinds.read(text: string): Kinds.Read
  local file = Data.file("kinds.tl", text, Shape.map(Shape.string))
  local out: mut {Kinds.Kind} = {}
  for _, ending in ipairs(file:names()) do
    local how = file.values[ending]
    if how is string then
      out[#out + 1] = { ending = if how == "book" then ending else ending:lower() end, how = how, line = file.lines[ending] or 1 }
    end
  end
  return { kinds = out, faults = file:sorted() }
end

--- Returns how to show the file `name`, or "" for its source. The longest end has priority, and then the last line.
function Kinds.of(all: {Kinds.Kind}, name: string): string
  local best, how = 0, ""
  for _, one in ipairs(all) do
    if one.how ~= "book" and #one.ending >= best and String.ends_with(name:lower(), one.ending) then
      best, how = #one.ending, one.how
    end
  end
  return how
end

--- Returns the folder of the book that has the file `path` as a page, or nil. All pages of a book open in one window. Only a Markdown file can be a
--- page. A folder in the folder of a book belongs to the book too, unless it is a book itself.
function Kinds.book(all: {Kinds.Kind}, path: string): string?
  if Kinds.of(all, path) ~= "markdown" then return nil end
  local best: string? = nil
  for _, one in ipairs(all) do
    if one.how == "book" then
      local name = one.ending:gsub("^~/", ""):gsub("/*$", "") .. "/"
      -- The documentation is in another folder in a test.
      local folder = if name == "/docs/" then Docs.ROOT .. "/" elseif String.starts_with(name, "/") then name else Own.HOME .. "/" .. name end
      if String.starts_with(path, folder) and (best == nil or #folder > #best) then
        best = folder
      end
    end
  end
  return best
end

return Kinds
