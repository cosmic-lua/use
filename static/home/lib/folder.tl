--- Lists a folder as a table in Markdown, with the size, the time of the last change and a link for each entry.

local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local String = require("cosmic.string")
local Time = require("cosmic.time")

local record Folder
end

local record Entry
  name: string
  is_dir: boolean
  --- The size as the table shows it.
  size: string
  --- The time of the last change, or "" for an entry that went away meanwhile.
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

--- Returns the number of entries in the folder `path`, or "" if it cannot be read.
local function count_of(path: string): string
  local names, _ = Fs.list(path)
  if names == nil then return "" end
  local count = 0
  for _, name in ipairs(names) do
    if is_plain(name) then count = count + 1 end
  end
  return tostring(count) .. (if count == 1 then " item" else " items" end)
end

local function entry(folder: string, name: string): Entry
  local path = folder .. "/" .. name
  -- A link counts as its target. One without a target is still an entry.
  local its, _ = Fs.stat(path)
  if its == nil then
    local bare, _ = Fs.lstat(path)
    its = bare
  end
  if its == nil then return { name = name, is_dir = false, size = "", changed = "" } end
  local is_dir = its.kind == "dir"
  return { name = name, is_dir = is_dir, size = if is_dir then count_of(path) else Folder.size(its.size) end, changed = Time.format_rfc3339(its.mtime * 1000000000) }
end

--- Returns the cell of the table with the link to an entry.
local function link(folder: string, one: Entry): string
  local shown = one.name .. (if one.is_dir then "/" else "" end)
  local words = String.as_utf8(shown):gsub("%c", "?"):gsub("[\\`*_~%[%]<>|&!]", "\\%0")
  -- The page decodes the address of a link.
  local address = (folder .. "/" .. shown):gsub("[%c%%<>|\\&]", function(sign: string): string
    return ("%%%02X"):format(sign:byte()!)
  end)
  return "[" .. words .. "](<" .. address .. ">)"
end

--- Returns the table of the folder `path`: first its folders, then its files. Entries whose name begins with a dot are left out.
function Folder.text(path: string): (string) | (nil, Failure)
  local names, why = Fs.list(path)
  if names == nil then return nil, why end
  local folder = path:gsub("/+$", "")
  local all: mut {Entry} = {}
  for _, name in ipairs(names) do
    if is_plain(name) then all[#all + 1] = entry(folder, name) end
  end
  table.sort(all, function(a: Entry, b: Entry): boolean
    if a.is_dir ~= b.is_dir then return a.is_dir end
    return a.name < b.name
  end)
  local out: mut {string} = { "| size | changed | name |", "| ---: | --- | --- |" }
  for _, one in ipairs(all) do
    out[#out + 1] = "| " .. one.size .. " | " .. one.changed .. " | " .. link(folder, one) .. " |"
  end
  return table.concat(out, "\n") .. "\n"
end

return Folder
