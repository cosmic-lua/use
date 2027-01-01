--- Lists a folder as a table in Markdown, with the size, the time of the last change and a link for each entry.

local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local String = require("cosmic.string")
local Time = require("cosmic.time")

local record Folder
end

--- The columns by which the table can be sorted.
local COLUMNS <const>: {string} = { "size", "changed", "name" }

local record Entry
  name: string
  is_dir: boolean
  --- The size as the table shows it.
  size: string
  --- The size in bytes, or for a folder the number of its entries.
  amount: integer
  --- The time of the last change, and the part of it below a second.
  seconds: integer
  nanoseconds: integer
  --- That time as text, or "" if it is not known.
  changed: string
end

--- Returns a number of bytes in at most four characters, as `ls -h` does: `812`, `4.2K`, `42K`.
function Folder.size(bytes: integer): string
  if bytes < 1024 then return tostring(bytes) end
  local count, unit = bytes / 1024, 1
  -- 1023.9K has the size 1.0M.
  while count >= 1023.5 and unit < 5 do
    count, unit = count / 1024, unit + 1
  end
  return (if count < 9.95 then "%.1f" else "%.0f" end):format(count) .. ("KMGTP"):sub(unit, unit)
end

--- Returns true if `ls` shows an entry with this name.
local function is_plain(name: string): boolean
  return name:sub(1, 1) ~= "."
end

--- Splits a path such as `guide/*.md` into the folder and the pattern. The pattern is "" for the path of a folder, which ends with a slash, and nil
--- for a file. Only `*` has a meaning in a pattern, and a file with that name comes before a pattern.
local function split(path: string): string, string?
  local folder, last = path:match("^(.*)/([^/]*)$")
  if folder == nil or last == nil then return path, nil end
  if last ~= "" then
    if last:find("*", 1, true) == nil then return path, nil end
    local there, _ = Fs.lstat(path)
    if there ~= nil then return path, nil end
  end
  return folder .. "/", last
end

--- Returns true if a window with the absolute name `path` lists a folder.
function Folder.is(path: string): boolean
  local _, pattern = split(path)
  return pattern ~= nil
end

--- Returns the number of entries in the folder `path`, or nil if it cannot be read.
local function count_of(path: string): integer?
  local names, _ = Fs.list(path)
  if names == nil then return nil end
  local count = 0
  for _, name in ipairs(names) do
    if is_plain(name) then count = count + 1 end
  end
  return count
end

--- Returns the time of the last change as text, or "" for one that [`cosmic.time`] cannot hold, such as a year after 2261.
local function stamp(seconds: integer): string
  if math.abs(seconds) > 9000000000 then return "" end
  return Time.format_rfc3339(seconds * 1000000000)
end

local function entry(folder: string, name: string): Entry
  -- A look at a service would connect to it, and one that never answers would stop the page.
  if folder == "/n" then
    return { name = name, is_dir = true, size = "", amount = 0, seconds = 0, nanoseconds = 0, changed = "" }
  end
  local path = folder .. "/" .. name
  -- A link counts as its target. One without a target is still an entry.
  local its, _ = Fs.stat(path)
  if its == nil then
    local bare, _ = Fs.lstat(path)
    its = bare
  end
  if its == nil then
    return { name = name, is_dir = false, size = "", amount = 0, seconds = 0, nanoseconds = 0, changed = "" }
  end
  local is_dir = its.kind == "dir"
  local amount = if is_dir then count_of(path) else its.size end
  local size = if amount == nil then "" elseif is_dir then String.counted(amount, "item") else Folder.size(amount) end
  return { name = name, is_dir = is_dir, size = size, amount = amount or 0, seconds = its.mtime, nanoseconds = its.mtime_ns, changed = stamp(its.mtime) }
end

--- Returns the cell of the table with the link to an entry.
local function link(folder: string, one: Entry): string
  local shown = one.name .. (if one.is_dir then "/" else "" end)
  local words = String.as_utf8(shown):gsub("%c", "?"):gsub("[\\`*_~%[%]<>|&!]", "\\%0")
  -- The page decodes the address of a link.
  local signs = if String.as_utf8(shown) == shown then "[%c%%<>|\\&]" else "[%c%%<>|\\&\x80-\xFF]" end
  local address = (folder .. "/" .. shown):gsub(signs, function(sign: string): string
    return ("%%%02X"):format(sign:byte()!)
  end)
  return "[" .. words .. "](<" .. address .. ">)"
end

--- Returns true if `name` fits `pattern`, in which each `*` stands for any text.
local function fits(name: string, pattern: string): boolean
  local pieces = { table.unpack(String.split(pattern, "*")) }
  local last = table.remove(pieces)!
  if #pieces == 0 then return name == last end
  local at = 1
  for i, piece in ipairs(pieces) do
    local from, past = name:find(piece, at, true)
    if from == nil or past == nil or (i == 1 and from ~= 1) then return false end
    at = past + 1
  end
  return #name - #last + 1 >= at and String.ends_with(name, last)
end

--- Returns the order after a click on `column`, or nil if there is no such column. An order is the name of a column, with a `-` before it for the
--- opposite direction. The first click puts the largest size, the latest change or the first name at the top.
function Folder.turned(order: string, column: string): string?
  for _, one in ipairs(COLUMNS) do
    if one == column then return if order == column then "-" .. column else column end end
  end
  return nil
end

--- Returns the table of the entries that `path` names, a folder such as `guide/` or a pattern such as `guide/*.md`: first the folders, then the files,
--- each sorted by `order` (Folder.turned), or by name. As in the shell, only a pattern that begins with a dot finds the names that do.
function Folder.text(path: string, order?: string): (string) | (nil, Failure)
  local from, pattern = split(path)
  local names, why = Fs.list(from)
  if names == nil then return nil, why end
  local folder = from:gsub("/+$", "")
  local wanted = if pattern == nil or pattern == "" then "*" else pattern end
  local all: mut {Entry} = {}
  for _, name in ipairs(names) do
    if fits(name, wanted) and (is_plain(name) or not is_plain(wanted)) then
      all[#all + 1] = entry(folder, name)
    end
  end
  local back = String.starts_with(order or "", "-")
  local by = (order or "name"):gsub("^-", "")
  table.sort(all, function(a: Entry, b: Entry): boolean
    if a.is_dir ~= b.is_dir then return a.is_dir end
    -- The order of the names decides between equal entries, in both directions.
    if by == "size" and a.amount ~= b.amount then return (a.amount > b.amount) ~= back end
    if by == "changed" and a.seconds ~= b.seconds then return (a.seconds > b.seconds) ~= back end
    if by == "changed" and a.nanoseconds ~= b.nanoseconds then
      return (a.nanoseconds > b.nanoseconds) ~= back
    end
    if by == "name" then return if back then a.name > b.name else a.name < b.name end end
    return a.name < b.name
  end)
  local heads: mut {string} = {}
  for i, one in ipairs(COLUMNS) do
    local sign = if one ~= by then "" elseif (one == "name") ~= back then " ↑" else " ↓" end
    heads[i] = "[" .. one .. sign .. "](<!Sort " .. one .. ">)"
  end
  local out: mut {string} = { "| " .. table.concat(heads, " | ") .. " |", "| ---: | :--- | :--- |" }
  for _, one in ipairs(all) do
    out[#out + 1] = "| " .. one.size .. " | " .. one.changed .. " | " .. link(folder, one) .. " |"
  end
  return table.concat(out, "\n") .. "\n"
end

return Folder
