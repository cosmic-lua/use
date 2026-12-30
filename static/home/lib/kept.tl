--- Stores the state of the windows in the folder `.windows`: `page.json`, and for each window its record, `ID.json`, and the file of its text.
---
--- A program that prints causes a store each time, and one letter more must not write all windows again. So this module knows what it wrote last, and writes
--- only what changed.

local Clock = require("cosmic.clock")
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
--- The file with the text of each window.
local texts: mut {string: string} = {}
--- The older files with texts of each window, which its stored record can still name.
local older: mut {string: mut {string}} = {}

--- Returns the text of the file `name`, or nil if there is none.
function Kept.read(name: string): string?
  local text, _ = Fs.read(FOLDER .. "/" .. name)
  return text
end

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

--- Writes `text` from the position `at` to its end at the same place of `fd`.
local function put(fd: integer, text: string, at: integer): (true) | (nil, string, integer)
  local there, unsought, seeking = sys.lseek(fd, at, sys.SEEK_SET)
  if there == nil then return nil, unsought, seeking end
  local from = at
  while from < #text do
    local count, why, errno = sys.write(fd, text, from + 1)
    if count == nil then return nil, why, errno end
    from = from + count
  end
  return true
end

--- Notes that the file `name` is no longer the text of the window `id`.
local function replaced(id: string, name: string)
  written[name], texts[id] = nil, nil
  local all = older[id] or {}
  older[id] = all
  all[#all + 1] = name
end

--- Stores the text of the window `id`, and returns the name of its file. If the text got longer after its first part, only what changed is written, at the
--- same time. Any other text gets a new file, so that the record of the window, which names the file, fits its text until the next one is stored.
function Kept.follow(id: string, text: string): (string) | (nil, Failure)
  local before = texts[id]
  local was = if before ~= nil then written[before] else nil end
  if before ~= nil and was == text then return before end
  local at = 0
  while was ~= nil and at < #was and text:sub(at + 1, at + PIECE) == was:sub(at + 1, at + PIECE) do
    at = at + PIECE
  end
  if before == nil or was == nil or at == 0 or #text <= #was then
    local name = id .. "." .. tostring(Clock.now_ns()) .. ".text"
    local ok, why = Kept.write(name, text)
    if ok == nil then return nil, why end
    if before ~= nil then replaced(id, before) end
    texts[id] = name
    return name
  end
  -- After a failure, nobody knows what the file has.
  written[before] = nil
  local path = FOLDER .. "/" .. before
  local fd, unopened, opening = sys.open(path, sys.O_WRONLY)
  if fd == nil then return nil, Failure.of_errno(opening, unopened, path) end
  local ok, why, errno = put(fd, text, math.min(at, #was))
  local _, _ = sys.close(fd)
  if ok == nil then return nil, Failure.of_errno(errno, why, path) end
  written[before] = text
  return before
end

--- Stores the record of the window `id`, which names the file of its text, and removes the files that older records named. Without that, a disk that is
--- nearly full would get fuller while the store of another window fails.
function Kept.record(id: string, text: string): (true) | (nil, Failure)
  local ok, why = Kept.write(id .. ".json", text)
  if ok == nil then return nil, why end
  for _, name in ipairs(older[id] or {}) do
    local _, _ = Fs.remove(FOLDER .. "/" .. name)
  end
  older[id] = nil
  return true
end

--- Returns the text of the window `id` in the file `name`, to which later stores then add.
function Kept.text(id: string, name: string): string?
  local text = Kept.read(name)
  if text ~= nil then written[name], texts[id] = text, name end
  return text
end

--- Returns the state of the page, or nil if there is none. An older version stored it in one file, with the windows in it.
function Kept.page(): string?
  local before, _ = Fs.read(BEFORE)
  return Kept.read("page.json") or before
end

--- Removes all files whose names are not in `names`. A file that another program removed is written again at the next store.
function Kept.only(names: {string: boolean})
  local there, _ = Fs.list(FOLDER)
  local has: mut {string: boolean} = {}
  for _, name in ipairs(there or {}) do
    has[name] = true
    if names[name] ~= true then local _, _ = Fs.remove(FOLDER .. "/" .. name) end
  end
  for name in pairs(written) do
    if names[name] ~= true or has[name] ~= true then written[name] = nil end
  end
  if Fs.stat(BEFORE) ~= nil then local _, _ = Fs.remove(BEFORE) end
end

--- Moves the state to `.windows.old`, or `.windows.json.old`, so that the next one begins from nothing.
function Kept.leave(): (true) | (nil, Failure)
  written, texts = {}, {}
  if Fs.stat(BEFORE) ~= nil then
    local moved, why = Fs.rename(BEFORE, BEFORE .. ".old")
    if moved == nil then return nil, why end
  end
  -- Without this file, the folder is a state that was never complete, and an older one can wait in the other folder.
  if Fs.stat(FOLDER .. "/page.json") == nil then return true end
  local gone, why = Fs.remove_tree(FOLDER .. ".old")
  if gone == nil then return nil, why end
  return Fs.rename(FOLDER, FOLDER .. ".old")
end

return Kept
