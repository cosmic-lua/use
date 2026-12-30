--- Stores the state of the windows in the folder `.windows`: `page.json`, and for each window `ID.json` and `ID.text`, its record and its text.
---
--- A program that prints causes a store each time, and one letter more must not write all windows again. So `write` knows what it wrote last, and writes
--- only what changed.

local Failure = require("cosmic.failure")
local Fs = require("cosmic.fs")
local Own = require("lib.own")
local sys = require("cosmic.sys")

local record Kept
end

local FOLDER <const> = Own.HOME .. "/.windows"
--- The size of a part. The disk of the machine stores a file in pieces of this size, and writes a whole piece for each change in it.
local PIECE <const> = 16384

--- The file that held the whole state in older versions.
local BEFORE <const> = Own.HOME .. "/.windows.json"

--- What this program wrote last in each file.
local written: mut {string: string} = {}

--- Stores `text` in the file `name`, whole or not at all.
function Kept.write(name: string, text: string): (true) | (nil, Failure)
  if written[name] == text then return true end
  -- After a failure, nobody knows what the file has.
  written[name] = nil
  local made, unmade = Fs.mkdirs(FOLDER)
  if made == nil then return nil, unmade end
  local ok, why = Fs.write(FOLDER .. "/" .. name, text, 0x180)
  if ok == nil then return nil, why end
  written[name] = text
  return true
end

--- Stores `text` in the file `name`, from its first part that changed. If the program is stopped in between, a text that got shorter can have some of its
--- old end.
function Kept.follow(name: string, text: string): (true) | (nil, Failure)
  local was, path = written[name], FOLDER .. "/" .. name
  if was == text then return true end
  local at = 0
  while was ~= nil and at < #text and text:sub(at + 1, at + PIECE) == was:sub(at + 1, at + PIECE) do
    at = at + PIECE
  end
  at = math.min(at, #text)
  if was == nil or at == 0 then return Kept.write(name, text) end
  local fd, _ = sys.open(path, sys.O_WRONLY)
  -- Another program can have removed the file.
  if fd == nil then return Kept.write(name, text) end
  written[name] = nil
  local function fails(why: string, errno: integer): (nil, Failure)
    local _, _ = sys.close(fd)
    return nil, Failure.of_errno(errno, why, path)
  end
  local there, unsought, seeking = sys.lseek(fd, at, sys.SEEK_SET)
  if there == nil then return fails(unsought, seeking) end
  while at < #text do
    local count, why, errno = sys.write(fd, text, at + 1)
    if count == nil then return fails(why, errno) end
    at = at + count
  end
  if #text < #was then
    local cut, why, errno = sys.ftruncate(fd, #text)
    if not cut then return fails(why, errno) end
  end
  local closed, unclosed, errno = sys.close(fd)
  if not closed then return nil, Failure.of_errno(errno, unclosed, path) end
  written[name] = text
  return true
end

--- Returns the text of the file `name`, or nil if there is none.
function Kept.read(name: string): string?
  local text, _ = Fs.read(FOLDER .. "/" .. name)
  return text
end

--- Returns the state of the page, or nil if there is none. An older version stored it in one file, with the windows in it.
function Kept.page(): string?
  local before, _ = Fs.read(BEFORE)
  return Kept.read("page.json") or before
end

--- Removes all files whose names are not in `names`.
function Kept.only(names: {string: boolean})
  local there, _ = Fs.list(FOLDER)
  for _, name in ipairs(there or {}) do
    if names[name] ~= true then
      written[name] = nil
      local _, _ = Fs.remove(FOLDER .. "/" .. name)
    end
  end
  if Fs.stat(BEFORE) ~= nil then local _, _ = Fs.remove(BEFORE) end
end

--- Moves the state to the folder `.windows.old`, so that the next one begins from nothing.
function Kept.leave(): (true) | (nil, Failure)
  written = {}
  if Fs.stat(BEFORE) ~= nil then return Fs.rename(BEFORE, BEFORE .. ".old") end
  if Fs.stat(FOLDER) == nil then return true end
  local gone, why = Fs.remove_tree(FOLDER .. ".old")
  if gone == nil then return nil, why end
  return Fs.rename(FOLDER, FOLDER .. ".old")
end

return Kept
